package app.heyolak.sdk

import org.json.JSONObject

/** One thing the user did, as the server reads it. */
internal data class Event(
    val type: String,
    val screen: String? = null,
    val name: String? = null,
    val funnel: String? = null,
    val step: String? = null,
    val index: Int? = null,
    val count: Int? = null,
    /** `YYYY-MM-DD` (UTC). Missing means today. */
    val day: String? = null,
) {
    /** What the server counts it under: a batch may touch only so many of these. */
    val counter: String get() = if (type == STEP) "step|$funnel" else "$type|$day|$screen|$name"

    fun toJson(): JSONObject = JSONObject()
        .put("type", type)
        .putOpt("screen", screen)
        .putOpt("name", name)
        .putOpt("funnel", funnel)
        .putOpt("step", step)
        .putOpt("index", index)
        .putOpt("count", count)
        .putOpt("day", day)

    companion object {
        const val OPEN = "open"
        const val SCREEN = "screen"
        const val TAP = "tap"
        const val EVENT = "event"
        const val STEP = "step"

        fun of(json: JSONObject) = Event(
            json.getString("type"), json.text("screen"), json.text("name"), json.text("funnel"),
            json.text("step"), json.int("index"), json.int("count"), json.text("day"),
        )
    }
}

/** The server's rules, checked here first: one bad event would refuse its whole batch. */
internal object EventRules {
    const val MAX_EVENTS = 500
    const val MAX_COUNTERS = 80
    const val MAX_AGE_DAYS = 7
    private const val MAX_NAME = 64
    private val COUNTS = 1..10_000
    private val STEPS = 1..100
    private val NAME = Regex("[A-Za-z0-9 _.:/-]{1,$MAX_NAME}")

    /** `null` when the event is valid, else what is wrong with it. */
    fun problem(event: Event): String? {
        val names = when (event.type) {
            Event.SCREEN -> listOf("screen" to event.screen)
            Event.TAP -> listOf("screen" to event.screen, "name" to event.name)
            Event.EVENT -> listOf("name" to event.name)
            Event.STEP -> listOf("funnel" to event.funnel, "step" to event.step)
            else -> emptyList()
        }
        for ((field, value) in names) {
            if (!NAME.matches(value.orEmpty().trim())) {
                return "$field \"${value.orEmpty()}\" must have 1 to $MAX_NAME letters, digits, spaces or _ - . : /"
            }
        }
        if (event.count != null && event.count !in COUNTS) return "count must be ${COUNTS.first} to ${COUNTS.last}"
        if (event.type == Event.STEP && event.index !in STEPS) return "index must be ${STEPS.first} to ${STEPS.last}"
        return null
    }
}
