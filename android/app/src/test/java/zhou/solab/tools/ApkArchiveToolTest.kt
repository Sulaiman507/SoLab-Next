package zhou.solab.tools

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class ApkArchiveToolTest {
    @Test
    fun listsAndReadsArchiveEntriesInBoundedWindows() {
        val dir = kotlin.io.path.createTempDirectory("apk-archive-test").toFile()
        try {
            val apk = File(dir, "sample.apk")
            ZipOutputStream(apk.outputStream()).use { zip ->
                zip.putNextEntry(ZipEntry("assets/first.txt"))
                zip.write("first entry".toByteArray())
                zip.closeEntry()
                zip.putNextEntry(ZipEntry("assets/second.bin"))
                zip.write(byteArrayOf(0, 1, 2, 3))
                zip.closeEntry()
                zip.putNextEntry(ZipEntry("res/raw/third.txt"))
                zip.write("third entry resource_value".toByteArray())
                zip.closeEntry()
            }

            val list = ApkArchiveTool.handle(
                JSONObject().put("path", apk.absolutePath).put("action", "list").put("query", "assets/").put("limit", 1),
            )
            assertTrue(list.getBoolean("ok"))
            assertEquals(2, list.getInt("total"))
            assertEquals(1, list.getJSONArray("entries").length())
            assertEquals(1, list.getInt("nextOffset"))

            val text = ApkArchiveTool.handle(
                JSONObject().put("path", apk.absolutePath).put("action", "read").put("entry", "assets/first.txt").put("limit", 5),
            )
            assertTrue(text.getBoolean("ok"))
            assertEquals("UTF-8", text.getString("encoding"))
            assertEquals("first", text.getString("content"))
            assertTrue(text.getBoolean("truncated"))

            val binary = ApkArchiveTool.handle(
                JSONObject().put("path", apk.absolutePath).put("action", "read").put("entry", "assets/second.bin"),
            )
            assertTrue(binary.getBoolean("ok"))
            assertEquals("binary", binary.getString("encoding"))
            assertEquals("00 01 02 03", binary.getString("hexPreview"))
            assertFalse(binary.getBoolean("truncated"))

            val strings = ApkArchiveTool.handle(
                JSONObject().put("path", apk.absolutePath).put("action", "strings").put("entry", "res/raw/third.txt").put("minLen", 8),
            )
            assertTrue(strings.getBoolean("ok"))
            assertTrue(strings.getJSONArray("strings").toString().contains("resource_value"))
        } finally {
            dir.deleteRecursively()
        }
    }

    // M-14: cap is heap/8 clamped to 16..64 MiB.
    @Test
    fun archiveEntryCapScalesWithHeapAndClamps() {
        assertEquals(16L * 1024 * 1024, ApkArchiveTool.archiveEntryCapBytes(64))
        assertEquals(32L * 1024 * 1024, ApkArchiveTool.archiveEntryCapBytes(256))
        assertEquals(64L * 1024 * 1024, ApkArchiveTool.archiveEntryCapBytes(512))
        assertEquals(64L * 1024 * 1024, ApkArchiveTool.archiveEntryCapBytes(4096))
    }

    // M-14: declared size over cap is refused before reading, a
    // lying declared size is caught while streaming, and an unknown
    // size is capped the same way. Exact-size entries read whole.
    @Test
    fun readEntryCappedRefusesOversizedDeclaredLyingAndUnknown() {
        val cap = 1024L
        try {
            ApkArchiveTool.readEntryCapped(
                ByteArrayInputStream(ByteArray(0)), "classes.dex", cap + 1, cap,
            )
            fail("declared oversized entry must be refused")
        } catch (expected: ApkArchiveTool.ArchiveEntryTooLargeException) {
            assertEquals("classes.dex", expected.entryName)
        }
        try {
            ApkArchiveTool.readEntryCapped(
                ByteArrayInputStream(ByteArray(4096)), "classes.dex", 16, cap,
            )
            fail("lying declared size must be caught while streaming")
        } catch (expected: ApkArchiveTool.ArchiveEntryTooLargeException) {
            assertTrue(expected.entrySize > cap)
        }
        try {
            ApkArchiveTool.readEntryCapped(
                ByteArrayInputStream(ByteArray(4096)), "resources.arsc", -1, cap,
            )
            fail("unknown size must still be capped")
        } catch (expected: ApkArchiveTool.ArchiveEntryTooLargeException) {
            assertEquals("resources.arsc", expected.entryName)
        }
        val exact = ApkArchiveTool.readEntryCapped(
            ByteArrayInputStream(byteArrayOf(1, 2, 3)), "classes.dex", 3, cap,
        )
        assertEquals(listOf<Byte>(1, 2, 3), exact.toList())
        val short = ApkArchiveTool.readEntryCapped(
            ByteArrayInputStream(byteArrayOf(1, 2)), "classes.dex", 8, cap,
        )
        assertEquals(listOf<Byte>(1, 2), short.toList())
    }

    private fun writeApkWithOversizedEntry(dir: File, entryName: String): File {
        val apk = File(dir, "oversized.apk")
        ZipOutputStream(apk.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry(entryName))
            // 65 MiB of zeros: tiny on disk after deflate, declared
            // entry size above the 64 MiB cap ceiling on any heap.
            val chunk = ByteArray(1024 * 1024)
            repeat(65) { zip.write(chunk) }
            zip.closeEntry()
            zip.putNextEntry(ZipEntry("assets/small.txt"))
            zip.write("small".toByteArray())
            zip.closeEntry()
        }
        return apk
    }

    // M-14: all three whole-entry paths refuse cleanly with
    // INPUT_TOO_LARGE instead of loading the entry into the heap,
    // while plain list (no whole-entry read) still works.
    @Test
    fun oversizedEntriesRefusedOnAllWholeEntryPaths() {
        val dir = kotlin.io.path.createTempDirectory("apk-archive-oversized").toFile()
        try {
            val dexApk = writeApkWithOversizedEntry(dir, "classes.dex")
            val strings = ApkArchiveTool.handle(
                JSONObject().put("path", dexApk.absolutePath)
                    .put("action", "strings").put("entry", "classes.dex"),
            )
            assertFalse(strings.toString(), strings.getBoolean("ok"))
            assertEquals(
                "INPUT_TOO_LARGE",
                strings.getJSONObject("error").getString("code"),
            )
            val withRefs = ApkArchiveTool.handle(
                JSONObject().put("path", dexApk.absolutePath)
                    .put("action", "list").put("withReferences", true),
            )
            assertFalse(withRefs.toString(), withRefs.getBoolean("ok"))
            assertEquals(
                "INPUT_TOO_LARGE",
                withRefs.getJSONObject("error").getString("code"),
            )
            val plainList = ApkArchiveTool.handle(
                JSONObject().put("path", dexApk.absolutePath).put("action", "list"),
            )
            assertTrue(plainList.toString(), plainList.getBoolean("ok"))
            assertEquals(2, plainList.getInt("total"))
        } finally {
            dir.deleteRecursively()
        }
        val dir2 = kotlin.io.path.createTempDirectory("apk-archive-oversized-arsc").toFile()
        try {
            val arscApk = writeApkWithOversizedEntry(dir2, "resources.arsc")
            val resources = ApkArchiveTool.handle(
                JSONObject().put("path", arscApk.absolutePath).put("action", "resources"),
            )
            assertFalse(resources.toString(), resources.getBoolean("ok"))
            assertEquals(
                "INPUT_TOO_LARGE",
                resources.getJSONObject("error").getString("code"),
            )
        } finally {
            dir2.deleteRecursively()
        }
    }

    // M-14: the dex string cache is registered with MemPressure, so
    // trim/OOM-recovery cleanup actually reclaims it.
    @Test
    fun dexStringCacheClearedByMemPressureCleanup() {
        val dir = kotlin.io.path.createTempDirectory("apk-archive-cache").toFile()
        try {
            val apk = File(dir, "sample.apk")
            ZipOutputStream(apk.outputStream()).use { zip ->
                zip.putNextEntry(ZipEntry("classes.dex"))
                zip.write(byteArrayOf(0x64, 0x65, 0x78, 0x0a, 0x30, 0x33, 0x35, 0x00))
                zip.closeEntry()
            }
            ApkArchiveTool.clearDexStringCacheForTest()
            val list = ApkArchiveTool.handle(
                JSONObject().put("path", apk.absolutePath)
                    .put("action", "list").put("withReferences", true),
            )
            assertTrue(list.toString(), list.getBoolean("ok"))
            assertEquals(1, ApkArchiveTool.dexStringCacheSizeForTest())
            MemPressure.cleanupAll("test")
            assertEquals(0, ApkArchiveTool.dexStringCacheSizeForTest())
        } finally {
            ApkArchiveTool.clearDexStringCacheForTest()
            dir.deleteRecursively()
        }
    }

    // Same-shape manifest scan: proxy class name split across chunk
    // boundaries (UTF-8 and UTF-16LE) is still found streaming.
    @Test
    fun streamContainsProxyFindsNameAcrossChunkBoundaries() {
        val name = "zhou.solab.signature.SignatureProxyApplication"
        val utf8 = ByteArray(100) { 0x41 } + name.toByteArray(Charsets.UTF_8) +
            ByteArray(100) { 0x42 }
        assertTrue(
            ApkArchiveTool.streamContainsProxy(ByteArrayInputStream(utf8), chunkSize = 16),
        )
        val utf16 = ByteArray(101) { 0x41 } + name.toByteArray(Charsets.UTF_16LE) +
            ByteArray(100) { 0x42 }
        assertTrue(
            ApkArchiveTool.streamContainsProxy(ByteArrayInputStream(utf16), chunkSize = 16),
        )
        assertFalse(
            ApkArchiveTool.streamContainsProxy(
                ByteArrayInputStream(ByteArray(4096) { 0x41 }),
                chunkSize = 16,
            ),
        )
    }
}
