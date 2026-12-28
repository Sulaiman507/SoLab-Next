package com.psyche.kelivo.workspace

import java.io.File
import java.util.concurrent.TimeUnit
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class MountWriteGuardsTest {
    @get:Rule val temporary = TemporaryFolder()

    private fun run(script: File, vararg args: String): Pair<Int, String> {
        val process = ProcessBuilder(listOf("/bin/sh", script.path) + args)
            .redirectErrorStream(true).start()
        process.outputStream.close()
        assertTrue(process.waitFor(10, TimeUnit.SECONDS))
        return process.exitValue() to process.inputStream.bufferedReader().readText()
    }

    @Test fun commonCommandsRejectReadonlyPathsAndWritableCommandsStillRun() {
        val locked = temporary.newFolder("My Notes").canonicalFile
        val writable = temporary.newFolder("writable").canonicalFile
        val original = File(locked, "original").apply { writeText("hello") }
        val config = temporary.newFile("prefixes").apply { writeText(locked.path + "\n") }
        val cases = mapOf(
            "touch" to listOf(original.path),
            "tee" to listOf(original.path),
            // B15: cp is guarded by its destination only (see the copy-out check below).
            "cp" to listOf(File(writable, "seed").path, File(locked, "copy").path),
            // E-m14: mv/ln guarded by destination only.
            "mv" to listOf(File(writable, "seed2").path, File(locked, "moved").path),
            "mkdir" to listOf(File(locked, "new").path),
            "rm" to listOf(original.path),
            "rmdir" to listOf(locked.path),
            "ln" to listOf(original.path, File(locked, "link").path),
            "dd" to listOf("if=/dev/null", "of=${original.path}"),
        )
        for ((name, args) in cases) {
            val script = temporary.newFile(name).apply {
                writeText(MountWriteGuards.commandScript(name, config.path))
            }
            val (code, output) = run(script, *args.toTypedArray())
            assertEquals("$name: $output", 1, code)
            assertTrue(output, output.contains("read-only mounted folder"))
        }
        assertEquals("hello", original.readText())
        val outputFile = File(writable, "new")
        assertEquals(0, run(File(temporary.root, "touch"), outputFile.path).first)
        assertTrue(outputFile.exists())
        // B15: cp's source may be readonly; only the destination is a write target.
        val copied = File(writable, "cp-copy")
        assertEquals(0, run(File(temporary.root, "cp"), original.path, copied.path).first)
        assertEquals("hello", copied.readText())
        // E-m14: ln source on readonly mount is fine; abbreviated and
        // attached -t forms are still caught.
        assertEquals(0, run(File(temporary.root, "ln"), "-s", original.path, File(writable, "link2").path).first)
        assertEquals(1, run(File(temporary.root, "cp"), original.path, "--target-dir=" + locked.path).first)
        assertEquals(1, run(File(temporary.root, "cp"), original.path, "-t" + locked.path).first)
        assertEquals(1, run(File(temporary.root, "cp"), original.path, "-rt" + locked.path).first)
        assertEquals(0, run(File(temporary.root, "mv"), original.path, File(writable, "moved-out").path).first)
        // dd's input may be readonly; only of= is a write target.
        val copy = File(writable, "dd-copy")
        assertEquals(0, run(File(temporary.root, "dd"), "if=${original.path}", "of=${copy.path}").first)
        assertEquals("hello", copy.readText())
    }

    // F-01: install never deletes guards and the config is a union of every
    // prefix ever declared (fail-closed). /skills is always readonly, so it
    // is always added to the config. An empty install keeps the wrappers
    // and the merged config instead of removing them.
    @Test fun emptyInstallKeepsUserCommandsAndGuards() {
        val rootfs = temporary.newFolder("rootfs")
        val bin = File(rootfs, "usr/local/bin").apply { mkdirs() }
        val userCommand = File(bin, "cp").apply { writeText("user command") }
        MountWriteGuards.install(rootfs, listOf(BindMount("/host/notes", "/mounts/Notes", true)))
        assertEquals("user command", userCommand.readText())
        assertTrue(File(bin, "touch").canExecute())
        assertEquals("/mounts/Notes\n/skills\n", File(rootfs, "run/kelivo/mount-readonly-prefixes").readText())
        MountWriteGuards.install(rootfs, emptyList())
        assertEquals("user command", userCommand.readText())
        assertTrue(File(bin, "touch").exists())
        assertEquals("/mounts/Notes\n/skills\n", File(rootfs, "run/kelivo/mount-readonly-prefixes").readText())
    }
}
