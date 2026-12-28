package com.psyche.kelivo.workspace

import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class RootfsPatcherPacmanTest {
    @get:Rule
    val tmp = TemporaryFolder()

    private fun etcWithPacmanConf(content: String): Pair<File, File> {
        val etc = tmp.newFolder("etc")
        val conf = File(etc, "pacman.conf")
        conf.writeText(content)
        return etc to conf
    }

    @Test
    fun seedsDisableSandboxUnderOptionsAndIsIdempotent() {
        val (etc, conf) = etcWithPacmanConf(
            "[options]\nHoldPkg = pacman glibc\nArchitecture = auto\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n",
        )
        RootfsPatcher.seedPacmanDisableSandbox(etc)
        val once = conf.readText()
        assertEquals(
            "[options]\nDisableSandbox\nHoldPkg = pacman glibc\nArchitecture = auto\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n",
            once,
        )

        RootfsPatcher.seedPacmanDisableSandbox(etc)
        assertEquals(once, conf.readText())
        assertEquals(1, Regex("(?m)^DisableSandbox$").findAll(conf.readText()).count())
    }

    @Test
    fun commentedDisableSandboxDoesNotCountAsSeeded() {
        val (etc, conf) = etcWithPacmanConf("[options]\n#DisableSandbox\n")
        RootfsPatcher.seedPacmanDisableSandbox(etc)
        assertTrue(conf.readText().contains("[options]\nDisableSandbox\n#DisableSandbox\n"))
    }

    @Test
    fun appendsOptionsSectionWhenMissing() {
        val (etc, conf) = etcWithPacmanConf("[core]\nInclude = /etc/pacman.d/mirrorlist\n")
        RootfsPatcher.seedPacmanDisableSandbox(etc)
        assertTrue(conf.readText().endsWith("\n[options]\nDisableSandbox\n"))
    }

    @Test
    fun noPacmanConfIsANoOp() {
        val etc = tmp.newFolder("etc")
        RootfsPatcher.seedPacmanDisableSandbox(etc)
        assertFalse(File(etc, "pacman.conf").exists())
    }

    @Test
    fun symlinkedPacmanConfIsLeftAlone() {
        val etc = tmp.newFolder("etc")
        val outside = tmp.newFile("outside.conf")
        outside.writeText("[options]\n")
        Files.createSymbolicLink(File(etc, "pacman.conf").toPath(), outside.toPath())
        RootfsPatcher.seedPacmanDisableSandbox(etc)
        assertEquals("[options]\n", outside.readText())
    }

    @Test
    fun patchSeedsPacmanConfForArchRootfs() {
        val rootfs = tmp.newFolder("rootfs")
        val etc = File(rootfs, "etc").apply { mkdirs() }
        File(etc, "pacman.conf").writeText("[options]\nArchitecture = auto\n")
        RootfsPatcher.patch(
            rootfsDir = rootfs,
            dnsServers = listOf("1.1.1.1"),
            hostname = "localhost",
            aptMirrorBaseUrl = null,
            ubuntuCodename = "",
            arch = "arm64",
            groupIds = emptyList(),
        )
        assertTrue(File(etc, "pacman.conf").readText().contains("[options]\nDisableSandbox\n"))
    }
}
