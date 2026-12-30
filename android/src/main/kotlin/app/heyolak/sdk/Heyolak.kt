package app.heyolak.sdk

import android.app.Activity
import android.app.Application
import android.content.Context
import android.os.Build
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import java.io.File
import java.net.URI
import java.util.Date
import java.util.Locale

/**
 * Heyolak in your app: device sign-in, what the user owns, what you sell, push and analytics.
 *
 * ```kotlin
 * Heyolak.configure(this)                                  // once, in Application.onCreate
 * Heyolak.shared.identify(user.id)                         // when your user signs in
 * val isPro = Heyolak.shared.entitlements().isActive("pro")
 * Heyolak.shared.analytics.screen("Home")
 * ```
 *
 * The SDK signs the install in by itself, on the first call that needs it. Every `suspend`
 * function can be called from any thread and fails with a [HeyolakException].
 */
public class Heyolak internal constructor(
    options: HeyolakOptions,
    transport: Transport,
    integrity: IntegrityService,
    packageName: String,
    private val store: InstallStore,
    queue: EventQueue,
    device: () -> DeviceInfo,
    internal val scope: CoroutineScope,
    now: () -> Date = ::Date,
) {
    private val session = Session(transport, integrity, store, options.applicationId, packageName, now)
    internal val customer = Customer(session, store, device)

    public val analytics: Analytics =
        Analytics(queue, store, session, customer, options.analyticsEnabled, scope, now)

    // The user

    /** The user id given to [identify], or `null` when nobody is signed in. */
    public val userId: String? get() = store.current.userId

    /**
     * Says who is using this install. Call it when your user signs in.
     *
     * Use the same value as Play Billing's `setObfuscatedAccountId`: that is what joins a
     * purchase to the user, on every device. Without a connection it throws, but the user is
     * remembered and linked by the next call that reaches the server.
     */
    public suspend fun identify(userId: String): Unit = customer.identify(userId)

    /** Call it when your user signs out, or the next person here inherits the subscription. */
    public suspend fun signOut(): Unit = customer.signOut()

    // Purchases

    /** What the user owns. Without a connection, the last good answer. */
    public suspend fun entitlements(): Entitlements = Entitlements.of(customer.entitlements())

    /** The last good answer, without asking: for the first screen, before [entitlements]. */
    public val cachedEntitlements: Entitlements? get() = cachedEntitlementsAnswer?.let(Entitlements::of)

    internal val cachedEntitlementsAnswer: Answer?
        get() = store.current.entitlements?.let { Answer(it, isFromCache = true) }

    /** What the app sells here. Without a connection, the last good answer. */
    public suspend fun offerings(): Offerings = Offerings.of(customer.offerings())

    // Push

    /** Lets push reach this device. Call it on every launch and from `onNewToken`. */
    public suspend fun registerPush(token: String, metadata: Map<String, String>? = null): RegisteredDevice =
        RegisteredDevice.of(customer.registerPush(token, metadata))

    // Your own backend

    /**
     * A token that proves to your backend that the call comes from your genuine app. Ask for
     * it before each call: the SDK keeps it and renews it.
     */
    public suspend fun accessToken(): String = session.credential().token

    public companion object {
        @Volatile
        internal var current: Heyolak? = null
            private set

        /** The SDK. Call [configure] first. */
        @JvmStatic
        public val shared: Heyolak
            get() = checkNotNull(current) { "Call Heyolak.configure() before Heyolak.shared." }

        /** Starts the SDK. Call it once, in `Application.onCreate`; later calls change nothing. */
        @JvmStatic
        @JvmOverloads
        public fun configure(context: Context, options: HeyolakOptions = HeyolakOptions()): Unit =
            configure(context, options, visible = null)

        @Synchronized
        internal fun configure(context: Context, options: HeyolakOptions, visible: Activity?) {
            if (current != null) return Log.info { "Already configured." }
            Log.isVerbose = options.logging
            val application = context.applicationContext as Application
            // One app on another server, or another app id, is another install.
            val name = "${URI(options.baseUrl).host}.${options.applicationId ?: application.packageName}"
            val folder = File(application.noBackupFilesDir, "app.heyolak.sdk")
            val sdk = Heyolak(
                options = options,
                transport = HttpTransport(options.baseUrl),
                integrity = PlayIntegrity(application, options.cloudProjectNumber),
                packageName = application.packageName,
                store = InstallStore(File(folder, "$name.json")),
                queue = EventQueue(File(folder, "$name.events.json")),
                device = { device(application) },
                scope = CoroutineScope(SupervisorJob() + Dispatchers.Default),
            )
            current = sdk
            Lifecycle(sdk.analytics, options.tracksOpens).start(application, visible)
        }

        private fun device(context: Context) = DeviceInfo(
            model = "${Build.MANUFACTURER} ${Build.MODEL}",
            osVersion = Build.VERSION.RELEASE,
            appVersion = context.packageManager.getPackageInfo(context.packageName, 0).versionName,
            locale = Locale.getDefault().toLanguageTag(),
        )
    }
}
