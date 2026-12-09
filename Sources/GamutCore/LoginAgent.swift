import Foundation

/// Starts Gamut at login with a LaunchAgent, for builds macOS won't register as a login item
/// (SMAppService reports `notFound` for apps that aren't notarized).
public enum LoginAgent {
    public static let label = "dev.escaleirex.gamut.login"

    public static func url(in directory: URL = defaultDirectory) -> URL {
        directory.appending(path: "\(label).plist")
    }

    public static var defaultDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/LaunchAgents")
    }

    public static func plist(appPath: String) throws -> Data {
        try PropertyListSerialization.data(
            fromPropertyList: [
                "Label": label,
                "ProgramArguments": ["/usr/bin/open", "-a", appPath],
                "RunAtLoad": true,
            ] as [String: Any], format: .xml, options: 0)
    }

    public static func isInstalled(in directory: URL = defaultDirectory) -> Bool {
        FileManager.default.fileExists(atPath: url(in: directory).path)
    }

    public static func install(appPath: String, in directory: URL = defaultDirectory) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try plist(appPath: appPath).write(to: url(in: directory), options: .atomic)
    }

    public static func remove(in directory: URL = defaultDirectory) throws {
        guard isInstalled(in: directory) else { return }
        try FileManager.default.removeItem(at: url(in: directory))
    }
}
