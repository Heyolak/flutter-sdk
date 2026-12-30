package app.heyolak.sdk

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.text.ParseException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** `null` for a missing field and for JSON's `null`; `optString` gives the text "null". */
internal fun JSONObject.text(name: String): String? = if (isNull(name)) null else getString(name)
internal fun JSONObject.int(name: String): Int? = if (isNull(name)) null else getInt(name)
internal fun JSONObject.bool(name: String): Boolean? = if (isNull(name)) null else getBoolean(name)
internal fun JSONObject.date(name: String): Date? = text(name)?.let(Dates::parse)
internal fun JSONObject.texts(name: String): List<String> = getJSONArray(name).let { a -> List(a.length(), a::getString) }
internal fun <T> JSONArray.map(read: (JSONObject) -> T): List<T> = List(length()) { read(getJSONObject(it)) }

/** Runs [read] on the server's answer; what it cannot read is an [HeyolakException.InvalidResponse]. */
internal fun <T> String.parse(read: (JSONObject) -> T): T = try {
    read(JSONObject(this))
} catch (e: JSONException) {
    throw HeyolakException.InvalidResponse("The server's answer could not be read: ${e.message}", e)
}

internal object Dates {
    /** The server writes UTC with seven digits of a second, more than Java reads: they are cut. */
    fun parse(text: String): Date = try {
        format("yyyy-MM-dd'T'HH:mm:ss'Z'").parse(text.replace(Regex("""\.\d+"""), ""))!!
    } catch (e: ParseException) {
        throw JSONException("Not a date: $text")
    }

    /** `YYYY-MM-DD` in UTC, as analytics days are written. */
    fun day(date: Date, daysBack: Int = 0): String =
        format("yyyy-MM-dd").format(Date(date.time - daysBack * MILLIS_PER_DAY))

    /** Not shared: `SimpleDateFormat` is not thread-safe. */
    private fun format(pattern: String) =
        SimpleDateFormat(pattern, Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }

    private const val MILLIS_PER_DAY = 86_400_000L
}
