import Foundation

/// What is sent with a push token.
enum Device {
    /// `iPhone17,1`, `AppleTV14,1`.
    static let model: String = {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return simulated }
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()

    static let osVersion: String = {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
    }()

    static let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String

    static var locale: String { Locale.preferredLanguages.first ?? "en" }
}
