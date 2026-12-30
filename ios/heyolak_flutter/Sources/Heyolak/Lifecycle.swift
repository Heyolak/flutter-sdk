import UIKit

/// Counts opens and sends events when the app leaves the screen.
@MainActor
final class Lifecycle {
    private let analytics: Analytics
    private let tracksOpens: Bool
    private var isInForeground = false

    init(analytics: Analytics, tracksOpens: Bool) {
        self.analytics = analytics
        self.tracksOpens = tracksOpens
    }

    func start() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(becameActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(enteredBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        // Started late, as Flutter and React Native do: the notification has already passed.
        if UIApplication.shared.applicationState == .active { becameActive() }
    }

    /// Also sent when an alert closes, which is not an open.
    @objc private func becameActive() {
        guard !isInForeground else { return }
        isInForeground = true
        if tracksOpens { analytics.open() }
        // What a crash or a lost connection left behind.
        Task { await analytics.flush() }
    }

    @objc private func enteredBackground() {
        isInForeground = false
        let application = UIApplication.shared
        var id = UIBackgroundTaskIdentifier.invalid
        let end = {
            guard id != .invalid else { return }
            application.endBackgroundTask(id)
            id = .invalid
        }
        id = application.beginBackgroundTask(withName: "Heyolak events") { MainActor.assumeIsolated(end) }
        Task {
            await analytics.flush()
            end()
        }
    }
}
