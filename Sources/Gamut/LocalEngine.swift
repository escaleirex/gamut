import Darwin
import Foundation
import GamutCore
import ObjectiveC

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

    private let support = FileManager.default.homeDirectoryForCurrentUser.appending(
        path: "Library/Application Support/Gamut")
    private var root: URL { support.appending(path: "engine") }
    private var models: URL { support.appending(path: "models") }
    private let source = URL(fileURLWithPath: "/Applications/OpenWhispr.app/Contents/Resources/bin")
    /// Where OpenWhispr keeps its models; used instead of downloading when they are there.
    private let legacy = URL(
        fileURLWithPath: ProcessInfo.processInfo.environment["GAMUT_OPENWHISPR_CACHE"]
            ?? NSHomeDirectory() + "/.cache/openwhispr")
    private let speechPort = 6091
    private let cleanupPort = 6092
    private var speech: Process?
    private var cleanup: Process?
    private var speechStart: Task<Void, Error>?
    private var cleanupStart: Task<Void, Error>?
    private var idleStop: Task<Void, Never>?

    private static let speechArchive = URL(
        string:
            "https://huggingface.co/OpenWhispr/ribbon-1/resolve/ba14e13d579ab6c5966abcd178a82bf4487cad90/coreml/openwhispr-ribbon-1-coreml.zip"
    )!
    private static let cleanupFile = "openwhispr-text-edit-2b-v1-Q4_K_M.gguf"
    private static let cleanupURL = URL(
        string:
            "https://huggingface.co/OpenWhispr/openwhispr-text-edit-2b-GGUF/resolve/main/openwhispr-text-edit-2b-v1-Q4_K_M.gguf"
    )!

    init() { reapOrphans() }

    // MARK: Setup

    private var speechDirectory: URL { models.appending(path: "speech") }
    private var cleanupPath: URL { models.appending(path: "cleanup/\(Self.cleanupFile)") }

    private func has(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    /// True when dictation can start without downloading anything.
    var isReady: Bool {
        has(root.appending(path: "parakeet-coreml-darwin-arm64"))
            && has(speechDirectory.appending(path: "Preprocessor.mlmodelc"))
    }

    /// Copies the engines out of OpenWhispr the first time, and gets the models: from
    /// OpenWhispr's cache if they are there, else downloaded (about 0.6 GB for speech and
    /// 1.3 GB for cleanup). `progress` reports what is happening.
    func prepare(progress: @escaping @MainActor @Sendable (String) -> Void) async throws {
        let manager = FileManager.default
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        for name in ["parakeet-coreml-darwin-arm64", "llama"] {
            let destination = root.appending(path: name)
            guard !has(destination) else { continue }
            let origin = source.appending(path: name)
            guard has(origin) else { throw Failure.missing("The speech engine (\(name))") }
            try manager.copyItem(at: origin, to: destination)
        }
        if !has(speechDirectory.appending(path: "Preprocessor.mlmodelc")) {
            try manager.createDirectory(at: models, withIntermediateDirectories: true)
            let cached = legacySpeechModel
            if let cached {
                try manager.copyItem(at: cached, to: speechDirectory)
            } else {
                let archive = models.appending(path: "speech.zip")
                try await download(Self.speechArchive, to: archive, label: "speech model", progress)
                let scratch = models.appending(path: "unpacking")
                try? manager.removeItem(at: scratch)
                try await unzip(archive, into: scratch)
                let unpacked = scratch.appending(path: "openwhispr-ribbon-1-coreml")
                try manager.moveItem(at: unpacked, to: speechDirectory)
                try? manager.removeItem(at: scratch)
                try? manager.removeItem(at: archive)
            }
        }
        guard has(speechDirectory.appending(path: "Preprocessor.mlmodelc")) else {
            throw Failure.missing("The speech model")
        }
        if !has(cleanupPath) {
            try manager.createDirectory(
                at: cleanupPath.deletingLastPathComponent(), withIntermediateDirectories: true)
            let cached = legacy.appending(path: "models/\(Self.cleanupFile)")
            if has(cached) {
                try? manager.copyItem(at: cached, to: cleanupPath)
            } else {
                // Cleanup is optional: without it the raw transcript is typed.
                try? await download(
                    Self.cleanupURL, to: cleanupPath, label: "cleanup model", progress)
            }
        }
    }

    private var legacySpeechModel: URL? {
        let base = legacy.appending(path: "parakeet-models")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? []
        return names.map { base.appending(path: $0).appending(path: "coreml") }
            .first { has($0.appending(path: "Preprocessor.mlmodelc")) }
    }

    private var speechModel: URL? {
        has(speechDirectory.appending(path: "Preprocessor.mlmodelc")) ? speechDirectory : nil
    }

    private var cleanupModel: URL? { has(cleanupPath) ? cleanupPath : nil }

    private func download(
        _ url: URL, to destination: URL, label: String,
        _ progress: @escaping @MainActor @Sendable (String) -> Void
    ) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let task = URLSession.shared.downloadTask(with: url) { temporary, response, error in
                // The file is deleted when this returns, so it moves here.
                do {
                    guard let temporary, (response as? HTTPURLResponse)?.statusCode == 200 else {
                        throw error ?? Failure.notReady("The \(label) download")
                    }
                    try? FileManager.default.removeItem(at: destination)
                    try FileManager.default.moveItem(at: temporary, to: destination)
                    done.resume()
                } catch {
                    done.resume(throwing: error)
                }
            }
            let last = Counter()
            let observation = task.progress.observe(\.fractionCompleted) { value, _ in
                let percent = Int(value.fractionCompleted * 100)
                guard last.advance(to: percent) else { return }
                Task { @MainActor in progress("Downloading \(label) \(percent)%") }
            }
            // Keeps the observation alive until the task is gone.
            objc_setAssociatedObject(
                task, &Self.observationKey, observation, .OBJC_ASSOCIATION_RETAIN)
            task.resume()
        }
    }

    nonisolated(unsafe) private static var observationKey = 0

    private func unzip(_ archive: URL, into directory: URL) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", archive.path, directory.path]
        try process.run()
        while process.isRunning { try await Task.sleep(for: .milliseconds(200)) }
        guard process.terminationStatus == 0 else { throw Failure.notReady("Unpacking the model") }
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

/// Lets a progress callback report only when the percentage changes.
private final class Counter: @unchecked Sendable {
    private var value = -1
    private let lock = NSLock()

    func advance(to new: Int) -> Bool {
        lock.withLock {
            defer { value = new }
            return new != value
        }
    }
}
