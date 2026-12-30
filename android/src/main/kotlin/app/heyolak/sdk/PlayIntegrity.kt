package app.heyolak.sdk

import android.content.Context
import com.google.android.play.core.integrity.IntegrityManagerFactory
import com.google.android.play.core.integrity.IntegrityServiceException
import com.google.android.play.core.integrity.IntegrityTokenRequest
import com.google.android.play.core.integrity.model.IntegrityErrorCode
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

internal class PlayIntegrity(context: Context, private val cloudProjectNumber: Long?) : IntegrityService {
    private val manager by lazy { IntegrityManagerFactory.create(context) }

    override suspend fun token(nonce: String): String = suspendCancellableCoroutine { done ->
        val request = IntegrityTokenRequest.builder().setNonce(nonce)
        cloudProjectNumber?.let(request::setCloudProjectNumber)
        manager.requestIntegrityToken(request.build())
            .addOnSuccessListener { done.resume(it.token()) }
            .addOnFailureListener { done.resumeWithException(refusal(it)) }
            .addOnCanceledListener { done.cancel() }
    }

    private fun refusal(error: Exception): HeyolakException {
        val code = (error as? IntegrityServiceException)?.errorCode
        return if (code in WITHOUT_PLAY) {
            HeyolakException.UnsupportedDevice("This device has no Google Play, which Play Integrity needs.")
        } else {
            HeyolakException.Attestation("Play Integrity failed: ${error.message}", error)
        }
    }

    private companion object {
        val WITHOUT_PLAY = setOf(IntegrityErrorCode.PLAY_STORE_NOT_FOUND, IntegrityErrorCode.PLAY_SERVICES_NOT_FOUND)
    }
}
