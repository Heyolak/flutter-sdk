package app.heyolak.sdk

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject
import java.util.Date

/**
 * Counts what users do. Calls return at once and can come from any thread; events are kept
 * on the device and sent in batches when the app leaves the screen.
 *
 * Names have 1 to 64 letters, digits, spaces or `_ - . : /`. Use fixed names (`Home`), never
 * text about the user. An event with a bad name is not counted, and the log says why.
 */
public class Analytics internal constructor(
    private val queue: EventQueue,
    private val store: InstallStore,
    private val session: Session,
    private val customer: Customer,
    private val enabledByDefault: Boolean,
    private val scope: CoroutineScope,
    private val now: () -> Date,
) {
    private val sending = Mutex()

    @Volatile
    private var retryAfter = 0L

    /** Whether anything is collected. Turning it off also drops what was not sent yet. */
    public var isEnabled: Boolean
        get() = store.current.analyticsEnabled ?: enabledByDefault
        set(value) {
            store.update { it.copy(analyticsEnabled = value) }
            if (!value) queue.clear()
        }

    /** A screen was shown. */
    public fun screen(name: String): Unit = add(Event(Event.SCREEN, screen = name))

    /** Something on a screen was tapped or, on Android TV, selected. */
    @JvmOverloads
    public fun tap(name: String, screen: String, count: Int = 1): Unit =
        add(Event(Event.TAP, screen = screen, name = name, count = count))

    /** An event of your own. Send one when something fails, too: it shows why users leave. */
    @JvmOverloads
    public fun event(name: String, count: Int = 1): Unit = add(Event(Event.EVENT, name = name, count = count))

    /** A step of a flow was reached, numbered from 1. */
    public fun step(step: String, index: Int, funnel: String): Unit =
        add(Event(Event.STEP, funnel = funnel, step = step, index = index))

    /** Sends what is waiting. The SDK does this when the app leaves the screen. */
    public suspend fun flush() {
        // Whoever is sending already sends everything there is.
        if (!sending.tryLock()) return sending.withLock {}
        try {
            if (queue.size > 0) sendAll()
        } finally {
            sending.unlock()
        }
    }

    /** Deletes this install's analytics from the server, for a user who asks. */
    public suspend fun deleteData() {
        queue.clear()
        sending.withLock { session.send(Request.delete("api/v1/me/analytics")) }
    }

    internal fun open() = add(Event(Event.OPEN))

    internal fun flushSoon() {
        scope.launch { flush() }
    }

    private fun add(event: Event) {
        if (!isEnabled) return
        EventRules.problem(event)?.let { return Log.error("Event not counted: $it") }
        queue.add(event.copy(day = Dates.day(now())))
        // Long sessions (a TV left on) are sent from time to time too, but not again right
        // after a failure: the queue stays long until one succeeds.
        if (queue.size >= FLUSH_AT && now().time >= retryAfter) flushSoon()
    }

    private suspend fun sendAll() {
        // Without the link the server counts a paying user as free. Not worth losing events for.
        try {
            customer.link()
        } catch (e: HeyolakException) {
            Log.info { "The user is linked later: ${e.message}" }
        }
        while (true) {
            val batch = queue.nextBatch(now())
            if (batch.isEmpty()) return
            try {
                val body = JSONObject().put("events", JSONArray(batch.map { it.event.toJson() }))
                val dropped = session.send(Request.post("api/v1/analytics/events", body)).parse { it.texts("dropped") }
                if (dropped.isNotEmpty()) Log.error("This app uses more than 500 names. Not counted: ${dropped.joinToString()}")
            } catch (e: CancellationException) {
                throw e
            } catch (e: HeyolakException.InvalidResponse) {
                Log.info { "The batch was taken, its answer was not readable." }
            } catch (e: HeyolakException) {
                if ((e as? HeyolakException.Server)?.status != 400) {
                    Log.info { "Events are kept for later: ${e.message}" }
                    retryAfter = now().time + 60_000
                    return
                }
                // It would be refused every time, and hold up everything after it.
                Log.error("The server refused a batch of events: ${e.message}")
            }
            queue.removeThrough(batch.last().id)
        }
    }

    private companion object {
        const val FLUSH_AT = 100
    }
}
