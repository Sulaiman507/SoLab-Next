package zhou.solab.tools

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

 // M-05: measurement must distinguish a measured true zero from
 // "could not measure" (null). The old helpers returned 0 for both,
 // and zero always passed the budget gate.
class InputBasisMeasurerTest {

    @get:Rule
    val tmp = TemporaryFolder()

    @Test
    fun emptyReadableDirectoryIsMeasuredZero() {
        val dir = tmp.newFolder("empty")
        assertEquals(0L, InputBasisMeasurer.directoryContentBytes(dir))
    }

    @Test
    fun nestedDirectorySumsFileBytes() {
        val dir = tmp.newFolder("decode")
        File(dir, "a.bin").writeBytes(ByteArray(100))
        val sub = File(dir, "sub").apply { mkdirs() }
        File(sub, "b.bin").writeBytes(ByteArray(250))
        assertEquals(350L, InputBasisMeasurer.directoryContentBytes(dir))
    }

    @Test
    fun missingOrNonDirectoryIsUnmeasurableNotZero() {
        assertNull(InputBasisMeasurer.directoryContentBytes(File(tmp.root, "nope")))
        val file = tmp.newFile("plain.bin")
        assertNull(InputBasisMeasurer.directoryContentBytes(file))
    }

    @Test
    fun unreadableSubdirectoryIsUnmeasurableNotPartialSum() {
        val dir = tmp.newFolder("decode2")
        File(dir, "a.bin").writeBytes(ByteArray(10))
        val sub = File(dir, "locked").apply { mkdirs() }
        File(sub, "big.bin").writeBytes(ByteArray(1000))
        sub.setReadable(false, false)
        sub.setExecutable(false, false)
        try {
            // Running as root ignores permission bits; only assert where
            // the directory really is unreadable.
            assumeTrue(sub.listFiles() == null)
            assertNull(InputBasisMeasurer.directoryContentBytes(dir))
        } finally {
            sub.setReadable(true, false)
            sub.setExecutable(true, false)
        }
    }

    @Test
    fun corruptZipIsUnmeasurableNotEmpty() {
        val bad = tmp.newFile("bad.apk")
        bad.writeBytes(ByteArray(4096) { 0x41 })
        assertNull(InputBasisMeasurer.dexEntrySizes(bad))
        assertNull(InputBasisMeasurer.apkUncompressedBytes(bad))
    }

    @Test
    fun validZipWithoutDexIsMeasuredEmpty() {
        val apk = tmp.newFile("nodex.apk")
        ZipOutputStream(apk.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("AndroidManifest.xml"))
            zip.write(ByteArray(64))
            zip.closeEntry()
        }
        assertEquals(emptyMap<String, Long>(), InputBasisMeasurer.dexEntrySizes(apk))
        assertEquals(64L, InputBasisMeasurer.apkUncompressedBytes(apk))
    }

    @Test
    fun dexEntrySizesReadCentralDirectory() {
        val apk = tmp.newFile("withdex.apk")
        ZipOutputStream(apk.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("classes.dex"))
            zip.write(ByteArray(500))
            zip.closeEntry()
            zip.putNextEntry(ZipEntry("classes2.dex"))
            zip.write(ByteArray(900))
            zip.closeEntry()
            zip.putNextEntry(ZipEntry("res/raw.bin"))
            zip.write(ByteArray(7))
            zip.closeEntry()
        }
        val sizes = InputBasisMeasurer.dexEntrySizes(apk)
        assertEquals(mapOf("classes.dex" to 500L, "classes2.dex" to 900L), sizes)
        assertEquals(1407L, InputBasisMeasurer.apkUncompressedBytes(apk))
    }

    @Test
    fun wholeFileBytesDistinguishesMissingFromEmpty() {
        val empty = tmp.newFile("empty.apk")
        assertEquals(0L, InputBasisMeasurer.wholeFileBytes(listOf(empty.absolutePath)))
        assertNull(
            InputBasisMeasurer.wholeFileBytes(
                listOf(File(tmp.root, "missing.apk").absolutePath, "", null),
            ),
        )
        val real = tmp.newFile("real.apk")
        real.writeBytes(ByteArray(123))
        assertEquals(
            123L,
            InputBasisMeasurer.wholeFileBytes(
                listOf(File(tmp.root, "missing.apk").absolutePath, real.absolutePath),
            ),
        )
    }
}
