package zhou.solab

import org.jf.dexlib2.Opcode
import org.jf.dexlib2.immutable.instruction.ImmutableInstruction35c
import org.jf.dexlib2.immutable.reference.ImmutableMethodReference
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import zhou.solab.engine.ApkAnalyzer
import zhou.solab.engine.ElfFile
import zhou.solab.engine.SectionInfo
import zhou.solab.engine.outlineInstructionCount
import zhou.solab.engine.rawExecutableWindowSize
import zhou.solab.tools.InputBasisMeasurer
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.io.InputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

// Stage 9 batch 3 (APK-engine minors part 1): silent-corruption fixes.
class Stage9ApkMinorsTest {

    @get:Rule
    val tmp = TemporaryFolder()

    @Test
    fun axmlUtf8StringReadsByteCountSecond() {
        // m-01: char count first (2), byte count second (6) for a
        // 2-char Chinese string; swapped reading truncated it.
        val text = "中文"
        val utf8 = text.toByteArray(Charsets.UTF_8)
        val entry = byteArrayOf(text.length.toByte(), utf8.size.toByte()) + utf8 + byteArrayOf(0)
        assertEquals(text, ApkAxmlEditor.readUtf8String(entry, 0, entry.size))
    }

    @Test
    fun businessExcludeUsesSegmentBoundaries() {
        // m-12: "ics" must not match analytics/statistics/logistics.
        assertFalse(ApkAxmlEditor.isBusinessExcludedComponent("com.example.analytics.AdActivity"))
        assertFalse(ApkAxmlEditor.isBusinessExcludedComponent("com.example.statistics.Receiver"))
        assertFalse(ApkAxmlEditor.isBusinessExcludedComponent("com.example.logistics.Service"))
        assertTrue(ApkAxmlEditor.isBusinessExcludedComponent("com.example.vpn.BootReceiver"))
        assertTrue(ApkAxmlEditor.isBusinessExcludedComponent("com.example.OpenVpnService"))
        assertTrue(ApkAxmlEditor.isBusinessExcludedComponent("com.example.ProxyService"))
        assertTrue(ApkAxmlEditor.isBusinessExcludedComponent("com.example.ics.SharingService"))
    }

    @Test
    fun outlineInstructionCountPerArch() {
        // m-06
        assertEquals(50L, outlineInstructionCount("arm32", 100, thumb = true))
        assertEquals(25L, outlineInstructionCount("arm32", 100, thumb = false))
        assertEquals(25L, outlineInstructionCount("arm64", 100, thumb = false))
        assertEquals(100L, outlineInstructionCount("x86_64", 100, thumb = false))
    }

    @Test
    fun rawExecutableWindowSizeClampsCorruptElf() {
        // m-09: fileOffset past EOF used to throw from coerceIn.
        val elf = ElfFile(
            data = ByteArray(0), bits = 64, littleEndian = true, type = 3,
            machine = 183, entry = 0,
            sections = listOf(
                SectionInfo(".text", 1, 6, 0x1000, 0x100000, 0x7fffffffL, 0, 0, 4, 0),
            ),
            symbols = emptyList(), dynSymbols = emptyList(),
            relocations = emptyList(), strings = emptyList(),
        )
        assertEquals(0, rawExecutableWindowSize(elf, 0x1000, fileOffset = 5000, fileSize = 100))
        assertEquals(100, rawExecutableWindowSize(elf, 0x1000, fileOffset = 0, fileSize = 100))
    }

    @Test
    fun jadxClassBasisMatchesToolPath() {
        // m-50: heap 512 -> cap ~15MiB. Under cap: total. Over: max.
        val mib = 1024L * 1024
        assertEquals(15 * mib, InputBasisMeasurer.jadxClassBasisBytes(listOf(5 * mib, 5 * mib, 5 * mib), 512))
        assertEquals(8 * mib, InputBasisMeasurer.jadxClassBasisBytes(listOf(8 * mib, 8 * mib, 8 * mib, 8 * mib, 8 * mib), 512))
    }

