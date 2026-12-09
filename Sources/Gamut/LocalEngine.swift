import Darwin
import Foundation
import GamutCore

/// The speech and cleanup servers OpenWhispr ships (Parakeet on the Neural Engine, and a small
/// llama model), run on loopback and only while dictation needs them. Gamut copies them out of
/// OpenWhispr once, so OpenWhispr can be uninstalled; the models stay in `~/.cache/openwhispr`.
@MainActor
final class LocalEngine {
    enum Failure: LocalizedError {
        case missing(String)
        case notReady(String)

        var errorDescription: String? {
            switch self {
            case .missing(let what):
                "\(what) not found. Install OpenWhispr once so Gamut can copy it."
            case .notReady(let what): "\(what) did not start."
            }
        }
    }

    private let root = FileManager.default.homeDirectoryForCurrentUser.appending(
        path: "Library/Application Support/Gamut/engine")
    private let source = URL(fileURLWithPath: "/Applications/OpenWhispr.app/Contents/Resources/bin")
    private let models = FileManager.default.homeDirectoryForCurrentUser.appending(
        path: ".cache/openwhispr")
    private let speechPort = 6091
    private let cleanupPort = 6092
    private var speech: Process?
    private var cleanup: Process?
    private var speechStart: Task<Void, Error>?
    private var cleanupStart: Task<Void, Error>?
    private var idleStop: Task<Void, Never>?

    init() { reapOrphans() }

    // MARK: Setup

    /// Copies the engines out of OpenWhispr the first time, and finds the models.
    func prepare() throws {
        let manager = FileManager.default
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        for name in ["parakeet-coreml-darwin-arm64", "llama"] {
            let destination = root.appending(path: name)
            guard !manager.fileExists(atPath: destination.path) else { continue }
            let origin = source.appending(path: name)
            guard manager.fileExists(atPath: origin.path) else {
                throw Failure.missing("The speech engine (\(name))")
            }
            try manager.copyItem(at: origin, to: destination)
        }
        guard speechModel != nil else { throw Failure.missing("A Parakeet speech model") }
    }

    /// The first CoreML Parakeet model in OpenWhispr's cache.
    private var speechModel: URL? {
        let base = models.appending(path: "parakeet-models")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? []
        return names.map { base.appending(path: $0).appending(path: "coreml") }
            .first {
                FileManager.default.fileExists(
                    atPath: $0.appending(path: "Preprocessor.mlmodelc").path)
            }
    }

    private var cleanupModel: URL? {
        ["openwhispr-text-edit-2b-v1-Q4_K_M.gguf", "LFM2.5-1.2B-Instruct-Q4_K_M.gguf"]
            .map { models.appending(path: "models").appending(path: $0) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    var canClean: Bool { cleanupModel != nil }

    // MARK: Servers

    func ensureSpeech() async throws {
        touch()
        if let speech, speech.isRunning {
            try await speechStart?.value
            return
        }
        guard let model = speechModel else { throw Failure.missing("A Parakeet speech model") }
        let task = Task {
            speech = try await launch(
                root.appending(path: "parakeet-coreml-darwin-arm64"),
                [
                    "--model-dir", model.path, "--version", "v3", "--precision", "int8",
                    "--port", "\(speechPort)",
                ],
                port: speechPort, name: "Speech engine")
        }
        speechStart = task
        try await task.value
    }

    private func ensureCleanup() async throws {
        touch()
        if let cleanup, cleanup.isRunning {
            try await cleanupStart?.value
            return
        }
        guard let model = cleanupModel else { throw Failure.missing("A cleanup model") }
        let task = Task {
            cleanup = try await launch(
                root.appending(path: "llama/llama-server-darwin-arm64"),
                [
                    "--model", model.path, "--host", "127.0.0.1", "--port", "\(cleanupPort)",
                    "--threads", "4", "--ctx-size", "4096", "--jinja", "--n-gpu-layers", "99",
                ],
                port: cleanupPort, name: "Cleanup model")
        }
        cleanupStart = task
        try await task.value
    }

    private func launch(_ binary: URL, _ arguments: [String], port: Int, name: String)
        async throws -> Process
    {
        let process = Process()
        process.executableURL = binary
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        remember(process.processIdentifier)
        let health = URL(string: "http://127.0.0.1:\(port)/health")!
        for _ in 0..<600 {
            guard process.isRunning else { throw Failure.notReady(name) }
            if let (_, response) = try? await URLSession.shared.data(from: health),
                (response as? HTTPURLResponse)?.statusCode == 200
            {
                return process
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        process.terminate()
        throw Failure.notReady(name)
    }

    // MARK: Work

    /// Transcribes 16 kHz mono samples; long recordings go in minute-long pieces.
    func transcribe(_ samples: [Float]) async throws -> String {
        try await ensureSpeech()
        let piece = 16_000 * 60
        var parts: [String] = []
        for start in stride(from: 0, to: samples.count, by: piece) {
            let chunk = Array(samples[start..<min(start + piece, samples.count)])
            var request = URLRequest(
                url: Dictation.transcribeURL(port: speechPort), timeoutInterval: 60)
            request.httpMethod = "POST"
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            let body = chunk.withUnsafeBufferPointer { Data(buffer: $0) }
            let (data, _) = try await URLSession.shared.upload(for: request, from: body)
            if let text = Dictation.text(fromTranscription: data), !text.isEmpty {
                parts.append(text)
            }
        }
        return parts.joined(separator: " ")
    }

    /// The text tidied by the small local model, or nil if it is not available or not trusted.
    func clean(_ raw: String) async -> String? {
        do {
            try await ensureCleanup()
            var request = URLRequest(
                url: URL(string: "http://127.0.0.1:\(cleanupPort)/v1/chat/completions")!,
                timeoutInterval: 20)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let (data, _) = try await URLSession.shared.upload(
                for: request, from: Dictation.cleanupRequest(transcript: raw))
            return Dictation.cleaned(fromResponse: data, raw: raw)
        } catch {
            return nil
        }
    }

    // MARK: Lifetime

    /// Both servers hold hundreds of MB, so they go away after a few quiet minutes.
    private func touch() {
        idleStop?.cancel()
        idleStop = Task {
            try? await Task.sleep(for: .seconds(300))
            guard !Task.isCancelled else { return }
            stop()
        }
    }

    func stop() {
        for process in [speech, cleanup] { process?.terminate() }
        speech = nil
        cleanup = nil
        try? FileManager.default.removeItem(at: pidFile)
    }

    private var pidFile: URL { root.appending(path: "pids") }

    private func remember(_ pid: Int32) {
        let existing = (try? String(contentsOf: pidFile, encoding: .utf8)) ?? ""
        try? (existing + "\(pid)\n").write(to: pidFile, atomically: true, encoding: .utf8)
    }

    /// Servers left behind by a crash would hold the ports and the memory.
    private func reapOrphans() {
        guard let text = try? String(contentsOf: pidFile, encoding: .utf8) else { return }
        for pid in text.split(separator: "\n").compactMap({ Int32($0) }) {
            var path = [CChar](repeating: 0, count: 4096)
            guard proc_pidpath(pid, &path, UInt32(path.count)) > 0,
                String(cString: path).hasPrefix(root.path)
            else { continue }
            kill(pid, SIGTERM)
        }
        try? FileManager.default.removeItem(at: pidFile)
    }
}
