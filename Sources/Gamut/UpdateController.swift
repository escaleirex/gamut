import AppKit
import GamutCore

/// Keeps Gamut current from GitHub releases: looks for a newer `Gamut-<version>.zip` at launch
/// and every few hours, then swaps the app in place and reopens it. Only an installed copy
/// (a `.app` with a version) updates itself, so a development build is left alone.
@MainActor
final class UpdateController {
    private static let latest = URL(
        string: "https://api.github.com/repos/escaleirex/gamut/releases/latest")!

    private static let releases = "https://api.github.com/repos/escaleirex/gamut/releases/"

    private let model: NotchModel
    private var timer: Timer?
    private var busy = false

    private var installedVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    init(model: NotchModel) {
        self.model = model
    }

    func start() {
        guard installedVersion != nil, Bundle.main.bundleURL.pathExtension == "app" else {
            model.updateStatus = "Updates work in the installed app."
            return
        }
        timer = Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.check(manual: false) }
        }
        Task { await loadNotes() }
        // Not while the app is still opening, and not before the island has settled.
        Task {
            try? await Task.sleep(for: .seconds(20))
            check(manual: false)
        }
    }

    /// The notes of the installed release and of the latest one, for the tooltips in Settings.
    private func loadNotes() async {
        guard let installed = installedVersion else { return }
        for (path, version) in [("latest", nil), ("tags/v\(installed)", installed)] {
            guard let url = URL(string: Self.releases + path),
                let (data, _) = try? await URLSession.shared.data(from: url)
            else { continue }
            let notes = Update.notes(fromRelease: data)
            let tag =
                version
                ?? (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["tag_name"]
                as? String
            guard let tag else { continue }
            let key = tag.drop { $0 == "v" }.description
            model.releaseNotes[key] = notes
            if version == nil { model.latestVersion = key }
        }
    }

    /// `manual` is the Settings button: it installs at once and says what it found.
    func check(manual: Bool) {
        guard let installed = installedVersion, !busy else { return }
        guard manual || model.settings.autoUpdate else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                var request = URLRequest(url: Self.latest)
                request.setValue("application/vnd.github+json", forHTTPHeaderField: "accept")
                request.timeoutInterval = 20
                let (data, _) = try await URLSession.shared.data(for: request)
                guard let release = Update.release(fromLatest: data) else {
                    if manual { model.updateStatus = "No release found." }
                    return
                }
                model.releaseNotes[release.version] = release.notes
                model.latestVersion = release.version
                guard Update.isNewer(release.version, than: installed) else {
                    if manual { model.updateStatus = "Gamut \(installed) is up to date." }
                    return
                }
                // An automatic update waits until the island is at rest (not open, not dictating).
                guard manual || [.hidden, .status, .compact].contains(model.mode) else { return }
                try await install(release)
            } catch {
                log.error("update failed: \(error)")
                if manual { model.updateStatus = "Update failed: \(error.localizedDescription)" }
            }
        }
    }

    private func install(_ release: Update.Release) async throws {
        let app = Bundle.main.bundleURL
        guard FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
        else { throw Failure("\(app.deletingLastPathComponent().path) is not writable.") }
        model.updateStatus = "Downloading Gamut \(release.version)…"
        let (file, _) = try await URLSession.shared.download(from: release.download)
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "gamut-update-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fresh = folder.appending(path: "Gamut.app")
        let valid = await Task.detached {
            Self.run("/usr/bin/ditto", ["-x", "-k", file.path, folder.path])
                && Self.run("/usr/bin/codesign", ["--verify", "--strict", fresh.path])
        }.value
        guard valid else { throw Failure("The download was damaged.") }
        model.updateStatus = "Installing Gamut \(release.version)…"
        // The new copy goes in once this process is gone, then opens.
        let script = """
            while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
            rm -rf "$2" && mv "$3" "$2" && xattr -dr com.apple.quarantine "$2"; open "$2"
            """
        let swap = Process()
        swap.executableURL = URL(fileURLWithPath: "/bin/sh")
        swap.arguments = [
            "-c", script, "sh", String(ProcessInfo.processInfo.processIdentifier), app.path,
            fresh.path,
        ]
        try swap.run()
        NSApp.terminate(nil)
    }

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    private nonisolated static func run(_ tool: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}
