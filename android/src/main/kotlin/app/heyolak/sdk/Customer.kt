package app.heyolak.sdk

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONObject

/** What is sent with a push token. */
internal data class DeviceInfo(val model: String?, val osVersion: String?, val appVersion: String?, val locale: String?)

/** Who uses this install, and what they own. */
internal class Customer(
    private val session: Session,
    private val store: InstallStore,
    private val device: () -> DeviceInfo,
) {
    private val linking = Mutex()

    // The user

    /** Remembered at once, so an app that is offline is linked by its next call. */
    suspend fun identify(userId: String) {
        val id = userId.trim()
        if (id.isEmpty() || id.codePointCount(0, id.length) > MAX_USER_ID) {
            throw HeyolakException.InvalidArgument("The user id must have 1 to $MAX_USER_ID characters.")
        }
        setUser(id)
        link()
    }

    suspend fun signOut() {
        setUser(null)
        link()
    }

    private fun setUser(userId: String?) {
        store.update {
            // The next user must never see what the last one owned.
            if (it.userId == userId) it else it.copy(userId = userId, entitlements = null)
        }
    }

    /** Tells the server who the user is, when it does not know yet. */
    suspend fun link() = linking.withLock {
        while (true) {
            val state = store.current
            if (state.userId == state.linkedUserId) return@withLock
            session.send(Request.post("api/v1/me/link", JSONObject().put("externalUserId", state.userId ?: JSONObject.NULL)))
            store.update { it.copy(linkedUserId = state.userId) }
        }
    }

    // What they own, what is sold

    /**
     * The server's JSON, or its last good answer when it cannot be asked. A paying user is
     * not locked out because the network failed.
     */
    suspend fun entitlements(): Answer {
        while (true) {
            val userId = store.current.userId
            try {
                link()
                val answer = Answer(session.send(Request.get("api/v1/me/entitlements")), isFromCache = false)
                Entitlements.of(answer)
                val state = store.update { if (it.userId == userId) it.copy(entitlements = answer.json) else it }
                // The user changed while this was on its way: it is somebody else's answer.
                if (state.userId == userId) return answer
            } catch (e: Exception) {
                if (store.current.userId == userId) return cached(store.current.entitlements, e)
            }
        }
    }

    suspend fun offerings(): Answer = try {
        val answer = Answer(session.send(Request.get("api/v1/offerings", mapOf("platform" to "Android"))), isFromCache = false)
        Offerings.of(answer)
        store.update { it.copy(offerings = answer.json) }
        answer
    } catch (e: Exception) {
        cached(store.current.offerings, e)
    }

    private fun cached(json: String?, error: Exception): Answer {
        if (error is CancellationException || json == null) throw error
        Log.info { "Using the last good answer: ${error.message}" }
        return Answer(json, isFromCache = true)
    }

    // Push

    suspend fun registerPush(token: String, metadata: Map<String, String>?): String {
        if (token.isBlank()) throw HeyolakException.InvalidArgument("The push token is empty.")
        val device = device()
        return session.send { credential ->
            val body = JSONObject()
                .put("applicationId", credential.applicationId)
                .put("pushToken", token)
                .put("platform", "Android")
                .putOpt("deviceModel", device.model)
                .putOpt("osVersion", device.osVersion)
                .putOpt("appVersion", device.appVersion)
                .putOpt("locale", device.locale)
                .putOpt("metadataJson", metadata?.let { JSONObject(it).toString() })
            Request.post("api/v1/devices/register", body)
        }
    }

    private companion object {
        const val MAX_USER_ID = 256
    }
}
