package zhou.solab.tools

import com.android.apksig.ApkVerifier
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.CancellationException

// M-08 (Stage 5 batch 2): measured signing schemes, never asserted.
// One ApkVerifier pass over a finished APK, shared by apk_sign (report
// what was actually produced) and installApk (refuse an unverifiable
// file before a PackageInstaller session exists). Note the apksig
// semantics this inherits: when the manifest minSdk is >= 24, v1 is
// ignored by design and verifiedUsingV1 is false even if JAR signature
// files are present; that is a measurement result, not a conflict
// (see ApkArchiveTool.hasV1Conflict). For the data-multiplexed signing
// path this measurement is also the M-09 evidence: verifiedUsingV1 on
// a real multiplexed output answers whether the v1 signature survived
// DataMultiplexing.optimize, which the code alone cannot prove.
object ApkSignatureMeasurement {

    data class Measurement(
        val verified: Boolean,
        val verifiedUsingV1: Boolean,
        val verifiedUsingV2: Boolean,
        val verifiedUsingV3: Boolean,
        val verificationError: String?,
        val issues: List<String>,
    ) {
        // Only schemes apksig actually verified with; empty when the
        // APK did not verify. Callers must not pad this list.
        val schemes: List<String>
            get() = buildList {
                if (verifiedUsingV1) add("v1")
                if (verifiedUsingV2) add("v2")
                if (verifiedUsingV3) add("v3")
            }

        fun toJson(): JSONObject {
            val json = JSONObject()
                .put("signingVerified", verified)
                .put("verifiedUsingV1", verifiedUsingV1)
                .put("verifiedUsingV2", verifiedUsingV2)
                .put("verifiedUsingV3", verifiedUsingV3)
                .put("signingSchemes", JSONArray(schemes))
            if (issues.isNotEmpty()) {
                json.put("signingVerificationIssues", JSONArray(issues))
            }
            if (verificationError != null) {
                json.put("signingVerificationError", verificationError)
            }
            return json
        }

        fun toStatusFields(): Map<String, Any?> = buildMap {
            put("signingVerified", verified)
            put("verifiedUsingV1", verifiedUsingV1)
            put("verifiedUsingV2", verifiedUsingV2)
            put("verifiedUsingV3", verifiedUsingV3)
            put("signingSchemes", schemes)
            if (issues.isNotEmpty()) put("signingVerificationIssues", issues)
            if (verificationError != null) {
                put("signingVerificationError", verificationError)
            }
        }
    }

    // verify() throws on a missing or malformed binary manifest instead
    // of returning a failed Result; that is reported in-band as
    // verified=false with the error, never as a thrown surprise for
    // callers deciding whether a file may proceed. Errors (OOM and
    // kin) still propagate: they are not a verdict about the APK.
    fun measure(apk: File): Measurement =
        try {
            val result = ApkVerifier.Builder(apk).build().verify()
            Measurement(
                verified = result.isVerified,
                verifiedUsingV1 = result.isVerifiedUsingV1Scheme,
                verifiedUsingV2 = result.isVerifiedUsingV2Scheme,
                verifiedUsingV3 = result.isVerifiedUsingV3Scheme,
                verificationError = null,
                issues = ApkArchiveTool.verificationIssues(result),
            )
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            val error = "${e.javaClass.simpleName}: ${e.message ?: "验签未能完成"}"
            Measurement(
                verified = false,
                verifiedUsingV1 = false,
                verifiedUsingV2 = false,
                verifiedUsingV3 = false,
                verificationError = error,
                issues = listOf(error),
            )
        }
}
