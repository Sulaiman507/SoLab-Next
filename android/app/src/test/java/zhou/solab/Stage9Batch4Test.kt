package zhou.solab

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import zhou.solab.engine.BlutterResultStore
import zhou.solab.engine.DynamicEntryInfo
import zhou.solab.engine.ElfFile
import zhou.solab.engine.ElfOverviewBuilder
import zhou.solab.engine.ElfParser
import zhou.solab.engine.PpPostings
import zhou.solab.engine.ProgramHeaderInfo
import zhou.solab.engine.SectionInfo
import zhou.solab.engine.SemanticPostings
import zhou.solab.tools.ArscResourceReader
import zhou.solab.tools.DexIo
import zhou.solab.tools.FileOpsTool
import zhou.solab.tools.SolabDexKitTool
import java.io.ByteArrayInputStream
import java.io.DataOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.file.Files
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

// Stage 9 batch 4 (APK-engine minors part 2) regression tests.
class Stage9Batch4Test {

    private fun le16(bytes: ByteArray, off: Int, value: Int) {
        bytes[off] = (value and 0xff).toByte()
        bytes[off + 1] = ((value shr 8) and 0xff).toByte()
    }

    private fun le32(bytes: ByteArray, off: Int, value: Long) {
        for (i in 0 until 4) bytes[off + i] = ((value shr (8 * i)) and 0xff).toByte()
    }

    private fun le64(bytes: ByteArray, off: Int, value: Long) {
        for (i in 0 until 8) bytes[off + i] = ((value shr (8 * i)) and 0xff).toByte()
    }

    // m-13: corrupt chunk size must not wrap the bounds check.
    @Test
    fun axmlFilterSurvivesCorruptChunkSize() {
        val bytes = ByteArray(64)
        le16(bytes, 0, 0x0003)
        le16(bytes, 2, 8)
        le32(bytes, 4, 64)
        le16(bytes, 8, 0x0102)
        le16(bytes, 10, 16)
        le32(bytes, 12, 0xFFFFFFFFL)
        val out = ApkAxmlEditor.filterElements(bytes) { true }
        assertEquals(64, out.size)
    }

    // m-35: UTF-16 length overflow reads as empty, not a crash.
    @Test
    fun arscUtf16LengthOverflowIsEmpty() {
        val bytes = ByteArray(64)
        le16(bytes, 0, 0x0001)
        le16(bytes, 2, 28)
        le32(bytes, 4, 64)
        le32(bytes, 8, 1)
        le32(bytes, 20, 32)
        le32(bytes, 28, 0)
        le16(bytes, 32, 0xFFFF)
        le16(bytes, 34, 0xFFFF)
        val pool = ArscResourceReader.readStringPool(bytes, 0)
        assertEquals(listOf(""), pool)
    }

    // m-60: extended section numbering + corrupt reloc table.
    @Test
    fun elfParserExtendedNumberingAndCorruptReloc() {
        val bytes = ByteArray(64 + 64 * 3)
        bytes[0] = 0x7f
        bytes[1] = 'E'.code.toByte()
        bytes[2] = 'L'.code.toByte()
        bytes[3] = 'F'.code.toByte()
        bytes[4] = 2
        bytes[5] = 1
        le16(bytes, 16, 3)
        le16(bytes, 18, 183)
        le64(bytes, 40, 64)
        le16(bytes, 58, 64)
        le16(bytes, 60, 0)
        le16(bytes, 62, 0xFFFF)
        // section[0]: sh_size = real count 3, sh_link = shstrndx 2
        le64(bytes, 64 + 32, 3)
        le32(bytes, 64 + 40, 2)
        // section[1]: RELA with a huge claimed size past EOF
        val s1 = 64 + 64
        le32(bytes, s1 + 4, 4)
        le64(bytes, s1 + 24, 200)
        le64(bytes, s1 + 32, 0x7FFFFFFFL)
        le64(bytes, s1 + 56, 24)
        // section[2]: strtab
        val s2 = 64 + 128
        le32(bytes, s2 + 4, 3)
        le64(bytes, s2 + 24, 240)
        le64(bytes, s2 + 32, 16)
        val elf = ElfParser(bytes).parse()
        assertEquals(3, elf.sections.size)
        assertTrue(elf.relocations.size <= 2)
    }

