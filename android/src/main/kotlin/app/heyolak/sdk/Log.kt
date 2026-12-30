package app.heyolak.sdk

/** The SDK's own log. Never holds a token, a device id or a user id. */
internal object Log {
    private const val TAG = "Heyolak"

    @Volatile
    var isVerbose = false

    /** Replaced in unit tests, where Android's log does not exist. */
    @Volatile
    var write: (isError: Boolean, message: String) -> Unit = { isError, message ->
        if (isError) android.util.Log.e(TAG, message) else android.util.Log.i(TAG, message)
    }

    inline fun info(message: () -> String) {
        if (isVerbose) write(false, message())
    }

    /** Mistakes in how the SDK is used: always shown. */
    fun error(message: String) = write(true, message)
}