    @Test
    fun directoryContentBytesExcludesRootApkOutputs() {
        // m-51
        val dir = tmp.newFolder("decode")
        File(dir, "classes.dex").writeBytes(ByteArray(100))
        File(dir, "previous.apk").writeBytes(ByteArray(1000))
        val assets = File(dir, "assets").apply { mkdirs() }
        File(assets, "payload.apk").writeBytes(ByteArray(50))
        assertEquals(1150L, InputBasisMeasurer.directoryContentBytes(dir))
        assertEquals(
            150L,
            InputBasisMeasurer.directoryContentBytes(dir, excludeRootApkOutputs = true),
        )
    }

    @Test
    fun offerLargestToleratesIntAndMissingSize() {
        // m-69
        val list = mutableListOf<Map<String, Any>>(
            mapOf("name" to "a", "size" to 10),
            mapOf("name" to "b"),
        )
        offerLargest(list, mapOf("name" to "c", "size" to 5L), cap = 2)
        assertEquals(setOf("a", "c"), list.map { it["name"] }.toSet())
    }

    @Test
    fun ahoScanStreamDoesNotCloseCallerAndPropagatesFailure() {
        // m-70
        var closed = false
        val input = object : ByteArrayInputStream("hello vip".toByteArray()) {
            override fun close() {
                closed = true
                super.close()
            }
        }
        assertEquals(setOf("vip"), ApkAhoCorasick(listOf("vip")).scanStream(input))
        assertFalse(closed)

        val failing = object : InputStream() {
            override fun read(): Int = throw IOException("boom")
        }
        try {
            ApkAhoCorasick(listOf("vip")).scanStream(failing)
            fail("scan failure must propagate, not return empty")
        } catch (expected: IOException) {
            // expected
        }
    }

    @Test
    fun mutf8NeedleMatchesSupplementaryChar() {
        // m-66: emoji in dex is MUTF-8 surrogate pair bytes.
        val needle = "a\uD83D\uDE00b"
        val dexBytes = byteArrayOf(0x11, 0x22) + ApkDexPatcher.mutf8Bytes(needle) + byteArrayOf(0x33)
        val hits = ApkAhoCorasick.bytePatterns(listOf(needle to ApkDexPatcher.mutf8Bytes(needle)))
            .scanStream(ByteArrayInputStream(dexBytes))
        assertEquals(setOf(needle), hits)
        // NUL is C0 80 in MUTF-8.
        assertTrue(ApkDexPatcher.mutf8Bytes("\u0000").contentEquals(byteArrayOf(0xC0.toByte(), 0x80.toByte())))
    }

    @Test
    fun callbackDetectionRejectsOnlyAndOnline() {
        // m-66
        assertFalse(ApkDexPatcher.isCallbackOrListener("only"))
        assertFalse(ApkDexPatcher.isCallbackOrListener("online"))
        assertTrue(ApkDexPatcher.isCallbackOrListener("onCreate"))
        assertTrue(ApkDexPatcher.isCallbackOrListener("oncreate"))
        assertTrue(ApkDexPatcher.isCallbackOrListener("setOnClickListener"))
    }

    @Test
    fun countdownDelayRegisterFollowsOverload() {
        // m-66: 3-arg postDelayed delay is register F (slot 3), not E.
        fun invoke(params: List<String>) = ImmutableInstruction35c(
            Opcode.INVOKE_VIRTUAL, 5, 0, 1, 2, 3, 4,
            ImmutableMethodReference("Landroid/os/Handler;", "postDelayed", params, "Z"),
        )
        // registers C=0 D=1 E=2 F=3 G=4
        assertEquals(2, ApkDexPatcher.countdownDelayRegister(
            invoke(listOf("Ljava/lang/Runnable;", "J"))))
        assertEquals(3, ApkDexPatcher.countdownDelayRegister(
            invoke(listOf("Ljava/lang/Runnable;", "Ljava/lang/Object;", "J"))))
    }