    // m-62: dynstr via DT_STRTAB segment, build-id note parse,
    // NX unknown without PT_GNU_STACK, entropy alone is not OLLVM.
    @Test
    fun overviewSegmentDynstrBuildIdAndNxUnknown() {
        val bytes = ByteArray(4096) { (it * 37 % 251).toByte() }
        val dynstr = "\u0000libfoo.so\u0000libbar.so\u0000".toByteArray(Charsets.UTF_8)
        dynstr.copyInto(bytes, 512)
        // PT_NOTE at 1024: namesz=4 descsz=20 type=3 name GNU\0
        le32(bytes, 1024, 4)
        le32(bytes, 1028, 20)
        le32(bytes, 1032, 3)
        "GNU\u0000".toByteArray(Charsets.UTF_8).copyInto(bytes, 1036)
        for (i in 0 until 20) bytes[1040 + i] = (i + 1).toByte()
        val elf = ElfFile(
            data = bytes,
            bits = 64,
            littleEndian = true,
            type = 3,
            machine = 183,
            entry = 0,
            sections = emptyList(),
            symbols = emptyList(),
            dynSymbols = emptyList(),
            relocations = emptyList(),
            strings = emptyList(),
            programHeaders = listOf(
                ProgramHeaderInfo(1, 5, 0, 0x10000, 0x10000, 4096, 4096, 0x1000),
                ProgramHeaderInfo(4, 4, 1024, 0x10400, 0x10400, 56, 56, 4),
            ),
            dynamicEntries = listOf(
                DynamicEntryInfo(5, 0x10200),
                DynamicEntryInfo(10, dynstr.size.toLong()),
                DynamicEntryInfo(1, 1),
                DynamicEntryInfo(1, 11),
                DynamicEntryInfo(14, 1),
            ),
        )
        val overview = ElfOverviewBuilder.build(elf, bytes, "libx.so", "00")
        val needed = overview.getJSONArray("neededLibraries")
        assertEquals(2, needed.length())
        assertEquals("libfoo.so", needed.getJSONObject(0).getString("name"))
        val flags = overview.getJSONObject("flags")
        assertFalse(flags.getBoolean("nxKnown"))
        assertFalse(flags.getBoolean("nx"))
        assertFalse(flags.getBoolean("ollvm"))
        assertTrue(overview.toString().contains("0102030405060708090a0b0c0d0e0f1011121314"))
    }

    // m-20: corrupt postings counts are rejected before allocation.
    @Test
    fun corruptPostingsCountsRejected() {
        val dir = Files.createTempDirectory("s9b4-postings").toFile()
        try {
            File(dir, SemanticPostings.FILE_NAME).outputStream().use { raw ->
                DataOutputStream(raw).use { out ->
                    out.writeInt(SemanticPostings.MAGIC)
                    out.writeInt(5_000_000)
                }
            }
            assertNull(SemanticPostings.read(dir))

            File(dir, "pp.txt").writeText("[pp+0x0] x\n")
            PpPostings.sidecar(dir).outputStream().use { raw ->
                DataOutputStream(raw).use { out ->
                    out.writeInt(0x50504932)
                    out.writeInt(2)
                    out.writeLong(File(dir, "pp.txt").lastModified())
                    out.writeLong(File(dir, "pp.txt").length())
                    out.writeInt(Int.MAX_VALUE)
                }
            }
            assertNull(PpPostings.get(dir))
        } finally {
            dir.deleteRecursively()
        }
    }

