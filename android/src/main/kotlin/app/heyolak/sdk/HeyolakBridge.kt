package app.heyolak.sdk

import android.app.Activity
import android.content.Context
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import org.json.JSONException
import org.json.JSONObject
import java.net.URI
import java.net.URISyntaxException

/**
 * One entry point for Flutter, React Native and .NET: a method name and JSON in, JSON out.
 * The methods are the same on every platform: `BRIDGE.md` in ios-sdk. Kotlin apps use [Heyolak].
 */
public object HeyolakBridge {
    public fun interface Callback {
        /**
         * [result] is JSON, or `null` for no result; [errorCode] is `null` when it worked.
         * Called on any thread.
         */
        public fun onResult(result: String?, errorCode: String?, errorMessage: String?)
    }

    /** [context] is the activity on screen, when there is one: the app was opened before the SDK. */
    @JvmStatic
    public fun call(context: Context, method: String, arguments: String?, callback: Callback) {
        try {
            val json = if (arguments.isNullOrEmpty()) JSONObject() else JSONObject(arguments)
            // Done before returning, so events keep the order they were called in.
            if (method == "configure") {
                Heyolak.configure(context, options(json), visible = context as? Activity)
                return callback.onResult(null, null, null)
            }
            call(Heyolak.current ?: throw HeyolakException.InvalidArgument("Call configure first."), method, json, callback)
        } catch (e: Exception) {
            fail(e, callback)
        }
    }

    internal fun call(sdk: Heyolak, method: String, json: JSONObject, callback: Callback) {
        try {
            if (now(sdk, method, json)) return callback.onResult(null, null, null)
        } catch (e: Exception) {
            return fail(e, callback)
        }
        sdk.scope.launch {
            val result = try {
                later(sdk, method, json)
            } catch (e: Exception) {
                return@launch fail(e, callback)
            }
            callback.onResult(result, null, null)
        }
    }

    /** Whether [method] is one of those done at once. */
    private fun now(sdk: Heyolak, method: String, json: JSONObject): Boolean {
        val analytics = sdk.analytics
        when (method) {
            "screen" -> analytics.screen(json.getString("name"))
            "tap" -> analytics.tap(json.getString("name"), json.getString("screen"), json.int("count") ?: 1)
            "event" -> analytics.event(json.getString("name"), json.int("count") ?: 1)
            "step" -> analytics.step(json.getString("step"), json.getInt("index"), json.getString("funnel"))
            "setAnalyticsEnabled" -> analytics.isEnabled = json.getBoolean("enabled")
            else -> return false
        }
        return true
    }

    private suspend fun later(sdk: Heyolak, method: String, json: JSONObject): String? {
        when (method) {
            "identify" -> sdk.identify(json.getString("userId"))
            "signOut" -> sdk.signOut()
            "entitlements" -> return sdk.customer.entitlements().toJson()
            "cachedEntitlements" -> return sdk.cachedEntitlementsAnswer?.toJson()
            "offerings" -> return sdk.customer.offerings().toJson()
            "registerPush" -> {
                val metadata = json.optJSONObject("metadata")?.let { m -> m.keys().asSequence().associateWith(m::getString) }
                return sdk.customer.registerPush(json.getString("token"), metadata)
            }
            "accessToken" -> return JSONObject().put("token", sdk.accessToken()).toString()
            "flush" -> sdk.analytics.flush()
            "deleteAnalytics" -> sdk.analytics.deleteData()
            else -> throw HeyolakException.InvalidArgument("There is no method \"$method\".")
        }
        return null
    }

    private fun options(json: JSONObject): HeyolakOptions {
        val defaults = HeyolakOptions()
        val baseUrl = json.text("baseUrl") ?: defaults.baseUrl
        val host = try { URI(baseUrl).host } catch (_: URISyntaxException) { null }
        host ?: throw HeyolakException.InvalidArgument("\"baseUrl\" is not a URL.")
        return HeyolakOptions(
            applicationId = json.text("applicationId"),
            baseUrl = baseUrl,
            analyticsEnabled = json.bool("analyticsEnabled") ?: defaults.analyticsEnabled,
            tracksOpens = json.bool("tracksOpens") ?: defaults.tracksOpens,
            logging = json.bool("logging") ?: defaults.logging,
            cloudProjectNumber = if (json.isNull("cloudProjectNumber")) null else json.getLong("cloudProjectNumber"),
        )
    }

    /** The server's own JSON, with `isFromCache` added. */
    private fun Answer.toJson(): String = json.parse { it.put("isFromCache", isFromCache).toString() }

    private fun fail(error: Exception, callback: Callback) = when (error) {
        is HeyolakException -> callback.onResult(null, error.code, error.message)
        is JSONException -> callback.onResult(null, "invalid_argument", error.message)
        is CancellationException -> callback.onResult(null, "cancelled", "Cancelled.")
        else -> throw error
    }
}
