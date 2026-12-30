import Foundation
import os

/// The SDK's own log. Never holds a token, a key or a user id.
enum Log {
    private static let logger = Logger(subsystem: "app.heyolak.sdk", category: "Heyolak")
    private static let verbose = Locked(false)

    static func setVerbose(_ on: Bool) { verbose.withLock { $0 = on } }

    static func info(_ message: @autoclosure () -> String) {
        guard verbose.withLock({ $0 }) else { return }
        let text = message()
        logger.info("\(text, privacy: .public)")
    }

    /// Mistakes in how the SDK is used: always shown.
    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
    }
}