    // m-17: commit after cancel does not flip status to succeeded.
    @Test
    fun blutterCommitAfterCancelStaysCancelled() {
        val root = Files.createTempDirectory("s9b4-blutter").toFile()
        try {
            val store = BlutterResultStore(root, true)
            val jobId = store.create(JSONObject())
            assertTrue(store.cancel(jobId))
            store.commit(jobId, JSONObject().put("status", "succeeded"), "a".repeat(64))
            assertEquals("cancelled", store.get(jobId)!!.getString("status"))
            store.update(jobId, "failed", "runner_execution")
            assertEquals("cancelled", store.get(jobId)!!.getString("status"))
        } finally {
            root.deleteRecursively()
        }
    }

    // m-23: bounded dex extraction rejects oversize actual bytes.
    @Test
    fun boundedDexExtractionEnforcesCaps() {
        val dir = Files.createTempDirectory("s9b4-dex").toFile()
        try {
            val out = File(dir, "classes.dex")
            try {
                DexIo.extractEntryBounded(
                    ByteArrayInputStream(ByteArray(1024)),
                    DexIo.MAX_DEX_ENTRY_BYTES + 1,
                    out,
                )
                fail("declared oversize must throw")
            } catch (expected: IllegalStateException) {
                // expected
            }
            val written = DexIo.extractEntryBounded(
                ByteArrayInputStream(ByteArray(1024)),
                -1,
                out,
            )
            assertEquals(1024L, written)
            try {
                DexIo.extractEntryBounded(
                    ByteArrayInputStream(ByteArray(1024)),
                    -1,
                    out,
                    DexIo.MAX_DEX_TOTAL_BYTES,
                )
                fail("aggregate oversize must throw")
            } catch (expected: IllegalStateException) {
                // expected
            }
        } finally {
            dir.deleteRecursively()
        }
    }

    // m-58: canonical qid does not double the L prefix.
    @Test
    fun canonicalMethodQidForms() {
        assertEquals(
            "Lcom/foo/Bar;->run()V",
            SolabDexKitTool.canonicalMethodQid("Lcom/foo/Bar;", "run", "()V"),
        )
        assertEquals(
            "Lcom/foo/Bar;->run()V",
            SolabDexKitTool.canonicalMethodQid("com.foo.Bar", "run", "()V"),
        )
        assertEquals(
            "LLog;->run()V",
            SolabDexKitTool.canonicalMethodQid("Log", "run", "()V"),
        )
    }

    // m-33/m-34: replace defaults to dryRun; unzip rejects illegal
    // entries before writing anything.
    @Test
    fun fileOpsReplaceDryRunAndUnzipPreflight() {
        val root = Files.createTempDirectory("s9b4-fileops").toFile()
        try {
            val text = File(root, "a.txt").apply { writeText("hello world") }
            val replace = FileOpsTool.handle(
                JSONObject()
                    .put("action", "replace")
                    .put("allowedRoots", JSONArray().put(root.absolutePath))
                    .put("path", text.absolutePath)
                    .put("find", "world")
                    .put("replacement", "solab"),
            )
            assertTrue(replace.toString(), replace.getBoolean("ok"))
            assertTrue(replace.getBoolean("dryRun"))
            assertEquals("hello world", text.readText())

            val zip = File(root, "bad.zip")
            ZipOutputStream(zip.outputStream().buffered()).use { out ->
                out.putNextEntry(ZipEntry("good.txt"))
                out.write("good".toByteArray())
                out.closeEntry()
                out.putNextEntry(ZipEntry("../evil.txt"))
                out.write("evil".toByteArray())
                out.closeEntry()
            }
            val dest = File(root, "out")
            val unzip = FileOpsTool.handle(
                JSONObject()
                    .put("action", "unzip")
                    .put("allowedRoots", JSONArray().put(root.absolutePath))
                    .put("path", zip.absolutePath)
                    .put("outputDir", dest.absolutePath)
                    .put("dryRun", false),
            )
            assertFalse(unzip.toString(), unzip.getBoolean("ok"))
            assertFalse(File(dest, "good.txt").exists())
        } finally {
            root.deleteRecursively()
        }
    }
}
