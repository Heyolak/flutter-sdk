import Foundation

/// A device token and what it was issued for.
struct Credential: Codable, Equatable, Sendable {
    var token: String
    var expiresAt: Date
    var applicationId: String
    /// The attested key: the install's identity on the server.
    var keyId: String

    /// Leaves a minute for the request itself.
    func isValid(at now: Date) -> Bool { expiresAt > now.addingTimeInterval(60) }
}