    @Test
    fun repackStripsManifestAndDuplicatesAndReports() {
        // m-37/m-68
        val source = File(tmp.root, "source.apk")
        // Raw STORED zip: ZipOutputStream refuses duplicate names,
        // which is exactly the hostile source shape under test.
        source.writeBytes(rawStoredZip(listOf(
            "classes.dex" to "dex-content",
            "META-INF/MANIFEST.MF" to "Manifest-Version: 1.0\r\n\r\n",
            "META-INF/CERT.SF" to "sig",
            "META-INF/CERT.RSA" to "rsa",
            "assets/a.txt" to "first",
            "assets/a.txt" to "second-duplicate",
        )))
        val output = File(tmp.root, "out.apk")
        val result = ApkStructuralOps.repack(source, output)
        val names = ZipFile(output).use { zip ->
            zip.entries().toList().map { it.name }
        }
        assertEquals(listOf("classes.dex", "assets/a.txt"), names)
        assertEquals(
            setOf("META-INF/MANIFEST.MF", "META-INF/CERT.SF", "META-INF/CERT.RSA"),
            result.strippedSignatureEntries.map { it.name }.toSet(),
        )
        assertEquals(listOf("assets/a.txt"), result.duplicateEntriesSkipped.map { it.name })
        val kept = ZipFile(output).use { zip ->
            zip.getInputStream(zip.getEntry("assets/a.txt")).readBytes().decodeToString()
        }
        assertEquals("first", kept)
    }

    private fun rawStoredZip(entries: List<Pair<String, String>>): ByteArray {
        val out = ByteArrayOutputStream()
        val central = ByteArrayOutputStream()
        fun u16(v: Int) { out.write(v and 0xFF); out.write((v shr 8) and 0xFF) }
        fun u32(v: Long) { for (i in 0..3) out.write(((v shr (8 * i)) and 0xFF).toInt()) }
        fun c16(v: Int) { central.write(v and 0xFF); central.write((v shr 8) and 0xFF) }
        fun c32(v: Long) { for (i in 0..3) central.write(((v shr (8 * i)) and 0xFF).toInt()) }
        for ((name, content) in entries) {
            val nameBytes = name.toByteArray(Charsets.UTF_8)
            val data = content.toByteArray(Charsets.UTF_8)
            val crc = java.util.zip.CRC32().apply { update(data) }.value
            val offset = out.size()
            u32(0x04034b50); u16(20); u16(0); u16(0); u16(0); u16(0x21)
            u32(crc); u32(data.size.toLong()); u32(data.size.toLong())
            u16(nameBytes.size); u16(0); out.write(nameBytes); out.write(data)
            c32(0x02014b50); c16(20); c16(20); c16(0); c16(0); c16(0); c16(0x21)
            c32(crc); c32(data.size.toLong()); c32(data.size.toLong())
            c16(nameBytes.size); c16(0); c16(0); c16(0); c16(0); c32(0); c32(offset.toLong())
            central.write(nameBytes)
        }
        val centralStart = out.size()
        out.write(central.toByteArray())
        u32(0x06054b50); u16(0); u16(0); u16(entries.size); u16(entries.size)
        u32(central.size().toLong()); u32(centralStart.toLong()); u16(0)
        return out.toByteArray()
    }

    @Test
    fun apkAnalyzerByteArrayReadsUnknownSizeDexHeader() {
        // m-67: DEFLATED entry without preset size/crc uses a data
        // descriptor, so ZipInputStream reports size -1.
        val dex = ByteArray(0x70)
        "dex\n035\u0000".toByteArray(Charsets.US_ASCII).copyInto(dex)
        val bytes = ByteArrayOutputStream().also { out ->
            ZipOutputStream(out).use { zip ->
                zip.putNextEntry(ZipEntry("classes.dex"))
                zip.write(dex)
                zip.closeEntry()
            }
        }.toByteArray()
        val report = ApkAnalyzer.analyze(bytes, "mem.apk")
        val dexFiles = report.getJSONArray("dexFiles")
        assertEquals(1, dexFiles.length())
        assertTrue(dexFiles.getJSONObject(0).getBoolean("valid"))
    }
}
