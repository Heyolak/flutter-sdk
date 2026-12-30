package app.heyolak.sdk

import android.app.Activity
import android.app.Application
import android.os.Bundle
import java.util.Collections
import java.util.WeakHashMap

/** Counts opens and sends events when the app leaves the screen. */
internal class Lifecycle(private val analytics: Analytics, private val tracksOpens: Boolean) :
    Application.ActivityLifecycleCallbacks {

    /** A set, not a count: the activity given to [start] may be reported again. */
    private val started: MutableSet<Activity> = Collections.newSetFromMap(WeakHashMap())
    private var isInForeground = false

    /** [visible] is an activity that was on screen before the SDK started, as in Flutter. */
    fun start(application: Application, visible: Activity?) {
        if (visible != null) onActivityStarted(visible)
        application.registerActivityLifecycleCallbacks(this)
    }

    override fun onActivityStarted(activity: Activity) {
        started += activity
        // The same activity comes back after a rotation, which is not an open.
        if (isInForeground) return
        isInForeground = true
        if (tracksOpens) analytics.open()
        // What a crash or a lost connection left behind.
        analytics.flushSoon()
    }

    override fun onActivityStopped(activity: Activity) {
        started -= activity
        if (started.isNotEmpty() || activity.isChangingConfigurations) return
        isInForeground = false
        analytics.flushSoon()
    }

    override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) = Unit
    override fun onActivityResumed(activity: Activity) = Unit
    override fun onActivityPaused(activity: Activity) = Unit
    override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit
    override fun onActivityDestroyed(activity: Activity) = Unit
}
