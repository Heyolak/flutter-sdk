package app.heyolak.sdk

import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.util.UUID

/** What the SDK remembers about this install. */
internal data class InstallState(
    /** The install's identity on the server. Made once, on the first launch. */
    val deviceId: String = UUID.randomUUID().toString(),
    val credential: Credential? = null,
    /** The user the app said is signed in. */
    val userId: String? = null,
    /** The user the server was last told. */
    val linkedUserId: String? = null,
    /** The last good answers, as the server sent them. */
    val entitlements: String? = null,
    val offerings: String? = null,
    /** The user's analytics choice; `null` until the app makes one. */
    val analyticsEnabled: Boolean? = null,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("deviceId", deviceId)
        .putOpt("credential", credential?.toJson())
        .putOpt("userId", userId)
        .putOpt("linkedUserId", linkedUserId)
        .putOpt("entitlements", entitlements)
        .putOpt("offerings", offerings)
        .putOpt("analyticsEnabled", analyticsEnabled)

    companion object {
        fun of(json: JSONObject) = InstallState(
            deviceId = json.getString("deviceId"),
            credential = json.optJSONObject("credential")?.let(Credential::of),
            userId = json.text("userId"),
            linkedUserId = json.text("linkedUserId"),
            entitlements = json.text("entitlements"),
            offerings = json.text("offerings"),
            analyticsEnabled = json.bool("analyticsEnabled"),
        )
    }
}

/**
 * Keeps an [InstallState] in memory and writes each change through. The file belongs in
 * `noBackupFilesDir`: a device id restored on a second phone would make two installs one.
 */
internal class InstallStore(private val file: File?) {
    private var state: InstallState? = null

    val current: InstallState
        @Synchronized get() = state ?: (read() ?: InstallState().also(::write)).also { state = it }

    /** Returns the new state. */
    @Synchronized
    fun update(change: (InstallState) -> InstallState): InstallState {
        val before = current
        val after = change(before)
        if (after != before) {
            state = after
            write(after)
        }
        return after
    }

    private fun read(): InstallState? = try {
        file?.takeIf(File::exists)?.let { InstallState.of(JSONObject(it.readText())) }
    } catch (e: IOException) {
        null
    } catch (e: JSONException) {
        null
    }

    private fun write(state: InstallState) {
        file?.replaceText(state.toJson().toString())
    }
}

/** A crash in the middle leaves the old text, never half of the new one. */
internal fun File.replaceText(text: String) {
    try {
        parentFile?.mkdirs()
        val next = File(parentFile, "$name.new")
        next.writeText(text)
        if (!next.renameTo(this)) throw IOException("rename failed")
    } catch (e: IOException) {
        Log.error("$name could not be saved: ${e.message}")
    }
}
