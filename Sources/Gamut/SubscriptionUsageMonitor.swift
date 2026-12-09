import Foundation
import GamutCore

/// Reads the subscription limits T3 Code logged, only while the usage tab is showing.
@MainActor
final class SubscriptionUsageMonitor {
    private let model: NotchModel
    private var timer: Timer?
    private var scanner = SubscriptionUsageScanner(
        directory: FileManager.default.homeDirectoryForCurrentUser.appending(
            path: ".t3/userdata/logs/provider"))
    private var scanning = false
    private var scheduled: TimeInterval?

    init(model: NotchModel) {
        self.model = model
    }

    /// Fast while the usage tab shows the numbers, slow while only the island's ring needs
    /// them, and asleep when nothing does.
    func update() {
        let interval: TimeInterval? =
            model.agentsOpen && model.tab == .usage
            ? 20 : model.settings.alwaysShowStatus ? 120 : nil
        guard let interval else {
            timer?.invalidate()
            timer = nil
            scheduled = nil
            return
        }
        guard scheduled != interval else { return }
        timer?.invalidate()
        scheduled = interval
        scan()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scan() }
        }
        timer?.tolerance = interval / 4
    }

    private func scan() {
        guard !scanning else { return }
        scanning = true
        let scanner = self.scanner
        Task {
            let (updated, accounts) = await Task.detached(priority: .utility) {
                var scanner = scanner
                return (scanner, scanner.scan())
            }.value
            self.scanner = updated
            if model.subscriptionUsage != accounts { model.subscriptionUsage = accounts }
            scanning = false
        }
    }
}
