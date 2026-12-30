import CryptoKit
import DeviceCheck
import Foundation

/// Signs the install in with Apple App Attest: a new key is attested once, then every later
/// sign-in is an assertion with the same key.
struct Authenticator: Sendable {
    let transport: any Transport
    let service: any AttestService
    /// How the app is found in the Panel: by its own id, or by its bundle id.
    let applicationId: String?
    let bundleId: String

    typealias Keep = @Sendable (Secrets.Key?) async -> Void

    /// `keep` is called each time the key changes, before the step that depends on it.
    func signIn(key: Secrets.Key?, keep: Keep) async throws -> Credential {
        guard service.isSupported else { throw HeyolakError.unsupportedDevice }
        let app = try await findApp()
        if let key, key.isAttested {
            do {
                return try await assert(key.id, app)
            } catch is KeyLost {
                Log.info("The attested key is gone. Attesting a new one.")
                await keep(nil)
                return try await attest(nil, app, keep)
            }
        }
        return try await attest(key?.id, app, keep)
    }

    // MARK: Steps

    /// The two signs that a key must be replaced. Nothing else may make a new key.
    private struct KeyLost: Error {}

    private func findApp() async throws -> String {
        struct Methods: Decodable { var applicationId: String; var authMethods: [String] }
        let who = applicationId.map { ["applicationId": $0] } ?? ["packageName": bundleId]
        let found: Methods
        do {
            found = try await transport.send(
                .get("api/v1/auth/methods", query: who.merging(["platform": "iOS"]) { $1 }), as: Methods.self)
        } catch let HeyolakError.server(status, _, _) where status == 404 {
            throw HeyolakError.notConfigured("\(applicationId ?? bundleId) has no active iOS platform in the Heyolak Panel.")
        }
        guard found.authMethods.contains("AppAttest") else {
            throw HeyolakError.notConfigured("App Attest is off for this app in the Heyolak Panel.")
        }
        return found.applicationId
    }

    private func attest(_ pending: String?, _ app: String, _ keep: Keep) async throws -> Credential {
        let keyId: String
        if let pending {
            keyId = pending
        } else {
            do { keyId = try await service.generateKey() } catch { throw Self.refusal(error) }
            await keep(.init(id: keyId, isAttested: false))
        }
        let challenge = try await challenge()
        let attestation: Data
        do {
            attestation = try await service.attestKey(keyId, clientDataHash: Self.hash(challenge))
        } catch {
            // Apple asks to try the same key again only when its service was unreachable.
            if (error as? DCError)?.code != .serverUnavailable { await keep(nil) }
            throw Self.refusal(error)
        }
        // Kept before the server answers: if the answer is lost, or the server refuses, the
        // next assertion says `unknown_key` and a new key is made then.
        await keep(.init(id: keyId, isAttested: true))
        struct Body: Encodable { var applicationId, keyId, attestation, challenge: String }
        return try await exchange(app, keyId, .post("api/v1/auth/apple/attest", Body(
            applicationId: app, keyId: keyId, attestation: attestation.base64EncodedString(), challenge: challenge)))
    }

    private func assert(_ keyId: String, _ app: String) async throws -> Credential {
        let challenge = try await challenge()
        let assertion: Data
        do {
            assertion = try await service.generateAssertion(keyId, clientDataHash: Self.hash(challenge))
        } catch {
            if (error as? DCError)?.code == .invalidKey { throw KeyLost() }
            throw Self.refusal(error)
        }
        struct Body: Encodable { var applicationId, keyId, assertion, challenge: String }
        do {
            return try await exchange(app, keyId, .post("api/v1/auth/apple/assert", Body(
                applicationId: app, keyId: keyId, assertion: assertion.base64EncodedString(), challenge: challenge)))
        } catch HeyolakError.server(_, "unknown_key", _) {
            throw KeyLost()
        }
    }

    private func challenge() async throws -> String {
        struct Challenge: Decodable { var challenge: String }
        return try await transport.send(.post("api/v1/auth/apple/challenge"), as: Challenge.self).challenge
    }

    private func exchange(_ app: String, _ keyId: String, _ request: Request) async throws -> Credential {
        struct Issued: Decodable { var token: String; var expiresAt: Date }
        let issued = try await transport.send(request, as: Issued.self)
        return Credential(token: issued.token, expiresAt: issued.expiresAt, applicationId: app, keyId: keyId)
    }

    private static func hash(_ challenge: String) -> Data { Data(SHA256.hash(data: Data(challenge.utf8))) }

    private static func refusal(_ error: any Error) -> any Error {
        error is CancellationError ? error : HeyolakError.attestation("App Attest failed: \(error.localizedDescription)")
    }
}
