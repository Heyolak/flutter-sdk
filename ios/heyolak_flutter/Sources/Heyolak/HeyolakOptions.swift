import Foundation

/// How the SDK runs. The defaults are right for almost every app.
public struct HeyolakOptions: Sendable, Equatable {
    /// The app's id in the Panel. Only needed when the bundle id is not the package name
    /// the app has in the Panel.
    public var applicationId: String?
    public var baseURL: URL
    /// Set to `false` to collect nothing until you call `analytics.isEnabled = true`,
    /// for example after the user agreed. A choice made with `isEnabled` is remembered.
    public var analyticsEnabled: Bool
    /// Counts an `open` each time the app comes to the foreground.
    public var tracksOpens: Bool
    /// Writes what the SDK does to the system log.
    public var logging: Bool

    public static let defaultBaseURL = URL(string: "https://api.heyolak.app")!

    public init(
        applicationId: String? = nil,
        baseURL: URL = HeyolakOptions.defaultBaseURL,
        analyticsEnabled: Bool = true,
        tracksOpens: Bool = true,
        logging: Bool = false
    ) {
        self.applicationId = applicationId
        self.baseURL = baseURL
        self.analyticsEnabled = analyticsEnabled
        self.tracksOpens = tracksOpens
        self.logging = logging
    }
}
