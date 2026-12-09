import Foundation

/// The icon T3 Code shows for a project: the first of these files its folder has. Gamut looks
/// in the same places in the same order, so a project wears the same mark in both.
public enum ProjectIcon {
    public static let candidates = [
        "favicon.svg", "favicon.ico", "favicon.png", "public/favicon.svg", "public/favicon.ico",
        "public/favicon.png", "app/favicon.ico", "app/favicon.png", "app/icon.svg", "app/icon.png",
        "app/icon.ico", "src/favicon.ico", "src/favicon.svg", "src/app/favicon.ico",
        "src/app/icon.svg", "src/app/icon.png", "assets/icon.svg", "assets/icon.png",
        "assets/logo.svg", "assets/logo.png", ".idea/icon.svg", "Resources/AppIcon.icns",
        "AppIcon.icns", "web/favicon.png",
    ]

    public static func find(inProject root: String) -> URL? {
        let base = URL(fileURLWithPath: root, isDirectory: true)
        return candidates.lazy
            .map { base.appending(path: $0) }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }
}
