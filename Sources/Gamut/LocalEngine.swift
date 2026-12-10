import Darwin
import Foundation
import GamutCore
import ObjectiveC

/// The local speech and cleanup servers (Parakeet on the Neural Engine, Whisper, and a small
/// llama model), run on loopback and only while dictation needs them. The engines are fetched
/// from Gamut's own release on first launch (or copied from OpenWhispr if it happens to be
/// installed); the models are downloaded here or copied from its cache.
@MainActor
final class LocalEngine {
    typealias Progress = @MainActor @Sendable (String) -> Void

    enum Failure: LocalizedError {
        case missing(String)
        case notReady(String)

        var errorDescription: String? {
            switch self {
            case .missing(let what):
                "\(what) is not on this Mac yet. Download it in Settings → Dictation."
            case .notReady(let what): "\(what) did not work."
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
    private var speechWanted: String?
    private var cleanup: Process?
    private var cleanupWanted: String?
    private var speechStart: Task<Void, Error>?
    private var cleanupStart: Task<Void, Error>?
    private var idleStop: Task<Void, Never>?
    /// Quiet seconds before the servers stop; the dictation controller keeps it in step with
    /// the settings.
    var idleSeconds = 120

    init() {
        reapOrphans()
        migrateOldLayout()
    }

    // MARK: Where things are

    private func has(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    private func path(of model: SpeechModel) -> URL {
        switch model.engine {
        case .parakeet: models.appending(path: "speech/\(model.id)")
        case .whisper(let file, _): models.appending(path: "speech/\(file)")
        case .apple: models.appending(path: "speech/apple")
        }
    }

    private func path(of model: CleanupModel) -> URL {
        models.appending(path: "cleanup/\(model.file)")
    }

    func isDownloaded(_ model: SpeechModel) -> Bool {
        switch model.engine {
        case .parakeet(_, _, let entries):
            entries.allSatisfy { has(path(of: model).appending(path: $0)) }
        case .whisper: has(path(of: model))
        case .apple(let locale): AppleSpeech.installed.contains(locale)
        }
    }

    func isDownloaded(_ model: CleanupModel) -> Bool {
        model.isApple ? AppleCleanup.isAvailable : has(path(of: model))
    }

    /// Before models had their own folders, the one speech model lived in `speech` itself.
    private func migrateOldLayout() {
        let old = models.appending(path: "speech")
        guard has(old.appending(path: "Preprocessor.mlmodelc")) else { return }
        let manager = FileManager.default
        let staging = models.appending(path: "speech-old")
        try? manager.moveItem(at: old, to: staging)
        try? manager.createDirectory(at: old, withIntermediateDirectories: true)
        try? manager.moveItem(at: staging, to: old.appending(path: SpeechModel.defaultID))
    }

    // MARK: Setup

    private static let engineArchive = URL(
        string:
            "https://github.com/escaleirex/gamut/releases/download/engine-1/gamut-engine-arm64.zip")!
    private static let engineNames = [
        "parakeet-coreml-darwin-arm64", "whisper-server-darwin-arm64", "llama",
    ]

    /// The speech and cleanup engines, the first time: copied from OpenWhispr when it is
    /// installed, otherwise downloaded from Gamut's own `engine-1` release.
    func installEngines(progress: @escaping Progress = { _ in }) async throws {
        let manager = FileManager.default
        guard !Self.engineNames.allSatisfy({ has(root.appending(path: $0)) }) else { return }
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        if Self.engineNames.allSatisfy({ has(source.appending(path: $0)) }) {
            for name in Self.engineNames where !has(root.appending(path: name)) {
                try manager.copyItem(
                    at: source.appending(path: name), to: root.appending(path: name))
            }
            return
        }
        let archive = models.appending(path: "engine.zip")
        try manager.createDirectory(at: models, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: archive) }
        try await fetch(Self.engineArchive, to: archive) {
            Self.say(progress, "Downloading the speech engine \($0)%")
        }
        try await unzip(archive, into: root)
        guard Self.engineNames.allSatisfy({ has(root.appending(path: $0)) }) else {
            throw Failure.notReady("The speech engine download")
        }
    }

    /// Everything a dictation with these models needs, downloaded if it is not there yet.
    /// Cleanup is optional: without it the raw transcript is typed.
    func prepare(speech: SpeechModel, cleanup: CleanupModel?, progress: @escaping Progress)
        async throws
    {
        // Apple's models run in this process: no engines to fetch for them.
        if speech.appleLocale == nil || cleanup.map({ !$0.isApple }) == true {
            try await installEngines(progress: progress)
        }
        try await download(speech, progress: progress)
        if let cleanup { try? await download(cleanup, progress: progress) }
    }

    func download(_ model: SpeechModel, progress: @escaping Progress) async throws {
        guard !isDownloaded(model) else { return }
        if let locale = model.appleLocale {
            return try await AppleSpeech.install(locale, progress: progress)
        }
        let manager = FileManager.default
        try manager.createDirectory(
            at: models.appending(path: "speech"), withIntermediateDirectories: true)
        let destination = path(of: model)
        switch model.engine {
        case .whisper(_, let url):
            try await fetch(url, to: destination) {
                Self.say(progress, "Downloading \(model.name) \($0)%")
            }
        case .parakeet(_, .zip(let url, let root), _):
            let cached = legacy.appending(path: "parakeet-models/\(model.id)/coreml")
            if has(cached) {
                try manager.copyItem(at: cached, to: destination)
                return
            }
            let archive = models.appending(path: "speech.zip")
            try await fetch(url, to: archive) {
                Self.say(progress, "Downloading \(model.name) \($0)%")
            }
            let scratch = models.appending(path: "unpacking")
            try? manager.removeItem(at: scratch)
            try await unzip(archive, into: scratch)
            try manager.moveItem(at: scratch.appending(path: root), to: destination)
            try? manager.removeItem(at: scratch)
            try? manager.removeItem(at: archive)
        case .parakeet(_, .tree(let repo), let entries):
            try await downloadTree(
                repo: repo, entries: entries, into: destination,
                progress: { Self.say(progress, "Downloading \(model.name) \($0)%") })
        case .apple: break  // installed above
        }
        guard isDownloaded(model) else { throw Failure.notReady("The \(model.name) download") }
    }

    func download(_ model: CleanupModel, progress: @escaping Progress) async throws {
        guard !isDownloaded(model) else { return }
        guard !model.isApple else {
            throw Failure.missing("Apple Intelligence (turn it on in System Settings)")
        }
        let destination = path(of: model)
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let cached = legacy.appending(path: "models/\(model.file)")
        if has(cached) {
            try FileManager.default.copyItem(at: cached, to: destination)
        } else {
            try await fetch(model.url, to: destination) {
                Self.say(progress, "Downloading \(model.name) \($0)%")
            }
        }
    }

    /// Fetches only the files of a Hugging Face repository that belong to the model.
    private func downloadTree(
        repo: String, entries: [String], into destination: URL,
        progress: @escaping @Sendable (Int) -> Void
    ) async throws {
        let listing = URL(
            string: "https://huggingface.co/api/models/\(repo)/tree/main?recursive=true")!
        let (data, _) = try await URLSession.shared.data(from: listing)
        let items = (try JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
        let files = items.compactMap { item -> (path: String, size: Double)? in
            guard item["type"] as? String == "file", let path = item["path"] as? String,
                entries.contains(where: { path == $0 || path.hasPrefix($0 + "/") })
            else { return nil }
            return (path, (item["size"] as? Double) ?? 1)
        }
        guard !files.isEmpty else { throw Failure.notReady("The model list") }
        let total = files.reduce(0) { $0 + $1.size }
        var done = 0.0
        for file in files {
            let url = URL(string: "https://huggingface.co/\(repo)/resolve/main")!.appending(
                path: file.path)
            let base = done
            try await fetch(url, to: destination.appending(path: file.path)) { percent in
                progress(Int((base + file.size * Double(percent) / 100) / total * 100))
            }
            done += file.size
        }
    }

    /// Downloads one file, reporting whole percentages, and moves it into place.
    private func fetch(
        _ url: URL, to destination: URL, progress: @escaping @Sendable (Int) -> Void
    ) async throws {
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let task = URLSession.shared.downloadTask(with: url) { temporary, response, error in
                // The file is deleted when this returns, so it moves here.
                do {
                    guard let temporary, (response as? HTTPURLResponse)?.statusCode == 200 else {
                        throw error ?? Failure.notReady("The download of \(url.lastPathComponent)")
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
                if last.advance(to: percent) { progress(percent) }
            }
            // Keeps the observation alive as long as the task.
            objc_setAssociatedObject(
                task, &Self.observationKey, observation, .OBJC_ASSOCIATION_RETAIN)
            task.resume()
        }
    }

    nonisolated(unsafe) private static var observationKey = 0

    /// Progress arrives on a background queue; the callback belongs to the main actor.
    private nonisolated static func say(_ progress: @escaping Progress, _ text: String) {
        Task { @MainActor in progress(text) }
    }

    private func unzip(_ archive: URL, into directory: URL) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", archive.path, directory.path]
        try process.run()
        while process.isRunning { try await Task.sleep(for: .milliseconds(200)) }
        guard process.terminationStatus == 0 else { throw Failure.notReady("Unpacking the model") }
    }

    // MARK: Servers

    /// Makes sure the speech server runs this model. Switching models stops the old server and
    /// waits for it to let go of the port first, one switch at a time.
    private func ensureSpeech(_ model: SpeechModel) async throws {
        if model.appleLocale != nil {
            guard isDownloaded(model) else { throw Failure.missing("The \(model.name) model") }
            return
        }
        touch()
        if speechWanted == model.id, let pending = speechStart {
            try await pending.value
            if speech?.isRunning == true { return }
        }
        guard isDownloaded(model) else { throw Failure.missing("The \(model.name) model") }
        speechWanted = model.id
        let previous = speechStart
        let task = Task { () throws -> Void in
            _ = try? await previous?.value
            await Self.terminate(speech)
            speech = nil
            try await installEngines()
            switch model.engine {
            case .parakeet(let version, _, _):
                speech = try await launch(
                    root.appending(path: "parakeet-coreml-darwin-arm64"),
                    [
                        "--model-dir", path(of: model).path, "--version", version, "--precision",
                        "int8", "--port", "\(speechPort)",
                    ],
                    port: speechPort, health: "/health", name: "Speech engine")
            case .whisper:
                speech = try await launch(
                    root.appending(path: "whisper-server-darwin-arm64"),
                    [
                        "--model", path(of: model).path, "--host", "127.0.0.1", "--port",
                        "\(speechPort)", "--language", "auto", "--threads", "4",
                        // Without it, long segments wrap mid-word and leave a stray space.
                        "--max-len", "4096",
                    ],
                    port: speechPort, health: "/", name: "Speech engine")
            case .apple: break  // runs in this process; handled above
            }
        }
        speechStart = task
        try await task.value
    }

    private func ensureCleanup(_ model: CleanupModel) async throws {
        touch()
        if cleanupWanted == model.id, let pending = cleanupStart {
            try await pending.value
            if cleanup?.isRunning == true { return }
        }
        guard isDownloaded(model) else { throw Failure.missing("The \(model.name) model") }
        cleanupWanted = model.id
        let previous = cleanupStart
        let task = Task { () throws -> Void in
            _ = try? await previous?.value
            await Self.terminate(cleanup)
            cleanup = nil
            try await installEngines()
            cleanup = try await launch(
                root.appending(path: "llama/llama-server-darwin-arm64"),
                [
                    "--model", path(of: model).path, "--host", "127.0.0.1", "--port",
                    "\(cleanupPort)", "--threads", "4", "--jinja", "--n-gpu-layers", "99",
                    // A dictation and the instructions fit in 3K tokens; one slot is enough.
                    "--ctx-size", "3072", "--parallel", "1",
                    // Flash attention with an 8-bit KV cache halves the cache's memory.
                    "--flash-attn", "on", "--cache-type-k", "q8_0", "--cache-type-v", "q8_0",
                    // The default prompt cache may take 8 GB of RAM on top of the model.
                    "--cache-ram", "512",
                    // The cleaned text mostly repeats the raw text, which prompt lookup guesses.
                    "--spec-type", "ngram-cache", "--spec-draft-n-max", "32",
                ],
                port: cleanupPort, health: "/health", name: "Cleanup model")
        }
        cleanupStart = task
        try await task.value
    }

    /// Stops a server and waits until it has gone, so a new one can take its port.
    private static func terminate(_ process: Process?) async {
        guard let process, process.isRunning else { return }
        process.terminate()
        for _ in 0..<50 where process.isRunning { try? await Task.sleep(for: .milliseconds(100)) }
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        for _ in 0..<20 where process.isRunning { try? await Task.sleep(for: .milliseconds(50)) }
    }

    private func launch(
        _ binary: URL, _ arguments: [String], port: Int, health: String, name: String
    ) async throws -> Process {
        let process = Process()
        process.executableURL = binary
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        remember(process.processIdentifier)
        let url = URL(string: "http://127.0.0.1:\(port)\(health)")!
        for _ in 0..<1200 {
            guard process.isRunning else { throw Failure.notReady(name) }
            if let (_, response) = try? await URLSession.shared.data(from: url),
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

    /// Starts the servers a dictation is about to need, so they are loaded by the time the key
    /// is let go, and puts the cleanup instructions in the model's prompt cache.
    func warm(speech model: SpeechModel, cleanup: CleanupModel?, idleSeconds: Int) {
        self.idleSeconds = idleSeconds
        Task { try? await ensureSpeech(model) }
        guard let cleanup, isDownloaded(cleanup) else { return }
        if cleanup.isApple {
            // The first request after a while loads the model, which takes a few seconds.
            Task { _ = await AppleCleanup.clean("hello") }
            return
        }
        if self.cleanup?.isRunning == true, cleanupWanted == cleanup.id { return }
        Task { _ = await clean("hello", using: cleanup) }
    }

    /// Transcribes 16 kHz mono samples; long recordings go in minute-long pieces.
    func transcribe(
        _ samples: [Float], using model: SpeechModel, vocabulary: [String] = []
    ) async throws -> String {
        try await ensureSpeech(model)
        defer { touch() }
        if let locale = model.appleLocale {
            return try await AppleSpeech.transcribe(samples, locale: locale)
        }
        let piece = 16_000 * 60
        var parts: [String] = []
        for start in stride(from: 0, to: samples.count, by: piece) {
            let chunk = Array(samples[start..<min(start + piece, samples.count)])
            var request = URLRequest(
                url: Dictation.transcribeURL(port: speechPort), timeoutInterval: 120)
            request.httpMethod = "POST"
            let body: Data
            if model.isWhisper {
                request.url = URL(string: "http://127.0.0.1:\(speechPort)/inference")
                let multipart = Dictation.whisperBody(
                    wav: Dictation.wav(from: chunk), vocabulary: vocabulary)
                request.setValue(
                    "multipart/form-data; boundary=\(multipart.boundary)",
                    forHTTPHeaderField: "Content-Type")
                body = multipart.body
            } else {
                request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
                body = chunk.withUnsafeBufferPointer { Data(buffer: $0) }
            }
            let (data, _) = try await URLSession.shared.upload(for: request, from: body)
            if let text = Dictation.text(fromTranscription: data), !text.isEmpty {
                parts.append(text)
            }
        }
        return parts.joined(separator: " ")
    }

    /// The text tidied by the small local model, or nil if it is not available or not trusted.
    func clean(
        _ raw: String, using model: CleanupModel, rewrite: Bool = false, vocabulary: [String] = []
    ) async -> String? {
        if model.isApple {
            return await AppleCleanup.clean(raw, rewrite: rewrite, vocabulary: vocabulary)
        }
        defer { touch() }
        do {
            try await ensureCleanup(model)
            var request = URLRequest(
                url: URL(string: "http://127.0.0.1:\(cleanupPort)/v1/chat/completions")!,
                timeoutInterval: 30)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let (data, _) = try await URLSession.shared.upload(
                for: request,
                from: Dictation.cleanupRequest(
                    transcript: raw, rewrite: rewrite, vocabulary: vocabulary))
            return Dictation.cleaned(fromResponse: data, raw: raw)
        } catch {
            return nil
        }
    }

    // MARK: Lifetime

    /// The servers hold over a GB, so they go away after a few quiet minutes. The clock starts
    /// when a request ends, not when it begins.
    private func touch() {
        idleStop?.cancel()
        idleStop = Task {
            try? await Task.sleep(for: .seconds(idleSeconds))
            guard !Task.isCancelled else { return }
            stop()
        }
    }

    func stop() {
        speech?.terminate()
        cleanup?.terminate()
        speech = nil
        cleanup = nil
        speechWanted = nil
        cleanupWanted = nil
        speechStart = nil
        cleanupStart = nil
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
