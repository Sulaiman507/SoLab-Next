package zhou.solab.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files

// M-22: blutter asm layout is signature line first, then the addr
// header inside the braces. BlutterDiff used to clear the pending
// signature in commit() and write each signature onto the previous
// builder, so every function carried its successor's name and the
// last one was empty. These fixtures pin name/class to the VA that
// follows the signature, not the one before it.
class BlutterDiffTest {

    private fun resultDirWith(content: String): File {
        val dir = Files.createTempDirectory("blutter-diff-test").toFile()
        val file = File(dir, "asm/com/app/Vip.dart")
        file.parentFile.mkdirs()
        file.writeText(content)
        return dir
    }

    @Test
    fun namesAttachToFollowingHeaderNotPreviousFunction() {
        val dir = resultDirWith(
            """
            // lib: url 'package:vip_app/vip.dart'
            class VipManager {
              bool isVip() {
              // ** addr: 0x1000, size: 0x40
                // 0x1000: ldr x0, [x27, #0x10] // [pp+0x10] String: "vip"
              }
              bool isPro() {
              // ** addr: 0x2000, size: 0x40
                // 0x2000: ldr x0, [x27, #0x20] // [pp+0x20] String: "pro"
              }
            }
            """.trimIndent() + "\n",
        )
        try {
            val index = BlutterDiff.buildIndex(dir).sortedBy { it.va }
            assertEquals(2, index.size)
            assertEquals(0x1000L, index[0].va)
            assertTrue(index[0].name, index[0].name.contains("isVip"))
            assertEquals(setOf(0x10L), index[0].anchors)
            assertEquals(0x2000L, index[1].va)
            assertTrue(index[1].name, index[1].name.contains("isPro"))
            assertEquals(setOf(0x20L), index[1].anchors)
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun classNameDoesNotBleedIntoPreviousFunction() {
        val dir = resultDirWith(
            """
            class First {
              void alpha() {
              // ** addr: 0x1000, size: 0x20
                // 0x1000: ldr x0, [x27, #0x10] // [pp+0x10]
              }
            }
            class Second {
              void beta() {
              // ** addr: 0x2000, size: 0x20
                // 0x2000: ldr x0, [x27, #0x20] // [pp+0x20]
              }
            }
            """.trimIndent() + "\n",
        )
        try {
            val index = BlutterDiff.buildIndex(dir).sortedBy { it.va }
            assertEquals(2, index.size)
            assertEquals("First", index[0].className)
            assertTrue(index[0].name, index[0].name.contains("alpha"))
            assertEquals("Second", index[1].className)
            assertTrue(index[1].name, index[1].name.contains("beta"))
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun matchReportsCorrectOldAndNewNames() {
        val oldDir = resultDirWith(
            """
            class VipManager {
              bool isVip() {
              // ** addr: 0x1000, size: 0x40
                // 0x1000: ldr x0, [x27, #0x10] // [pp+0x10]
                // 0x1004: ldr x1, [x27, #0x18] // [pp+0x18]
              }
              bool isPro() {
              // ** addr: 0x2000, size: 0x40
                // 0x2000: ldr x0, [x27, #0x20] // [pp+0x20]
              }
            }
            """.trimIndent() + "\n",
        )
        val newDir = resultDirWith(
            """
            class VipManager {
              bool isVip() {
              // ** addr: 0x3000, size: 0x40
                // 0x3000: ldr x0, [x27, #0x10] // [pp+0x10]
                // 0x3004: ldr x1, [x27, #0x18] // [pp+0x18]
              }
              bool isPro() {
              // ** addr: 0x4000, size: 0x40
                // 0x4000: ldr x0, [x27, #0x20] // [pp+0x20]
              }
            }
            """.trimIndent() + "\n",
        )
        try {
            val rows = BlutterDiff.match(
                BlutterDiff.buildIndex(oldDir),
                BlutterDiff.buildIndex(newDir),
                oldPrefix = "",
                minSimilarity = 0.5,
                limit = 10,
            )
            assertEquals(2, rows.length())
            val vip = (0 until rows.length())
                .map { rows.getJSONObject(it) }
                .first { it.getString("oldVa") == "0x1000" }
            assertTrue(vip.toString(), vip.getString("oldName").contains("isVip"))
            assertEquals("0x3000", vip.getString("newVa"))
            assertTrue(vip.toString(), vip.getString("newName").contains("isVip"))
        } finally {
            oldDir.deleteRecursively()
            newDir.deleteRecursively()
        }
    }
}
