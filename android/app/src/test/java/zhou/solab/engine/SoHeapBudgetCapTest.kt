package zhou.solab.engine

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.ByteArrayInputStream
import java.io.File
import java.io.RandomAccessFile

// C-9: opening a .so loads the whole file into memory, so every branch
// (direct file, SAF, APK entry) shares one heap budget cap. These tests
// pin the budget clamping and the capped readers: at-cap passes, one
// byte over is refused with the stable INPUT_TOO_LARGE code, and a
// stream that lies about its size is stopped while streaming.
class SoHeapBudgetCapTest {

    @Test
    fun budgetIsMaxMemoryEighthClampedToEightToSixtyFourMiB() {
        assertEquals(SO_HEAP_BUDGET_MIN_BYTES, soHeapBudgetBytes(0L))
        assertEquals(SO_HEAP_BUDGET_MIN_BYTES, soHeapBudgetBytes(64L * 1024 * 1024))
        assertEquals(32L * 1024 * 1024, soHeapBudgetBytes(256L * 1024 * 1024))
        assertEquals(SO_HEAP_BUDGET_MAX_BYTES, soHeapBudgetBytes(512L * 1024 * 1024))
        assertEquals(SO_HEAP_BUDGET_MAX_BYTES, soHeapBudgetBytes(Long.MAX_VALUE / 2))
    }

    @Test
    fun fileExactlyAtCapPasses() {
        val file = File.createTempFile("so-cap", ".so")
        try {
            val bytes = ByteArray(4096) { (it % 251).toByte() }
            file.writeBytes(bytes)
            assertArrayEquals(bytes, readFileCapped(file, 4096L))
        } finally {
            file.delete()
        }
    }

    @Test
    fun sparseFileOverCapIsRefusedBeforeAllocation() {
        val file = File.createTempFile("so-oversized", ".so")
        try {
            // Sparse: length over the cap without writing real megabytes.
            RandomAccessFile(file, "rw").use { it.setLength(SO_HEAP_BUDGET_MAX_BYTES + 1) }
            val error = assertThrows(ApkAnalysisLimitException::class.java) {
                readFileCapped(file, SO_HEAP_BUDGET_MAX_BYTES)
            }
            assertTrue(error.message.orEmpty().startsWith("INPUT_TOO_LARGE"))
        } finally {
            file.delete()
        }
    }

    @Test
    fun streamExactlyAtCapPassesAndOneByteOverIsRefused() {
        val bytes = ByteArray(8192) { 7 }
        assertArrayEquals(bytes, readStreamCapped(ByteArrayInputStream(bytes), 8192L))
        val error = assertThrows(ApkAnalysisLimitException::class.java) {
            readStreamCapped(ByteArrayInputStream(bytes), 8191L)
        }
        assertTrue(error.message.orEmpty().startsWith("INPUT_TOO_LARGE"))
    }

    @Test
    fun lyingStreamIsStoppedWhileStreaming() {
        // Declared size is not an input to the reader at all: a source
        // whose metadata claims a small size but delivers more (the APK
        // entry and SAF cases) is cut off at the cap, not after loading.
        val endless = object : java.io.InputStream() {
            override fun read(): Int = 0x41
            override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
                buffer.fill(0x41, offset, offset + length)
                return length
            }
        }
        val error = assertThrows(ApkAnalysisLimitException::class.java) {
            readStreamCapped(endless, 1024L * 1024)
        }
        assertTrue(error.message.orEmpty().startsWith("INPUT_TOO_LARGE"))
    }
}
