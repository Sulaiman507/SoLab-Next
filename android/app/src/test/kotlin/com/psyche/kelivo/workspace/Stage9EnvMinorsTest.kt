package com.psyche.kelivo.workspace

import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class Stage9EnvMinorsTest {
    @get:Rule val tmp = TemporaryFolder()

    // E-m38: hardlink listed before its target still extracts.
    @Test fun hardlinkBeforeTargetExtracts() {
        val archive = tmp.newFile("hl.tar").apply {
            writeBytes(
                ustar("link.txt", "", '1', "real.txt") +
                    ustar("real.txt", "hello") + ByteArray(1024),
            )
        }
        val dest = tmp.newFolder("dest")
        val result = RootfsExtractor.extract(archive, dest, "tar")
        assertEquals("hello", File(dest, "link.txt").readText())
        assertEquals(0, result.skippedHardlinks)
    }

    // E-m39/E-m32: special entries counted; dir-over-file conflicts fail.
    @Test fun specialEntriesCountedAndTypeConflictFails() {
        val archive = tmp.newFile("fifo.tar").apply {
            writeBytes(ustar("pipe", "", '6') + ustar("a.txt", "x") + ByteArray(1024))
        }
        val dest = tmp.newFolder("dest2")
        val result = RootfsExtractor.extract(archive, dest, "tar")
        assertEquals(1, result.skippedSpecialEntries)
        assertEquals("x", File(dest, "a.txt").readText())

        val conflict = tmp.newFile("conflict.tar").apply {
            writeBytes(ustar("thing", "data") + ustar("thing", "", '5') + ByteArray(1024))
        }
        assertThrows(IllegalArgumentException::class.java) {
            RootfsExtractor.extract(conflict, tmp.newFolder("dest3"), "tar")
        }
    }

    // E-m31: leaf symlink not followed; newline values rejected.
    @Test fun patcherLeafSymlinkAndNewlineValidation() {
        val rootfs = tmp.newFolder("rootfs")
        val outside = tmp.newFile("outside.txt").apply { writeText("keep") }
        val sourcesDir = File(rootfs, "etc/apt/sources.list.d").apply { mkdirs() }
        Files.createSymbolicLink(
            File(sourcesDir, "ubuntu.sources").toPath(),
            outside.toPath(),
        )
        RootfsPatcher.patch(
            rootfsDir = rootfs,
            dnsServers = listOf("1.1.1.1"),
            hostname = "localhost",
            aptMirrorBaseUrl = "https://mirror.example",
            ubuntuCodename = "noble",
            arch = "arm64",
            groupIds = emptyList(),
        )
        assertEquals("keep", outside.readText())
        assertFalse(
            Files.isSymbolicLink(File(sourcesDir, "ubuntu.sources").toPath()),
        )
        assertThrows(IllegalArgumentException::class.java) {
            RootfsPatcher.patch(
                rootfsDir = rootfs,
                dnsServers = listOf("1.1.1.1\nnameserver 6.6.6.6"),
                hostname = "localhost",
                aptMirrorBaseUrl = null,
                ubuntuCodename = "noble",
                arch = "arm64",
                groupIds = emptyList(),
            )
        }
    }

    // E-m29: same-length different staged copy is replaced.
    @Test fun stageTallocReplacesStaleSameLengthCopy() {
        val nativeDir = tmp.newFolder("native")
        val tmpDir = tmp.newFolder("stage")
        File(nativeDir, ProotCommand.TALLOC_LIB).writeBytes(ByteArray(16) { 1 })
        File(tmpDir, ProotCommand.TALLOC_SONAME).apply {
            writeBytes(ByteArray(16) { 2 })
            setLastModified(System.currentTimeMillis() + 60_000)
        }
        ProotCommand.stageTalloc(nativeDir, tmpDir)
        assertTrue(
            File(tmpDir, ProotCommand.TALLOC_SONAME).readBytes()
                .all { it == 1.toByte() },
        )
    }

    // E-m23/E-m24 helpers.
    @Test fun processAliveAndStartTime() {
        val self = ProcessHandle.current().pid()
        assertTrue(isProcessAlive(self))
        assertFalse(isProcessAlive(-1))
        assertTrue(processStartTime(self) != null)
        // Mismatched start time: kill is a no-op (we are still alive).
        killProcessTreeByPid(self, 0, expectedStartTime = -999L)
        assertTrue(isProcessAlive(self))
    }

    private fun ustar(
        name: String,
        content: String,
        kind: Char = '0',
        link: String = "",
    ): ByteArray {
        val header = ByteArray(512)
        val nameBytes = name.toByteArray(Charsets.UTF_8)
        System.arraycopy(nameBytes, 0, header, 0, nameBytes.size)
        writeOctal(header, 100, 8, (if (kind == '5') "755" else "644").toLong(8))
        writeOctal(header, 104, 8, 0)
        writeOctal(header, 112, 8, 0)
        val payload = content.toByteArray(Charsets.UTF_8)
        writeOctal(header, 124, 12, payload.size.toLong())
        writeOctal(header, 136, 12, 0)
        header[156] = kind.code.toByte()
        val linkBytes = link.toByteArray(Charsets.UTF_8)
        System.arraycopy(linkBytes, 0, header, 157, linkBytes.size)
        val magic = "ustar".toByteArray(Charsets.US_ASCII)
        System.arraycopy(magic, 0, header, 257, magic.size)
        header[262] = '0'.code.toByte()
        header[263] = '0'.code.toByte()
        for (i in 148 until 156) header[i] = ' '.code.toByte()
        var sum = 0
        for (b in header) sum += b.toInt() and 0xFF
        writeOctal(header, 148, 8, sum.toLong())
        val padded = ByteArray(((payload.size + 511) / 512) * 512)
        System.arraycopy(payload, 0, padded, 0, payload.size)
        return header + padded
    }

    private fun writeOctal(header: ByteArray, offset: Int, width: Int, value: Long) {
        val text = value.toString(8).padStart(width - 1, '0')
        val bytes = text.toByteArray(Charsets.US_ASCII)
        System.arraycopy(bytes, 0, header, offset, bytes.size)
        header[offset + width - 1] = 0
    }
}
