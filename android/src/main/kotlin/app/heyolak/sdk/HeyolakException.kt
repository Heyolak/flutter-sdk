package app.heyolak.sdk

import java.io.IOException

/** [code] is a stable name for the error, the same in every Heyolak SDK. */
public sealed class HeyolakException(public val code: String, message: String, cause: Throwable? = null) :
    IOException(message, cause) {

    /** This device has no Google Play, so it cannot prove the app is genuine. */
    public class UnsupportedDevice(message: String) : HeyolakException("unsupported_device", message)

    /** Sign-in is not set up for this app in the Panel. The message says what is missing. */
    public class NotConfigured(message: String) : HeyolakException("not_configured", message)

    /** Google refused to vouch for the app, or could not be reached. */
    public class Attestation(message: String, cause: Throwable? = null) : HeyolakException("attestation", message, cause)

    /** No connection to the server. */
    public class Network(message: String, cause: Throwable? = null) : HeyolakException("network", message, cause)

    /** The server refused the request. [serverCode] is its `code`, when it sent one. */
    public class Server(public val status: Int, public val serverCode: String?, message: String) :
        HeyolakException("server", "The server answered $status: $message")

    /** The server sent something this version of the SDK cannot read. */
    public class InvalidResponse(message: String, cause: Throwable? = null) :
        HeyolakException("invalid_response", message, cause)

    /** A value passed to the SDK is not valid. */
    public class InvalidArgument(message: String) : HeyolakException("invalid_argument", message)
}
