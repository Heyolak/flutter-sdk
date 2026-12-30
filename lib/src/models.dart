/// What the user owns.
class Entitlements {
  /// Reads the server's JSON.
  Entitlements.fromJson(Map<String, dynamic> json)
    : appUserId = json['appUserId'] as String?,
      externalUserId = json['externalUserId'] as String?,
      entitlements = _list(json['entitlements'], Entitlement.fromJson),
      isFromCache = json['isFromCache'] as bool;

  /// The customer in the Panel.
  final String? appUserId;

  /// The user id given to `identify`.
  final String? externalUserId;

  /// One for each feature the user owns, or owned.
  final List<Entitlement> entitlements;

  /// `true` when the server could not be asked and this is its last good answer.
  final bool isFromCache;

  /// Whether a feature is unlocked, by its key (`'pro'`), never by a product id.
  bool isActive(String key) => entitlements.any((e) => e.key == key && e.isActive);
}

/// One feature.
class Entitlement {
  /// Reads the server's JSON.
  Entitlement.fromJson(Map<String, dynamic> json)
    : key = json['key'] as String,
      isActive = json['isActive'] as bool,
      expiresAt = switch (json['expiresAt']) {
        final String text => DateTime.parse(text),
        _ => null,
      },
      autoRenews = json['autoRenews'] as bool?,
      remainingQuantity = json['remainingQuantity'] as int?,
      source = json['source'] as String?,
      environment = json['environment'] as String?,
      productIds = (json['productIds'] as List).cast<String>(),
      platforms = (json['platforms'] as List).cast<String>();

  /// The thing to check.
  final String key;

  /// Whether it is unlocked now.
  final bool isActive;

  /// `null` when it does not end.
  final DateTime? expiresAt;

  /// `false` with a later [expiresAt]: cancelled, not ended yet.
  final bool? autoRenews;

  /// Consumables only.
  final int? remainingQuantity;

  /// `Purchase` or `Grant`.
  final String? source;

  /// `Production` or `Sandbox`.
  final String? environment;

  /// The products that gave it.
  final List<String> productIds;

  /// Where it was bought.
  final List<String> platforms;
}

/// What the app sells on this platform.
class Offerings {
  /// Reads the server's JSON.
  Offerings.fromJson(Map<String, dynamic> json)
    : applicationId = json['applicationId'] as String,
      platform = json['platform'] as String,
      products = _list(json['products'], OfferedProduct.fromJson),
      isFromCache = json['isFromCache'] as bool;

  /// The app's id in the Panel.
  final String applicationId;

  /// `iOS` or `Android`.
  final String platform;

  /// In the order to show them.
  final List<OfferedProduct> products;

  /// `true` when the server could not be asked and this is its last good answer.
  final bool isFromCache;

  /// Pass these to your store plugin.
  List<String> get productIds => [for (final product in products) product.productId];
}

/// One product.
class OfferedProduct {
  /// Reads the server's JSON.
  OfferedProduct.fromJson(Map<String, dynamic> json)
    : productId = json['productId'] as String,
      displayName = json['displayName'] as String,
      description = json['description'] as String?,
      type = json['type'] as String,
      entitlementKey = json['entitlementKey'] as String?,
      basePrice = (json['basePrice'] as num).toDouble(),
      baseCurrency = json['baseCurrency'] as String,
      baseRegion = json['baseRegion'] as String,
      subscriptionDurationDays = json['subscriptionDurationDays'] as int?,
      freeTrialDurationDays = json['freeTrialDurationDays'] as int?,
      subscriptionGroup = json['subscriptionGroup'] as String?,
      subscriptionGroupLevel = json['subscriptionGroupLevel'] as int?,
      localizations = _list(json['localizations'], ProductLocalization.fromJson);

  /// The store's id for it.
  final String productId;

  /// Its name in the Panel.
  final String displayName;

  /// Its description in the Panel.
  final String? description;

  /// `Consumable`, `NonConsumable`, `AutoRenewableSubscription` or `NonRenewingSubscription`.
  final String type;

  /// What buying it unlocks.
  final String? entitlementKey;

  /// For sorting and badges only. Show the user the store's own price.
  final double basePrice;

  /// The currency of [basePrice].
  final String baseCurrency;

  /// The country of [basePrice].
  final String baseRegion;

  /// Length of the subscription.
  final int? subscriptionDurationDays;

  /// Length of the free trial.
  final int? freeTrialDurationDays;

  /// Subscriptions a user can switch between.
  final String? subscriptionGroup;

  /// 1 is the highest.
  final int? subscriptionGroupLevel;

  /// Its texts by language.
  final List<ProductLocalization> localizations;
}

/// A product's texts in one language.
class ProductLocalization {
  /// Reads the server's JSON.
  ProductLocalization.fromJson(Map<String, dynamic> json)
    : locale = json['locale'] as String,
      name = json['name'] as String,
      description = json['description'] as String?,
      isDefault = json['isDefault'] as bool;

  /// Such as `en-US`.
  final String locale;

  /// The product's name.
  final String name;

  /// The product's description.
  final String? description;

  /// Use this one when the user's language is missing.
  final bool isDefault;
}

/// A device that push can reach.
class RegisteredDevice {
  /// Reads the server's JSON.
  RegisteredDevice.fromJson(Map<String, dynamic> json)
    : deviceId = json['deviceId'] as String,
      appUserId = json['appUserId'] as String;

  /// The device in the Panel.
  final String deviceId;

  /// The customer in the Panel; purchases attach to it.
  final String appUserId;
}

List<T> _list<T>(Object? json, T Function(Map<String, dynamic>) read) => [
  for (final item in json! as List) read(item as Map<String, dynamic>),
];
