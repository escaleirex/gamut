import Darwin
import Foundation

/// Writes a backtrace to `~/Library/Logs/Gamut/crash.log` when Gamut dies from a signal or an
/// uncaught exception, so a crash can be diagnosed even when macOS writes no report.
enum CrashLog {
    nonisolated(unsafe) fileprivate static var descriptor: Int32 = -1
    nonisolated(unsafe) fileprivate static var runPath = ""

    static func install() {
        let directory = FileManager.default.homeDirectoryForCurrentUser.appending(
            path: "Library/Logs/Gamut")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        descriptor = open(
            directory.appending(path: "crash.log").path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        guard descriptor >= 0 else { return }
        runPath = directory.appending(path: "run.log").path
        noteLastRun(in: URL(fileURLWithPath: runPath))
        for signalNumber in [SIGTERM, SIGHUP, SIGINT, SIGQUIT] {
            signal(signalNumber) { received in
                let text = "\n--- Gamut stopped by signal \(received) ---\n"
                _ = text.withCString { write(CrashLog.descriptor, $0, strlen($0)) }
                signal(received, SIG_DFL)
                raise(received)
            }
        }
        atexit {
            let text = "\n--- Gamut exited normally ---\n"
            _ = text.withCString { write(CrashLog.descriptor, $0, strlen($0)) }
            unlink(CrashLog.runPath)
        }
        for signalNumber in [SIGSEGV, SIGILL, SIGTRAP, SIGABRT, SIGBUS, SIGFPE] {
            signal(signalNumber) { received in
                let header = "\n--- Gamut crashed: signal \(received), \(Date()) ---\n"
                _ = header.withCString { write(CrashLog.descriptor, $0, strlen($0)) }
                var frames = [UnsafeMutableRawPointer?](repeating: nil, count: 64)
                let count = backtrace(&frames, 64)
                backtrace_symbols_fd(&frames, count, CrashLog.descriptor)
                signal(received, SIG_DFL)
                raise(received)
            }
        }
        NSSetUncaughtExceptionHandler { exception in
            let text =
                "\n--- Gamut exception: \(exception.name) \(exception.reason ?? "") ---\n"
                + exception.callStackSymbols.joined(separator: "\n") + "\n"
            _ = text.withCString { write(CrashLog.descriptor, $0, strlen($0)) }
        }
    }

    /// `run.log` keeps a heartbeat of the running copy. If the next launch finds it without
    /// a clean end, the last copy was killed by something that leaves no report (SIGKILL), and
    /// the file says when it was last alive and how much memory it used.
    private static func noteLastRun(in file: URL) {
        if let previous = try? String(contentsOf: file, encoding: .utf8), !previous.isEmpty {
            let line = "\n--- previous run ended without a trace; last heartbeat: \(previous) ---\n"
            _ = line.withCString { write(descriptor, $0, strlen($0)) }
        }
        Task { @MainActor in
            while true {
                var usage = rusage()
                getrusage(RUSAGE_SELF, &usage)
                let text = "\(Date()) rss \(usage.ru_maxrss / 1_048_576) MB"
                try? text.write(to: file, atomically: true, encoding: .utf8)
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }
}
