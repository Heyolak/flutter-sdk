package app.heyolak.sdk

/** How the SDK runs. The defaults are right for almost every app. */
public data class HeyolakOptions(
    /**
     * The app's id in the Panel. Only needed when the app's package name is not the one the
     * app has in the Panel, for example a debug build with a suffix.
     */
    val applicationId: String? = null,
    val baseUrl: String = DEFAULT_BASE_URL,
    /**
     * Set to `false` to collect nothing until you set `analytics.isEnabled = true`, for
     * example after the user agreed. A choice made with `isEnabled` is remembered.
     */
    val analyticsEnabled: Boolean = true,
    /** Counts an `open` each time the app comes to the foreground. */
    val tracksOpens: Boolean = true,
    /** Writes what the SDK does to Logcat. */
    val logging: Boolean = false,
    /** Your Google Cloud project number. Only for apps that are not installed from Google Play. */
    val cloudProjectNumber: Long? = null,
) {
    public companion object {
        public const val DEFAULT_BASE_URL: String = "https://api.heyolak.app"
    }
}
