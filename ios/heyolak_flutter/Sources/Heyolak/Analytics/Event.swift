import Foundation

/// One thing the user did, as the server reads it.
struct Event: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case open, screen, tap, event, step }

    var type: Kind
    var screen: String?
    var name: String?
    var funnel: String?
    var step: String?
    var index: Int?
    var count: Int?
    /// `YYYY-MM-DD` (UTC). Missing means today.
    var day: String?

    /// What the server counts it under: a batch may touch only so many of these.
    var counter: String {
        type == .step
            ? "step|\(funnel ?? "")"
            : [type.rawValue, day ?? "", screen ?? "", name ?? ""].joined(separator: "|")
    }
}

/// The server's rules, checked here first: one bad event would refuse its whole batch.
enum EventRules {
    static let maxEvents = 500
    static let maxCounters = 80
    static let maxName = 64
    static let counts = 1...10_000
    static let steps = 1...100
    static let maxAgeDays = 7

    private static let allowed = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 _-.:/")

    /// `nil` when the event is valid, else what is wrong with it.
    static func problem(_ event: Event) -> String? {
        let names: [(String, String?)] = switch event.type {
        case .open: []
        case .screen: [("screen", event.screen)]
        case .tap: [("screen", event.screen), ("name", event.name)]
        case .event: [("name", event.name)]
        case .step: [("funnel", event.funnel), ("step", event.step)]
        }
        for (field, value) in names {
            let text = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty || text.count > maxName || text.unicodeScalars.contains(where: { !allowed.contains($0) }) {
                return "\(field) \"\(value ?? "")\" must have 1 to \(maxName) letters, digits, spaces or _ - . : /"
            }
        }
        if let count = event.count, !counts.contains(count) { return "count must be \(counts.lowerBound) to \(counts.upperBound)" }
        if event.type == .step, !steps.contains(event.index ?? 0) { return "index must be \(steps.lowerBound) to \(steps.upperBound)" }
        return nil
    }
}

/// Days as the server writes them, in UTC.
enum Day {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    static func text(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    static func text(_ date: Date, daysBack: Int) -> String {
        text(calendar.date(byAdding: .day, value: -daysBack, to: date)!)
    }
}
