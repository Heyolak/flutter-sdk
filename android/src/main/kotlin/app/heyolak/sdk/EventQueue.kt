package app.heyolak.sdk

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.util.Date
import java.util.concurrent.Executors

/**
 * Events waiting to be sent, in the order they happened. Kept in a file, so what happened
 * before a crash, or while offline, is still sent.
 */
internal class EventQueue(private val file: File?) {
    data class Entry(val id: Long, val event: Event)

    private val entries: ArrayDeque<Entry> by lazy(::read)
    private var nextId = 0L
    private var isWriting = false
    private val disk by lazy { Executors.newSingleThreadExecutor { Thread(it, "heyolak-events").apply { isDaemon = true } } }

    val size: Int @Synchronized get() = entries.size

    @Synchronized
    fun add(event: Event) {
        val queue = entries
        queue.addLast(Entry(nextId++, event))
        while (queue.size > CAPACITY) queue.removeFirst()
        write()
    }

    /** The oldest events that fit in one batch. Events too old for the server are dropped. */
    @Synchronized
    fun nextBatch(now: Date): List<Entry> {
        val today = Dates.day(now)
        val oldest = Dates.day(now, EventRules.MAX_AGE_DAYS)
        entries.removeAll { (it.event.day ?: today) < oldest }
        val counters = HashSet<String>()
        return entries.asSequence()
            .take(EventRules.MAX_EVENTS)
            .takeWhile { counters.add(it.event.counter); counters.size <= EventRules.MAX_COUNTERS }
            // Today is left out: the server uses its own, whatever the device's clock says.
            .map { if ((it.event.day ?: today) >= today) it.copy(event = it.event.copy(day = null)) else it }
            .toList()
    }

    @Synchronized
    fun removeThrough(id: Long) {
        entries.removeAll { it.id <= id }
        write()
    }

    @Synchronized
    fun clear() {
        entries.clear()
        write()
    }

    private fun read(): ArrayDeque<Entry> {
        val saved = try {
            file?.takeIf(File::exists)?.let { JSONArray(it.readText()).map(Event::of) }
        } catch (e: IOException) {
            null
        } catch (e: JSONException) {
            null
        }
        return saved.orEmpty().mapTo(ArrayDeque()) { Entry(nextId++, it) }
    }

    /** Writes soon, off the caller's thread; many changes at once make one write. */
    private fun write() {
        if (file == null || isWriting) return
        isWriting = true
        disk.execute { file.replaceText(snapshot()) }
    }

    @Synchronized
    private fun snapshot(): String {
        isWriting = false
        return JSONArray(entries.map { it.event.toJson() }).toString()
    }

    /** Returns when everything so far is on disk. */
    fun waitForWrites() {
        disk.submit {}.get()
    }

    companion object {
        const val CAPACITY = 2000
    }
}
