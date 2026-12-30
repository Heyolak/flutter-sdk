import Foundation

/// Heyolak in your app: device sign-in, what the user owns, what you sell, push and analytics.
///
/// ```swift
/// Heyolak.configure()                                  // once, when the app starts
/// try await Heyolak.shared.identify(user.id)           // when your user signs in
/// let isPro = try await Heyolak.shared.entitlements().isActive("pro")
/// Heyolak.shared.analytics.screen("Home")
/// ```
///
/// The SDK signs the install in by itself, on the first call that needs it.
public final class Heyolak: Sendable {
    public let analytics: Analytics

    private let session: Session
    let customer: Customer
    private let state: StateStore

    // MARK: Start

    private static let instance = Locked<Heyolak?>(nil)

    /// Starts the SDK. Call it once, when the app starts; later calls change nothing.
    public static func configure(_ options: HeyolakOptions = HeyolakOptions()) {
        let started: Heyolak? = instance.withLock { instance in
            guard instance == nil else { return nil }
            Log.setVerbose(options.logging)
            instance = Heyolak(options)
            return instance
        }
        guard let started else { return Log.info("Already configured.") }
        Task { @MainActor in
            let lifecycle = Lifecycle(analytics: started.analytics, tracksOpens: options.tracksOpens)
            Self.lifecycle = lifecycle
            lifecycle.start()
        }
    }

    @MainActor private static var lifecycle: Lifecycle?

    /// The SDK. Call `configure` first.
    public static var shared: Heyolak {
        guard let current else { preconditionFailure("Call Heyolak.configure() before Heyolak.shared.") }
        return current
    }

    static var current: Heyolak? { instance.withLock { $0 } }

    private convenience init(_ options: HeyolakOptions) {
        let bundleId = Bundle.main.bundleIdentifier ?? ""
        // One app on another server, or another app id, is another install.
        let name = [options.baseURL.host ?? "", options.applicationId ?? bundleId].joined(separator: ".")
        self.init(
            options,
            transport: HTTPClient(baseURL: options.baseURL),
            service: AppleAttestService(),
            bundleId: bundleId,
            secrets: KeychainStore(account: name),
            state: StateStore(key: "app.heyolak.sdk.\(name)"),
            queue: EventQueue(file: EventQueue.file(named: name))
        )
    }

    init(
        _ options: HeyolakOptions, transport: any Transport, service: any AttestService, bundleId: String,
        secrets: any SecretStore, state: StateStore, queue: EventQueue
    ) {
        self.state = state
        session = Session(
            transport: transport,
            authenticator: Authenticator(
                transport: transport, service: service, applicationId: options.applicationId, bundleId: bundleId),
            store: secrets,
            marker: state.current.marker)
        customer = Customer(session: session, state: state)
        analytics = Analytics(
            queue: queue, state: state, session: session, customer: customer, enabledByDefault: options.analyticsEnabled)
    }

    // MARK: The user

    /// The user id given to `identify`, or `nil` when nobody is signed in.
    public var userId: String? { state.current.userId }

    /// Says who is using this install. Call it when your user signs in.
    ///
    /// Use the same value as StoreKit's `appAccountToken`: that is what joins a purchase to
    /// the user, on every device. Without a connection it throws, but the user is remembered
    /// and linked by the next call that reaches the server.
    public func identify(_ userId: String) async throws { try await customer.identify(userId) }

    /// Call it when your user signs out, or the next person here inherits the subscription.
    public func signOut() async throws { try await customer.signOut() }

    // MARK: Purchases

    /// What the user owns. Without a connection, the last good answer.
    public func entitlements() async throws -> Entitlements {
        try Self.entitlements(await customer.entitlements())
    }

    /// The last good answer, without asking: for the first screen, before `entitlements()`.
    public var cachedEntitlements: Entitlements? {
        cachedEntitlementsData.flatMap { try? Self.entitlements(Answer(data: $0, isFromCache: true)) }
    }

    var cachedEntitlementsData: Data? { state.current.entitlements }

    /// What the app sells here. Without a connection, the last good answer.
    public func offerings() async throws -> Offerings {
        let answer = try await customer.offerings()
        var offerings = try JSON.decode(Offerings.self, from: answer.data)
        offerings.isFromCache = answer.isFromCache
        return offerings
    }

    private static func entitlements(_ answer: Answer) throws -> Entitlements {
        var entitlements = try JSON.decode(Entitlements.self, from: answer.data)
        entitlements.isFromCache = answer.isFromCache
        return entitlements
    }

    // MARK: Push

    /// Lets push reach this device. Call it on every launch, with the token from
    /// `didRegisterForRemoteNotificationsWithDeviceToken`.
    @discardableResult
    public func registerPush(_ deviceToken: Data, metadata: [String: String]? = nil) async throws -> RegisteredDevice {
        try await registerPush(deviceToken.map { String(format: "%02x", $0) }.joined(), metadata: metadata)
    }

    /// The same, with the token already written as hex.
    @discardableResult
    public func registerPush(_ deviceToken: String, metadata: [String: String]? = nil) async throws -> RegisteredDevice {
        try JSON.decode(RegisteredDevice.self, from: await customer.registerPush(deviceToken, metadata: metadata))
    }

    // MARK: Your own backend

    /// A token that proves to your backend that the call comes from your genuine app. Ask for
    /// it before each call: the SDK keeps it and renews it.
    public func accessToken() async throws -> String { try await session.credential().token }
}
