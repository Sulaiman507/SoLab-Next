package zhou.solab.tools

import org.bouncycastle.asn1.x500.X500Name
import org.bouncycastle.cert.jcajce.JcaX509CertificateConverter
import org.bouncycastle.cert.jcajce.JcaX509v3CertificateBuilder
import org.bouncycastle.operator.jcajce.JcaContentSignerBuilder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayOutputStream
import java.io.File
import java.math.BigInteger
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.KeyPairGenerator
import java.security.cert.X509Certificate
import java.util.Date
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

// M-08 + M-10 (Stage 5 batch 2): signing schemes are measured with
// ApkVerifier on the finished artifact, and installApk validates
// before any PackageInstaller session exists. Fixtures use a real
// binary AndroidManifest.xml because apksig verify() throws on a
// text or missing manifest instead of returning a failed Result.
// M-09 is deliberately not claimed here: whether v1 survives the
// data-multiplexed path needs a real multiplexed output on device;
// the measurement fields asserted below are the instrument for it.
class ApkSignInstallMeasurementTest {

    @Test
    fun v2v3OnlySigningMeasuresWithoutV1() {
        val dir = tempDir()
        try {
            val input = makeApk(dir, "input.apk")
            val output = File(dir, "signed.apk")
            val (key, cert) = generateRsaKey()
            // The red case for M-08: v1 disabled at signing time must
            // not come back reported as v1.
            SolabApkBuildTool.signApkWithKey(
                input, output, key, cert, minSdk = 26, v1Enabled = false,
            )
            val measurement = ApkSignatureMeasurement.measure(output)
            assertTrue(measurement.verified)
            assertFalse(measurement.verifiedUsingV1)
            assertTrue(measurement.verifiedUsingV2)
            assertTrue(measurement.verifiedUsingV3)
            assertEquals(listOf("v2", "v3"), measurement.schemes)
            val json = measurement.toJson()
            assertTrue(json.getBoolean("signingVerified"))
            assertEquals("[\"v2\",\"v3\"]", json.getJSONArray("signingSchemes").toString())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun unsignedApkMeasuresUnverifiedWithIssues() {
        val dir = tempDir()
        try {
            val apk = makeApk(dir, "unsigned.apk")
            val measurement = ApkSignatureMeasurement.measure(apk)
            assertFalse(measurement.verified)
            assertEquals(emptyList<String>(), measurement.schemes)
            assertTrue(measurement.issues.isNotEmpty())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun malformedManifestMeasuresUnverifiedInBand() {
        val dir = tempDir()
        try {
            val apk = File(dir, "broken.apk")
            ZipOutputStream(apk.outputStream()).use { zip ->
                zip.putNextEntry(ZipEntry("AndroidManifest.xml"))
                zip.write("<manifest package=\"com.test.min\"/>".toByteArray())
                zip.closeEntry()
            }
            // verify() throws here; the measurement must report it,
            // not propagate it to sign/install callers.
            val measurement = ApkSignatureMeasurement.measure(apk)
            assertFalse(measurement.verified)
            assertTrue(measurement.verificationError != null)
            assertEquals(emptyList<String>(), measurement.schemes)
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun preInstallCheckRejectsMissingAndDisguisedFiles() {
        val dir = tempDir()
        try {
            val missing = ApkInstallTool.preInstallCheck(File(dir, "nope.apk"))
            assertFalse(missing.ok)
            assertEquals("APK_NOT_FOUND", missing.installStatus)
            assertEquals("ARTIFACT_MISSING", missing.failureReason)

            val disguised = File(dir, "notes.txt").apply {
                writeText("not an apk at all")
            }
            val wrongName = ApkInstallTool.preInstallCheck(disguised)
            assertFalse(wrongName.ok)
            assertEquals("INVALID", wrongName.installStatus)
            assertEquals("INSTALL_INVALID_APK", wrongName.failureReason)

            // Text content wearing an .apk name: extension passes,
            // apksig measurement must refuse it before any session.
            val fakeApk = File(dir, "fake.apk").apply {
                writeText("still not an apk")
            }
            val fake = ApkInstallTool.preInstallCheck(fakeApk)
            assertFalse(fake.ok)
            assertEquals("INVALID", fake.installStatus)
            assertEquals("INSTALL_INVALID_APK", fake.failureReason)
            assertTrue(fake.measurement != null)
            assertFalse(fake.measurement!!.verified)
            val status = fake.toStatusMap()
            assertEquals(false, status["signingVerified"])
            assertTrue(status.containsKey("signingVerificationIssues"))
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun preInstallCheckRejectsUnsignedAndAcceptsSigned() {
        val dir = tempDir()
        try {
            val unsigned = makeApk(dir, "unsigned.apk")
            val rejected = ApkInstallTool.preInstallCheck(unsigned)
            assertFalse(rejected.ok)
            assertEquals("INVALID", rejected.installStatus)
            assertEquals("INSTALL_INVALID_APK", rejected.failureReason)

            val signed = File(dir, "signed.apk")
            val (key, cert) = generateRsaKey()
            SolabApkBuildTool.signApkWithKey(
                unsigned, signed, key, cert, minSdk = 26, v1Enabled = false,
            )
            val accepted = ApkInstallTool.preInstallCheck(signed)
            assertTrue(accepted.ok)
            assertTrue(accepted.measurement!!.verified)
            assertEquals(listOf("v2", "v3"), accepted.measurement!!.schemes)
            // Uppercase extension is still an APK name.
            val upper = File(dir, "SIGNED.APK")
            signed.copyTo(upper)
            assertTrue(ApkInstallTool.preInstallCheck(upper).ok)
        } finally {
            dir.deleteRecursively()
        }
    }

    private fun tempDir(): File =
        kotlin.io.path.createTempDirectory("apk-sign-install-test").toFile()

    private fun makeApk(dir: File, name: String): File {
        val apk = File(dir, name)
        ZipOutputStream(apk.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("AndroidManifest.xml"))
            zip.write(binaryManifest(minSdk = 26))
            zip.closeEntry()
            zip.putNextEntry(ZipEntry("classes.dex"))
            zip.write(ByteArray(0x70))
            zip.closeEntry()
        }
        return apk
    }

    private fun generateRsaKey(): Pair<java.security.PrivateKey, X509Certificate> {
        val kp = KeyPairGenerator.getInstance("RSA").apply { initialize(2048) }
            .generateKeyPair()
        val now = System.currentTimeMillis()
        val dn = X500Name("CN=Test, O=SoLab, C=CN")
        val builder = JcaX509v3CertificateBuilder(
            dn, BigInteger.valueOf(now), Date(now - 1000),
            Date(now + 86400000L * 365), dn, kp.public,
        )
        val signer = JcaContentSignerBuilder("SHA256withRSA").build(kp.private)
        val cert = JcaX509CertificateConverter().getCertificate(builder.build(signer))
        return kp.private to cert
    }

    // Minimal binary AndroidManifest.xml: manifest package attr plus
    // uses-sdk minSdkVersion, enough for apksig and aapt2 to parse.
    // Same builder as ApkArchiveCertificatesTest.
    private fun binaryManifest(minSdk: Int): ByteArray {
        val strings = listOf(
            "http://schemas.android.com/apk/res/android", "android",
            "manifest", "com.test.min", "package", "uses-sdk",
            "minSdkVersion", "application",
        )
        val idx = strings.withIndex().associate { it.value to it.index }
        val none = -1
        fun buffer(size: Int): ByteBuffer =
            ByteBuffer.allocate(size).order(ByteOrder.LITTLE_ENDIAN)

        // UTF-8 string pool chunk.
        val poolData = ByteArrayOutputStream()
        val offsets = mutableListOf<Int>()
        strings.forEach { s ->
            offsets.add(poolData.size())
            val bytes = s.toByteArray(Charsets.UTF_8)
            poolData.write(s.length)
            poolData.write(bytes.size)
            poolData.write(bytes)
            poolData.write(0)
        }
        val poolHeader = 28
        var poolSize = poolHeader + 4 * strings.size + poolData.size()
        poolSize = (poolSize + 3) and 3.inv()
        val pool = buffer(poolSize)
        pool.putShort(0x0001).putShort(poolHeader.toShort()).putInt(poolSize)
        pool.putInt(strings.size).putInt(0).putInt(0x100)
        pool.putInt(poolHeader + 4 * strings.size).putInt(0)
        offsets.forEach { pool.putInt(it) }
        pool.put(poolData.toByteArray())

        // Resource map: minSdkVersion string -> android attr id.
        val resMap = buffer(8 + 4 * strings.size)
        resMap.putShort(0x0180).putShort(8).putInt(8 + 4 * strings.size)
        strings.forEach { s ->
            resMap.putInt(if (s == "minSdkVersion") 0x0101020c else 0)
        }

        fun node(type: Int, body: ByteArray): ByteArray {
            val out = buffer(16 + body.size)
            out.putShort(type.toShort()).putShort(16).putInt(16 + body.size)
            out.putInt(1).putInt(none)
            out.put(body)
            return out.array()
        }
        fun startElement(
            ns: Int,
            name: Int,
            attrs: List<IntArray>,
        ): ByteArray {
            val body = buffer(20 + 20 * attrs.size)
            body.putInt(ns).putInt(name)
            body.putShort(20).putShort(20).putShort(attrs.size.toShort())
            body.putShort(0).putShort(0).putShort(0)
            attrs.forEach { attr ->
                body.putInt(attr[0]).putInt(attr[1]).putInt(attr[2])
                body.putShort(8).put(0).put(attr[3].toByte()).putInt(attr[4])
            }
            return node(0x0102, body.array())
        }
        fun endElement(ns: Int, name: Int): ByteArray {
            val body = buffer(8)
            body.putInt(ns).putInt(name)
            return node(0x0103, body.array())
        }
        fun namespace(type: Int): ByteArray {
            val body = buffer(8)
            body.putInt(idx.getValue("android"))
            body.putInt(idx.getValue("http://schemas.android.com/apk/res/android"))
            return node(type, body.array())
        }

        val chunks = ByteArrayOutputStream()
        chunks.write(pool.array())
        chunks.write(resMap.array())
        chunks.write(namespace(0x0100))
        chunks.write(
            startElement(
                none,
                idx.getValue("manifest"),
                listOf(
                    intArrayOf(
                        none, idx.getValue("package"),
                        idx.getValue("com.test.min"), 0x03,
                        idx.getValue("com.test.min"),
                    ),
                ),
            ),
        )
        chunks.write(
            startElement(
                none,
                idx.getValue("uses-sdk"),
                listOf(
                    intArrayOf(
                        idx.getValue("http://schemas.android.com/apk/res/android"),
                        idx.getValue("minSdkVersion"), none, 0x10, minSdk,
                    ),
                ),
            ),
        )
        chunks.write(endElement(none, idx.getValue("uses-sdk")))
        chunks.write(startElement(none, idx.getValue("application"), emptyList()))
        chunks.write(endElement(none, idx.getValue("application")))
        chunks.write(endElement(none, idx.getValue("manifest")))
        chunks.write(namespace(0x0101))

        val body = chunks.toByteArray()
        val out = buffer(8 + body.size)
        out.putShort(0x0003).putShort(8).putInt(8 + body.size)
        out.put(body)
        return out.array()
    }
}
