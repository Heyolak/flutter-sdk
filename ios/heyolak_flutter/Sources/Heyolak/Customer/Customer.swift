import Foundation

/// Who uses this install, and what they own.
actor Customer {
    private let session: Session
    private let state: StateStore
    private var linking: Task<Void, any Error>?

    init(session: Session, state: StateStore) {
        self.session = session
        self.state = state
    }

    // MARK: The user

    static let maxUserId = 256

    /// Remembered at once, so an app that is offline is linked by its next call.
    func identify(_ userId: String) async throws {
        let userId = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !userId.isEmpty, userId.unicodeScalars.count <= Self.maxUserId else {
            throw HeyolakError.invalidArgument("The user id must have 1 to \(Self.maxUserId) characters.")
        }
        setUser(userId)
        try await link()
    }

    func signOut() async throws {
        setUser(nil)
        // Nobody was ever linked: there is nothing to tell the server.
        guard state.current.linked?.userId != nil else { return }
        try await link()
    }

    private func setUser(_ userId: String?) {
        state.update { state in
            guard state.userId != userId else { return }
            state.userId = userId
            // The next user must never see what the last one owned.
            state.entitlements = nil
        }
    }

    /// Tells the server who the user is, when it does not know yet.
    func link() async throws {
        while true {
            let keyId = try await session.credential().keyId
            guard Self.needsLink(state.current, keyId) else { return }
            if let linking {
                try await linking.value
                continue
            }
            let task = Task {
                defer { linking = nil }
                let userId = state.current.userId
                struct Body: Encodable { var externalUserId: String? }
                let sent = try await session.send(.post("api/v1/me/link", Body(externalUserId: userId)))
                state.update { $0.linked = .init(keyId: sent.credential.keyId, userId: userId) }
            }
            linking = task
            try await task.value
        }
    }

    static func needsLink(_ state: InstallState, _ keyId: String) -> Bool {
        let known = state.linked?.keyId == keyId ? state.linked?.userId : nil
        return state.userId != known
    }

    // MARK: What they own, what is sold

    /// The server's JSON, or its last good answer when it cannot be asked. A paying user
    /// is not locked out because the network failed.
    func entitlements() async throws -> Answer {
        while true {
            let userId = state.current.userId
            do {
                try await link()
                let data = try await session.send(.get("api/v1/me/entitlements")).data
                _ = try JSON.decode(Entitlements.self, from: data)
                let isSameUser = state.updateIfUser(userId) { $0.entitlements = data }
                // The user changed while this was on its way: it is somebody else's answer.
                guard isSameUser else { continue }
                return Answer(data: data, isFromCache: false)
            } catch {
                guard state.current.userId == userId else { continue }
                return try cached(\.entitlements, or: error)
            }
        }
    }

    func offerings() async throws -> Answer {
        do {
            let data = try await session.send(.get("api/v1/offerings", query: ["platform": "iOS"])).data
            _ = try JSON.decode(Offerings.self, from: data)
            state.update { $0.offerings = data }
            return Answer(data: data, isFromCache: false)
        } catch {
            return try cached(\.offerings, or: error)
        }
    }

    private func cached(_ saved: KeyPath<InstallState, Data?>, or error: any Error) throws -> Answer {
        guard !(error is CancellationError), let data = state.current[keyPath: saved] else { throw error }
        Log.info("Using the last good answer: \(error.localizedDescription)")
        return Answer(data: data, isFromCache: true)
    }

    // MARK: Push

    func registerPush(_ token: String, metadata: [String: String]?) async throws -> Data {
        guard !token.isEmpty else { throw HeyolakError.invalidArgument("The push token is empty.") }
        struct Body: Encodable {
            var applicationId, pushToken: String
            var platform = "iOS"
            var deviceModel = Device.model, osVersion = Device.osVersion
            var appVersion = Device.appVersion, locale = Device.locale
            var metadataJson: String?
        }
        let metadataJson = try metadata.map { String(decoding: try JSONEncoder().encode($0), as: UTF8.self) }
        return try await session.send { credential in
            try .post("api/v1/devices/register", Body(
                applicationId: credential.applicationId, pushToken: token, metadataJson: metadataJson))
        }.data
    }
}

/// JSON from the server, and whether it is fresh.
struct Answer: Sendable {
    var data: Data
    var isFromCache: Bool
}

private extension StateStore {
    /// Changes the state only while `userId` is still the user. Returns whether it is.
    func updateIfUser(_ userId: String?, _ change: (inout InstallState) -> Void) -> Bool {
        var isSame = false
        update { state in
            isSame = state.userId == userId
            if isSame { change(&state) }
        }
        return isSame
    }
}
