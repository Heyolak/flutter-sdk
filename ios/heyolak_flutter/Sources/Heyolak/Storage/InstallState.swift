import Foundation

/// What the SDK remembers about this install. Deleted with the app, unlike the Keychain.
struct InstallState: Codable, Equatable, Sendable {
    /// Marks this installation, so Keychain items left by an earlier one are not reused.
    var marker = UUID().uuidString
    /// The user the app said is signed in.
    var userId: String?
    /// What the server was last told.
    var linked: Link?
    /// The last good answers, as the server sent them.
    var entitlements: Data?
    var offerings: Data?
    /// The user's analytics choice; `nil` until the app makes one.
    var analyticsEnabled: Bool?

    struct Link: Codable, Equatable, Sendable {
        /// The attested key the link was made for: a new key is a new install to the server.
        var keyId: String
        var userId: String?
    }
}

/// Keeps an `InstallState` in memory and writes each change through.
final class StateStore: Sendable {
    private let state: Locked<InstallState>
    private let save: @Sendable (InstallState) -> Void

    init(_ initial: InstallState = InstallState(), save: @escaping @Sendable (InstallState) -> Void = { _ in }) {
        state = Locked(initial)
        self.save = save
        save(initial)
    }

    /// Backed by the app's `UserDefaults`.
    convenience init(key: String) {
        let saved = UserDefaults.standard.data(forKey: key)
            .flatMap { try? JSONDecoder().decode(InstallState.self, from: $0) }
        self.init(saved ?? InstallState()) { state in
            UserDefaults.standard.set(try? JSONEncoder().encode(state), forKey: key)
        }
    }

    var current: InstallState { state.withLock { $0 } }

    func update(_ change: (inout InstallState) -> Void) {
        state.withLock { state in
            let before = state
            change(&state)
            if state != before { save(state) }
        }
    }
}
