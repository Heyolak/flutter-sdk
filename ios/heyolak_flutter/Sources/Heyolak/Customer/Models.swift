import Foundation

/// What the user owns.
public struct Entitlements: Decodable, Equatable, Sendable {
    public let appUserId: String?
    public let externalUserId: String?
    public let entitlements: [Entitlement]
    /// `true` when the server could not be asked and this is its last good answer.
    public internal(set) var isFromCache = false

    /// Whether a feature is unlocked, by its key (`"pro"`), never by a product id.
    public func isActive(_ key: String) -> Bool { entitlements.contains { $0.key == key && $0.isActive } }

    private enum CodingKeys: CodingKey { case appUserId, externalUserId, entitlements }
}

public struct Entitlement: Decodable, Equatable, Sendable {
    public let key: String
    public let isActive: Bool
    /// `nil` when it does not end.
    public let expiresAt: Date?
    public let autoRenews: Bool?
    /// Consumables only.
    public let remainingQuantity: Int?
    /// `Purchase` or `Grant`.
    public let source: String?
    /// `Production` or `Sandbox`.
    public let environment: String?
    public let productIds: [String]
    public let platforms: [String]
}

/// What the app sells on this platform.
public struct Offerings: Decodable, Equatable, Sendable {
    public let applicationId: String
    public let platform: String
    public let products: [OfferedProduct]
    /// `true` when the server could not be asked and this is its last good answer.
    public internal(set) var isFromCache = false

    /// Pass these to `Product.products(for:)`.
    public var productIds: [String] { products.map(\.productId) }

    private enum CodingKeys: CodingKey { case applicationId, platform, products }
}

public struct OfferedProduct: Decodable, Equatable, Sendable {
    public let productId: String
    public let displayName: String
    public let description: String?
    /// `Consumable`, `NonConsumable`, `AutoRenewableSubscription` or `NonRenewingSubscription`.
    public let type: String
    /// What buying it unlocks.
    public let entitlementKey: String?
    /// For sorting and badges only. Show the user StoreKit's `displayPrice`.
    public let basePrice: Decimal
    public let baseCurrency: String
    public let baseRegion: String
    public let subscriptionDurationDays: Int?
    public let freeTrialDurationDays: Int?
    public let subscriptionGroup: String?
    public let subscriptionGroupLevel: Int?
    public let localizations: [Localization]

    public struct Localization: Decodable, Equatable, Sendable {
        public let locale: String
        public let name: String
        public let description: String?
        public let isDefault: Bool
    }
}

/// A device that push can reach.
public struct RegisteredDevice: Decodable, Equatable, Sendable {
    public let deviceId: String
    /// The customer in the Panel; purchases attach to it.
    public let appUserId: String
}
