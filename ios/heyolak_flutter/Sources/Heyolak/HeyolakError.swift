import Foundation

public enum HeyolakError: Error, Equatable, Sendable {
    /// This device cannot prove the app is genuine. Always so on a simulator.
    case unsupportedDevice
    /// Sign-in is not set up for this app in the Panel. The text says what is missing.
    case notConfigured(String)
    /// Apple refused to attest the app, or could not be reached.
    case attestation(String)
    /// No connection to the server.
    case network(String)
    /// The server refused the request.
    case server(status: Int, code: String?, message: String)
    /// The server sent something this version of the SDK cannot read.
    case invalidResponse(String)
    /// A value passed to the SDK is not valid.
    case invalidArgument(String)

    /// A stable name for the error, the same in every Heyolak SDK.
    public var code: String {
        switch self {
        case .unsupportedDevice: "unsupported_device"
        case .notConfigured: "not_configured"
        case .attestation: "attestation"
        case .network: "network"
        case .server: "server"
        case .invalidResponse: "invalid_response"
        case .invalidArgument: "invalid_argument"
        }
    }
}

extension HeyolakError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .unsupportedDevice:
            "This device does not support App Attest. Use a real device, not a simulator."
        case let .server(status, _, message):
            "The server answered \(status): \(message)"
        case let .notConfigured(text), let .attestation(text), let .network(text),
             let .invalidResponse(text), let .invalidArgument(text):
            text
        }
    }
}
