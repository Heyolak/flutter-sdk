import Foundation

/// Holds the device token: signs in when there is none, once at a time, and again when the
/// server says it is no longer good.
actor Session {
    private let transport: any Transport
    private let authenticator: Authenticator
    private let store: any SecretStore
    private let now: @Sendable () -> Date
    private var secrets: Secrets
    private var signingIn: Task<Credential, any Error>?

    /// `marker` names this installation. What an earlier one left in the Keychain is dropped:
    /// its key no longer works, and its token belongs to whoever used the app then.
    init(
        transport: any Transport, authenticator: Authenticator, store: any SecretStore, marker: String,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.transport = transport
        self.authenticator = authenticator
        self.store = store
        self.now = now
        let saved = store.load()
        secrets = saved?.marker == marker ? saved! : Secrets(marker: marker)
    }

    func credential() async throws -> Credential {
        if let credential = secrets.credential, credential.isValid(at: now()) { return credential }
        if let signingIn { return try await signingIn.value }
        let task = Task {
            defer { signingIn = nil }
            let credential = try await authenticator.signIn(key: secrets.key) { key in
                await self.update { $0.key = key }
            }
            update { $0.credential = credential }
            return credential
        }
        signingIn = task
        return try await task.value
    }

    /// Sends as this install. A refused token is replaced once; a second refusal is an error.
    @discardableResult
    func send(_ request: Request) async throws -> (data: Data, credential: Credential) {
        try await send { _ in request }
    }

    @discardableResult
    func send(_ build: @Sendable (Credential) throws -> Request) async throws -> (data: Data, credential: Credential) {
        let first = try await credential()
        do {
            return (try await transport.send(build(first), token: first.token), first)
        } catch HeyolakError.server(401, _, _) {
            if secrets.credential?.token == first.token { update { $0.credential = nil } }
            let second = try await credential()
            return (try await transport.send(build(second), token: second.token), second)
        }
    }

    private func update(_ change: @Sendable (inout Secrets) -> Void) {
        change(&secrets)
        store.save(secrets)
    }
}
