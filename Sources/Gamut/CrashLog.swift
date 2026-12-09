import Darwin
import Foundation

/// Writes a backtrace to `~/Library/Logs/Gamut/crash.log` when Gamut dies from a signal or an
/// uncaught exception, so a crash can be diagnosed even when macOS writes no report.
enum CrashLog {
    nonisolated(unsafe) fileprivate static var descriptor: Int32 = -1

    static func install() {
        let directory = FileManager.default.homeDirectoryForCurrentUser.appending(
            path: "Library/Logs/Gamut")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        descriptor = open(
            directory.appending(path: "crash.log").path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        guard descriptor >= 0 else { return }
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
}
