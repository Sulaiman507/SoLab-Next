package zhou.solab.tools

import org.bouncycastle.asn1.x500.X500Name
import org.bouncycastle.cert.jcajce.JcaX509CertificateConverter
import org.bouncycastle.cert.jcajce.JcaX509v3CertificateBuilder
import org.bouncycastle.operator.jcajce.JcaContentSignerBuilder
import org.json.JSONObject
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

// M-01 (Stage 4 batch 3): certificates must not silently return [] for
// an APK carrying v1 signature files, and unverified certificates must
// never feed the identity verdict. Fixtures use a real binary
// AndroidManifest.xml because apksig verify() throws on a text or
// missing manifest instead of returning a failed Result.
class ApkArchiveCertificatesTest {

    @Test
    fun unsignedWithoutMetaInfReportsEmptyWithoutConflict() {
        val dir = tempDir()
        try {
            val apk = makeApk(dir, "unsigned.apk", emptyMap())
            val result = certificates(apk)
            assertTrue(result.getBoolean("ok"))
            assertFalse(result.getBoolean("verified"))
            assertEquals(0, result.getJSONArray("certificates").length())
            assertEquals(0, result.getJSONArray("v1SignatureFiles").length())
            assertEquals(0, result.getInt("v1SignatureFilesTotal"))
            assertFalse(result.has("v1Conflict"))
            assertFalse(result.getBoolean("certificatesUnreliable"))
            assertFalse(result.getBoolean("selfSignedByToolchain"))
            assertFalse(result.getBoolean("processedArtifact"))
            assertTrue(
                result.getJSONArray("verificationIssues").toString()
                    .contains("JAR_SIG_NO_MANIFEST"),
            )
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun fakeV1FilesAreEnumeratedAndFlaggedUnreliable() {
        val dir = tempDir()
        try {
            val apk = makeApk(
                dir,
                "fake-v1.apk",
                mapOf(
                    "META-INF/MANIFEST.MF" to "Manifest-Version: 1.0\r\n\r\n",
                    "META-INF/BNDLTOOL.SF" to "Signature-Version: 1.0\r\n\r\n",
                    "META-INF/BNDLTOOL.RSA" to "garbage-not-pkcs7",
                ),
            )
            val result = certificates(apk)
            assertTrue(result.getBoolean("ok"))
            assertFalse(result.getBoolean("verified"))
            assertFalse(result.getBoolean("verifiedUsingV1"))
            assertEquals(0, result.getJSONArray("certificates").length())
            val files = result.getJSONArray("v1SignatureFiles").toString()
            assertTrue(files.contains("META-INF/BNDLTOOL.RSA"))
            assertTrue(files.contains("META-INF/BNDLTOOL.SF"))
            assertTrue(files.contains("META-INF/MANIFEST.MF"))
            assertEquals(3, result.getInt("v1SignatureFilesTotal"))
            assertTrue(result.has("v1Conflict"))
            assertTrue(result.getString("v1Conflict").contains("BNDLTOOL.RSA"))
            assertTrue(result.getBoolean("certificatesUnreliable"))
            assertTrue(result.has("certificatesNote"))
            assertTrue(
                result.getJSONArray("verificationIssues").toString()
                    .contains("JAR_SIG_PARSE_EXCEPTION"),
            )
            // Planted META-INF files claim no identity.
            assertFalse(result.getBoolean("selfSignedByToolchain"))
            assertFalse(result.getBoolean("processedArtifact"))
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun malformedManifestStillReturnsV1Evidence() {
        val dir = tempDir()
        try {
            val apk = File(dir, "broken.apk")
            ZipOutputStream(apk.outputStream()).use { zip ->
                zip.putNextEntry(ZipEntry("AndroidManifest.xml"))
                zip.write("<manifest package=\"com.test.min\"/>".toByteArray())
                zip.closeEntry()
                zip.putNextEntry(ZipEntry("META-INF/BNDLTOOL.RSA"))
                zip.write("garbage-not-pkcs7".toByteArray())
                zip.closeEntry()
            }
            val result = certificates(apk)
            // verify() throws here; the zip evidence must survive in-band
            // instead of collapsing into CERTIFICATE_READ_FAILED.
            assertTrue(result.getBoolean("ok"))
            assertFalse(result.getBoolean("verified"))
            assertTrue(result.has("verificationError"))
            assertEquals(1, result.getInt("v1SignatureFilesTotal"))
            assertTrue(result.has("v1Conflict"))
            assertTrue(result.getBoolean("certificatesUnreliable"))
            assertFalse(result.getBoolean("selfSignedByToolchain"))
            assertFalse(result.getBoolean("processedArtifact"))
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun signedApkReportsVerifiedCertificatesWithoutFalseConflict() {
        val dir = tempDir()
        try {
            val input = makeApk(dir, "input.apk", emptyMap())
            val output = File(dir, "signed.apk")
            val (key, cert) = generateRsaKey()
            SolabApkBuildTool.signApkWithKey(input, output, key, cert, minSdk = 26)
            val result = certificates(output)
            assertTrue(result.getBoolean("ok"))
            assertTrue(result.getBoolean("verified"))
            assertTrue(result.getBoolean("verifiedUsingV2"))
            assertEquals(1, result.getJSONArray("certificates").length())
            assertTrue(result.getInt("v1SignatureFilesTotal") > 0)
            // minSdk 26: apksig ignores v1 by design (v1=false, no v1
            // errors). That is not a conflict on a verified APK.
            assertFalse(result.has("v1Conflict"))
            assertFalse(result.getBoolean("certificatesUnreliable"))
            assertFalse(result.getBoolean("selfSignedByToolchain"))
            assertFalse(result.getBoolean("processedArtifact"))
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun v1FileRuleAndUnreliableTruthTable() {
        assertTrue(ApkArchiveTool.isV1SignatureFile("META-INF/MANIFEST.MF"))
        assertTrue(ApkArchiveTool.isV1SignatureFile("META-INF/A.RSA"))
        assertTrue(ApkArchiveTool.isV1SignatureFile("META-INF/A.dsa"))
        assertTrue(ApkArchiveTool.isV1SignatureFile("META-INF/A.EC"))
        assertTrue(ApkArchiveTool.isV1SignatureFile("META-INF/A.SF"))
        assertFalse(ApkArchiveTool.isV1SignatureFile("META-INF/A.TXT"))
        assertFalse(ApkArchiveTool.isV1SignatureFile("META-INF/services/A.RSA.txt"))
        assertFalse(ApkArchiveTool.isV1SignatureFile("assets/A.RSA"))
        assertFalse(ApkArchiveTool.isV1SignatureFile("META-INF/manifest.mf"))

        assertTrue(ApkArchiveTool.certificatesUnreliable(0, 1, false))
        assertTrue(ApkArchiveTool.certificatesUnreliable(1, 0, false))
        assertFalse(ApkArchiveTool.certificatesUnreliable(0, 0, false))
        assertFalse(ApkArchiveTool.certificatesUnreliable(1, 3, true))
    }

    private fun tempDir(): File =
        kotlin.io.path.createTempDirectory("apk-certificates-test").toFile()

    private fun certificates(apk: File): JSONObject = ApkArchiveTool.handle(
        JSONObject().put("path", apk.absolutePath).put("action", "certificates"),
    )

    private fun makeApk(dir: File, name: String, extra: Map<String, String>): File {
        val apk = File(dir, name)
        ZipOutputStream(apk.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("AndroidManifest.xml"))
            zip.write(binaryManifest(minSdk = 26))
            zip.closeEntry()
            zip.putNextEntry(ZipEntry("classes.dex"))
            zip.write(ByteArray(0x70))
            zip.closeEntry()
            extra.forEach { (entry, content) ->
                zip.putNextEntry(ZipEntry(entry))
                zip.write(content.toByteArray())
                zip.closeEntry()
            }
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
