package app.heyolak.sdk

import org.json.JSONObject
import java.math.BigDecimal
import java.util.Date

/** What the user owns. */
public data class Entitlements(
    val appUserId: String?,
    val externalUserId: String?,
    val entitlements: List<Entitlement>,
    /** `true` when the server could not be asked and this is its last good answer. */
    val isFromCache: Boolean,
) {
    /** Whether a feature is unlocked, by its key (`"pro"`), never by a product id. */
    public fun isActive(key: String): Boolean = entitlements.any { it.key == key && it.isActive }

    internal companion object {
        fun of(answer: Answer) = answer.json.parse { json ->
            Entitlements(
                appUserId = json.text("appUserId"),
                externalUserId = json.text("externalUserId"),
                entitlements = json.getJSONArray("entitlements").map(Entitlement::of),
                isFromCache = answer.isFromCache,
            )
        }
    }
}

public data class Entitlement(
    val key: String,
    val isActive: Boolean,
    /** `null` when it does not end. */
    val expiresAt: Date?,
    val autoRenews: Boolean?,
    /** Consumables only. */
    val remainingQuantity: Int?,
    /** `Purchase` or `Grant`. */
    val source: String?,
    /** `Production` or `Sandbox`. */
    val environment: String?,
    val productIds: List<String>,
    val platforms: List<String>,
) {
    internal companion object {
        fun of(json: JSONObject) = Entitlement(
            key = json.getString("key"),
            isActive = json.getBoolean("isActive"),
            expiresAt = json.date("expiresAt"),
            autoRenews = json.bool("autoRenews"),
            remainingQuantity = json.int("remainingQuantity"),
            source = json.text("source"),
            environment = json.text("environment"),
            productIds = json.texts("productIds"),
            platforms = json.texts("platforms"),
        )
    }
}

/** What the app sells on this platform. */
public data class Offerings(
    val applicationId: String,
    val platform: String,
    val products: List<OfferedProduct>,
    /** `true` when the server could not be asked and this is its last good answer. */
    val isFromCache: Boolean,
) {
    /** Pass these to Play Billing's `queryProductDetails`. */
    val productIds: List<String> get() = products.map { it.productId }

    internal companion object {
        fun of(answer: Answer) = answer.json.parse { json ->
            Offerings(
                applicationId = json.getString("applicationId"),
                platform = json.getString("platform"),
                products = json.getJSONArray("products").map(OfferedProduct::of),
                isFromCache = answer.isFromCache,
            )
        }
    }
}

public data class OfferedProduct(
    val productId: String,
    val displayName: String,
    val description: String?,
    /** `Consumable`, `NonConsumable`, `AutoRenewableSubscription` or `NonRenewingSubscription`. */
    val type: String,
    /** What buying it unlocks. */
    val entitlementKey: String?,
    /** For sorting and badges only. Show the user Play Billing's `formattedPrice`. */
    val basePrice: BigDecimal,
    val baseCurrency: String,
    val baseRegion: String,
    val subscriptionDurationDays: Int?,
    val freeTrialDurationDays: Int?,
    val subscriptionGroup: String?,
    val subscriptionGroupLevel: Int?,
    val localizations: List<Localization>,
) {
    public data class Localization(
        val locale: String,
        val name: String,
        val description: String?,
        val isDefault: Boolean,
    )

    internal companion object {
        fun of(json: JSONObject) = OfferedProduct(
            productId = json.getString("productId"),
            displayName = json.getString("displayName"),
            description = json.text("description"),
            type = json.getString("type"),
            entitlementKey = json.text("entitlementKey"),
            basePrice = BigDecimal(json.get("basePrice").toString()),
            baseCurrency = json.getString("baseCurrency"),
            baseRegion = json.getString("baseRegion"),
            subscriptionDurationDays = json.int("subscriptionDurationDays"),
            freeTrialDurationDays = json.int("freeTrialDurationDays"),
            subscriptionGroup = json.text("subscriptionGroup"),
            subscriptionGroupLevel = json.int("subscriptionGroupLevel"),
            localizations = json.getJSONArray("localizations").map {
                Localization(it.getString("locale"), it.getString("name"), it.text("description"), it.getBoolean("isDefault"))
            },
        )
    }
}

/** A device that push can reach. */
public data class RegisteredDevice(
    val deviceId: String,
    /** The customer in the Panel; purchases attach to it. */
    val appUserId: String,
) {
    internal companion object {
        fun of(json: String) = json.parse { RegisteredDevice(it.getString("deviceId"), it.getString("appUserId")) }
    }
}

/** JSON from the server, and whether it is fresh. */
internal class Answer(val json: String, val isFromCache: Boolean)
