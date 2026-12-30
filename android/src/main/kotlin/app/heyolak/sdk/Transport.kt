package app.heyolak.sdk

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URI
import java.net.URLEncoder

internal data class Request(
    val method: String,
    val path: String,
    val query: Map<String, String> = emptyMap(),
    val body: JSONObject? = null,
) {
    companion object {
        fun get(path: String, query: Map<String, String> = emptyMap()) = Request("GET", path, query)
        fun post(path: String, body: JSONObject) = Request("POST", path, body = body)
        fun delete(path: String) = Request("DELETE", path)
    }
}

internal fun interface Transport {
    /** The body of a successful answer; every other outcome is a [HeyolakException]. */
    suspend fun send(request: Request, token: String?): String
}

internal class HttpTransport(private val baseUrl: String) : Transport {
    override suspend fun send(request: Request, token: String?): String = withContext(Dispatchers.IO) {
        try {
            exchange(request, token)
        } catch (e: HeyolakException) {
            throw e
        } catch (e: IOException) {
            throw HeyolakException.Network(e.message ?: "No connection.", e)
        }
    }

    private fun exchange(request: Request, token: String?): String {
        val connection = URI(address(request)).toURL().openConnection() as HttpURLConnection
        try {
            connection.requestMethod = request.method
            connection.connectTimeout = TIMEOUT_MS
            connection.readTimeout = TIMEOUT_MS
            connection.useCaches = false
            connection.setRequestProperty("User-Agent", "heyolak-android/$SDK_VERSION")
            token?.let { connection.setRequestProperty("Authorization", "Bearer $it") }
            request.body?.let { body ->
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                connection.outputStream.use { it.write(body.toString().toByteArray()) }
            }
            val status = connection.responseCode
            Log.info { "${request.method} ${request.path} → $status" }
            val isSuccess = status in 200..299
            val stream = if (isSuccess) connection.inputStream else connection.errorStream
            val text = stream?.use { it.readBytes().decodeToString() }.orEmpty()
            if (!isSuccess) throw failure(status, text)
            return text
        } finally {
            connection.disconnect()
        }
    }

    private fun address(request: Request): String {
        val query = request.query.entries.joinToString("&") { (name, value) -> "$name=${URLEncoder.encode(value, "UTF-8")}" }
        return "${baseUrl.trimEnd('/')}/${request.path}" + if (query.isEmpty()) "" else "?$query"
    }

    companion object {
        const val SDK_VERSION = "0.1.0"
        private const val TIMEOUT_MS = 20_000

        /** Errors come as `{message}` or as a problem with `detail`; some carry a `code`. */
        fun failure(status: Int, body: String): HeyolakException.Server {
            val json = try { JSONObject(body) } catch (_: JSONException) { JSONObject() }
            val message = listOf("detail", "message", "title").firstNotNullOfOrNull(json::text) ?: "No message."
            return HeyolakException.Server(status, json.text("code"), message)
        }
    }
}
