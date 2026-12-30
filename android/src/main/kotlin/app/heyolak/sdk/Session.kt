package app.heyolak.sdk

import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONObject
import java.util.Date

/** A device token and what it was issued for. */
internal data class Credential(val token: String, val expiresAt: Long, val applicationId: String) {
    /** Leaves a minute for the request itself. */
    fun isValid(now: Long): Boolean = expiresAt > now + 60_000

    fun toJson(): JSONObject =
        JSONObject().put("token", token).put("expiresAt", expiresAt).put("applicationId", applicationId)

    companion object {
        fun of(json: JSONObject) =
            Credential(json.getString("token"), json.getLong("expiresAt"), json.getString("applicationId"))
    }
}

/** Asks Google to vouch for this app and device. */
internal fun interface IntegrityService {
    suspend fun token(nonce: String): String
}

/**
 * Holds the device token: signs in with Play Integrity when there is none, once at a time,
 * and again when the server says it is no longer good.
 */
internal class Session(
    private val transport: Transport,
    private val integrity: IntegrityService,
    private val store: InstallStore,
    /** How the app is found in the Panel: by its own id, or by its package name. */
    private val applicationId: String?,
    private val packageName: String,
    private val now: () -> Date,
) {
    private val signingIn = Mutex()

    suspend fun credential(): Credential = valid() ?: signingIn.withLock { valid() ?: signIn() }

    /** Sends as this install. A refused token is replaced once; a second refusal is an error. */
    suspend fun send(build: (Credential) -> Request): String {
        val first = credential()
        try {
            return transport.send(build(first), first.token)
        } catch (e: HeyolakException.Server) {
            if (e.status != 401) throw e
        }
        store.update { if (it.credential?.token == first.token) it.copy(credential = null) else it }
        val second = credential()
        return transport.send(build(second), second.token)
    }

    suspend fun send(request: Request): String = send { request }

    private fun valid(): Credential? = store.current.credential?.takeIf { it.isValid(now().time) }

    private suspend fun signIn(): Credential {
        val app = findApp()
        val challenge = transport.send(Request.get("api/v1/auth/android/challenge"), null).parse { it.getString("challenge") }
        val body = JSONObject()
            .put("applicationId", app)
            .put("deviceId", store.current.deviceId)
            .put("integrityToken", integrity.token(challenge))
            .put("challenge", challenge)
        val credential = transport.send(Request.post("api/v1/auth/android/verify", body), null).parse {
            Credential(it.getString("token"), Dates.parse(it.getString("expiresAt")).time, app)
        }
        store.update { it.copy(credential = credential) }
        return credential
    }

    private suspend fun findApp(): String {
        val who = if (applicationId != null) "applicationId" to applicationId else "packageName" to packageName
        val answer = try {
            transport.send(Request.get("api/v1/auth/methods", mapOf(who, "platform" to "Android")), null)
        } catch (e: HeyolakException.Server) {
            if (e.status != 404) throw e
            throw HeyolakException.NotConfigured("${who.second} has no active Android platform in the Heyolak Panel.")
        }
        return answer.parse {
            if ("PlayIntegrity" !in it.texts("authMethods")) {
                throw HeyolakException.NotConfigured("Play Integrity is off for this app in the Heyolak Panel.")
            }
            it.getString("applicationId")
        }
    }
}
