package zhou.solab.tools

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files
import java.nio.file.LinkOption
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream

class FileOpsToolTest {

    // M-11: every call carries allowedRoots; helper builds the envelope.
    private fun args(action: String, root: File, vararg pairs: Pair<String, Any>): JSONObject {
        val json = JSONObject()
            .put("action", action)
            .put("allowedRoots", JSONArray().put(root.absolutePath))
        for ((key, value) in pairs) json.put(key, value)
        return json
    }

    private fun errorCode(result: JSONObject): String =
        result.getJSONObject("error").getString("code")

    private fun link(link: File, target: File) {
        Files.createSymbolicLink(link.toPath(), target.toPath())
    }

    @Test
    fun extractsUtf16StringsFromBinaryResource() {
        val file = File.createTempFile("solab_strings_", ".arsc")
        try {
            file.writeBytes(byteArrayOf(1, 2, 3, 4) + "Via\u0000google_app_id\u0000".toByteArray(Charsets.UTF_16LE))

            val result = FileOpsTool.handle(
                args("strings", file.parentFile!!, "path" to file.absolutePath, "encoding" to "utf16le"),
            )

            val text = result.toString()
            assertTrue(text.contains("Via"))
            assertTrue(text.contains("google_app_id"))
        } finally {
            file.delete()
        }
    }

    private fun writeSampleApk(root: File): File {
        val zip = File(root, "sample.apk")
        ZipOutputStream(zip.outputStream().buffered()).use { out ->
            for (name in listOf(
                "classes.dex",
                "classes2.dex",
                "res/a.xml",
                "res/b.xml",
                "lib/arm64-v8a/libapp.so",
                "META-INF/MANIFEST.MF",
            )) {
                out.putNextEntry(ZipEntry(name))
                out.write(name.toByteArray())
                out.closeEntry()
            }
        }
        return zip
    }

    @Test
    fun listsZipEntriesWithPaginationAndPrefix() {
        val root = Files.createTempDirectory("fileops_zip").toFile()
        try {
            val zip = writeSampleApk(root)

            val all = FileOpsTool.handle(args("list", root, "path" to zip.absolutePath))
            assertTrue(all.getBoolean("ok"))
            assertEquals("zip_entries", all.getString("kind"))
            assertEquals(6, all.getInt("total"))
            assertEquals(6, all.getInt("returned"))
            assertFalse(all.getBoolean("hasMore"))
            assertTrue(all.getJSONArray("items").getJSONObject(0).getString("name") == "META-INF/MANIFEST.MF")

            val page1 = FileOpsTool.handle(
                args("list", root, "path" to zip.absolutePath, "limit" to 2),
            )
            assertEquals(2, page1.getInt("returned"))
            assertTrue(page1.getBoolean("hasMore"))
            assertEquals(2, page1.getInt("nextOffset"))
            assertEquals("META-INF/MANIFEST.MF", page1.getJSONArray("items").getJSONObject(0).getString("name"))

            val page2 = FileOpsTool.handle(
                args("list", root, "path" to zip.absolutePath, "limit" to 2, "offset" to 2),
            )
            assertEquals("classes2.dex", page2.getJSONArray("items").getJSONObject(0).getString("name"))

            val filtered = FileOpsTool.handle(
                args("list", root, "path" to zip.absolutePath, "entryPrefix" to "res/"),
            )
            assertEquals(2, filtered.getInt("total"))
            assertEquals("res/a.xml", filtered.getJSONArray("items").getJSONObject(0).getString("name"))
        } finally {
            root.deleteRecursively()
        }
    }

    @Test
    fun listStillRejectsNonArchiveFile() {
        val file = File.createTempFile("plain_", ".txt")
        try {
            file.writeText("hello")
            val result = FileOpsTool.handle(args("list", file.parentFile!!, "path" to file.absolutePath))
            assertFalse(result.getBoolean("ok"))
            assertEquals("PATH_IS_FILE", errorCode(result))
        } finally {
            file.delete()
        }
    }

    // ---------------- M-11 containment (adversarial) ----------------

    @Test
    fun missingOrInvalidRootsFailClosed() {
        val root = Files.createTempDirectory("fileops_root").toFile()
        try {
            val file = File(root, "a.txt").apply { writeText("hello") }
            val noRoots = FileOpsTool.handle(
                JSONObject().put("action", "read").put("path", file.absolutePath),
            )
            assertFalse(noRoots.getBoolean("ok"))
            assertEquals("PATH_OUTSIDE_WORKSPACE", errorCode(noRoots))

            val emptyRoots = FileOpsTool.handle(
                JSONObject().put("action", "read").put("path", file.absolutePath)
                    .put("allowedRoots", JSONArray()),
            )
            assertFalse(emptyRoots.getBoolean("ok"))

            val filesystemRoot = FileOpsTool.handle(
                JSONObject().put("action", "read").put("path", file.absolutePath)
                    .put("allowedRoots", JSONArray().put("/")),
            )
            assertFalse(filesystemRoot.getBoolean("ok"))

            val relativeRoot = FileOpsTool.handle(
                JSONObject().put("action", "read").put("path", file.absolutePath)
                    .put("allowedRoots", JSONArray().put("relative/root")),
            )
            assertFalse(relativeRoot.getBoolean("ok"))
        } finally {
            root.deleteRecursively()
        }
    }

    @Test
    fun absoluteOutsideAndDotDotRejected() {
        val base = Files.createTempDirectory("fileops_base").toFile()
        try {
            val root = File(base, "root").apply { mkdirs() }
            val outside = File(base, "outside.txt").apply { writeText("secret") }

            val read = FileOpsTool.handle(args("read", root, "path" to outside.absolutePath))
            assertFalse(read.getBoolean("ok"))
            assertEquals("PATH_OUTSIDE_WORKSPACE", errorCode(read))

            val write = FileOpsTool.handle(
                args(
                    "write", root,
                    "path" to outside.absolutePath, "content" to "pwned", "dryRun" to false,
                ),
            )
            assertFalse(write.getBoolean("ok"))
            assertEquals("secret", outside.readText())

            val delete = FileOpsTool.handle(
                args("delete", root, "path" to outside.absolutePath, "dryRun" to false),
            )
            assertFalse(delete.getBoolean("ok"))
            assertTrue(outside.exists())

            val dotDot = FileOpsTool.handle(
                args("read", root, "path" to File(root, "../outside.txt").path),
            )
            assertFalse(dotDot.getBoolean("ok"))
            assertEquals("INVALID_PATH", errorCode(dotDot))

            // Sibling with a root-prefix name must not pass a string-prefix check.
            val sibling = File(base, "root_evil").apply { mkdirs() }
            val siblingFile = File(sibling, "x.txt").apply { writeText("evil") }
            val siblingRead = FileOpsTool.handle(args("read", root, "path" to siblingFile.absolutePath))
            assertFalse(siblingRead.getBoolean("ok"))
            assertEquals("PATH_OUTSIDE_WORKSPACE", errorCode(siblingRead))
        } finally {
            base.deleteRecursively()
        }
    }

    @Test
    fun symlinkEscapeRejectedButLinkItselfDeletable() {
        val base = Files.createTempDirectory("fileops_link").toFile()
        try {
            val root = File(base, "root").apply { mkdirs() }
            val outside = File(base, "outside.txt").apply { writeText("secret needle") }
            val fileLink = File(root, "link.txt")
            link(fileLink, outside)

            val read = FileOpsTool.handle(args("read", root, "path" to fileLink.absolutePath))
            assertFalse(read.getBoolean("ok"))
            assertEquals("PATH_OUTSIDE_WORKSPACE", errorCode(read))

            val write = FileOpsTool.handle(
                args(
                    "write", root,
                    "path" to fileLink.absolutePath, "content" to "pwned", "dryRun" to false,
                ),
            )
            assertFalse(write.getBoolean("ok"))
            assertEquals("secret needle", outside.readText())

            val strings = FileOpsTool.handle(args("strings", root, "path" to fileLink.absolutePath))
            assertFalse(strings.getBoolean("ok"))

            // info on the link itself is allowed and honest about the target.
            val info = FileOpsTool.handle(args("info", root, "path" to fileLink.absolutePath))
            assertTrue(info.getBoolean("ok"))
            assertTrue(info.getBoolean("isSymlink"))
            assertFalse(info.getBoolean("linkTargetInsideRoots"))
            assertFalse(info.getBoolean("isFile"))

            // Deleting the link itself must not touch the target.
            val delete = FileOpsTool.handle(
                args("delete", root, "path" to fileLink.absolutePath, "dryRun" to false),
            )
            assertTrue(delete.getBoolean("ok"))
            assertFalse(Files.exists(fileLink.toPath(), LinkOption.NOFOLLOW_LINKS))
            assertEquals("secret needle", outside.readText())

            // Broken link inside the root is deletable too.
            val broken = File(root, "broken.txt")
            link(broken, File(base, "gone.txt"))
            val deleteBroken = FileOpsTool.handle(
                args("delete", root, "path" to broken.absolutePath, "dryRun" to false),
            )
            assertTrue(deleteBroken.getBoolean("ok"))
            assertFalse(Files.exists(broken.toPath(), LinkOption.NOFOLLOW_LINKS))
        } finally {
            base.deleteRecursively()
        }
    }

    @Test
    fun symlinkDirEscapeRejectedAndRenameMovesLinkOnly() {
        val base = Files.createTempDirectory("fileops_linkdir").toFile()
        try {
            val root = File(base, "root").apply { mkdirs() }
            val outsideDir = File(base, "outside").apply { mkdirs() }
            File(outsideDir, "secret.txt").writeText("needle secret")
            val dirLink = File(root, "linkdir")
            link(dirLink, outsideDir)

            val list = FileOpsTool.handle(args("list", root, "path" to dirLink.absolutePath))
            assertFalse(list.getBoolean("ok"))
            assertEquals("PATH_OUTSIDE_WORKSPACE", errorCode(list))

            val throughLink = FileOpsTool.handle(
                args("read", root, "path" to File(dirLink, "secret.txt").absolutePath),
            )
            assertFalse(throughLink.getBoolean("ok"))

            val grep = FileOpsTool.handle(
                args("grep", root, "path" to dirLink.absolutePath, "pattern" to "needle"),
            )
            assertFalse(grep.getBoolean("ok"))

            val replace = FileOpsTool.handle(
                args(
                    "replace", root,
                    "path" to dirLink.absolutePath, "find" to "secret",
                    "replacement" to "pwned", "dryRun" to false,
                ),
            )
            assertFalse(replace.getBoolean("ok"))
            assertEquals("needle secret", File(outsideDir, "secret.txt").readText())

            // Renaming the link itself moves the link, never the target tree.
            val moved = File(root, "moved_link")
            val rename = FileOpsTool.handle(
                args(
                    "rename", root,
                    "path" to dirLink.absolutePath, "target" to moved.absolutePath,
                    "dryRun" to false,
                ),
            )
            assertTrue(rename.getBoolean("ok"))
            assertTrue(Files.isSymbolicLink(moved.toPath()))
            assertEquals("needle secret", File(outsideDir, "secret.txt").readText())
        } finally {
            base.deleteRecursively()
        }
    }

    @Test
    fun recursiveDeleteCopyZipGrepReplaceDoNotFollowSymlinks() {
        val base = Files.createTempDirectory("fileops_walk").toFile()
        try {
            val root = File(base, "root").apply { mkdirs() }
            val outsideDir = File(base, "outside").apply { mkdirs() }
            val outsideFile = File(outsideDir, "secret.txt").apply { writeText("needle secret") }

            fun makeTree(name: String): File {
                val tree = File(root, name).apply { mkdirs() }
                File(tree, "real.txt").writeText("needle real")
                link(File(tree, "link_file.txt"), outsideFile)
                link(File(tree, "link_dir"), outsideDir)
                return tree
            }

            // grep sees only the real file; replace changes only the real file.
            val grepTree = makeTree("grep_tree")
            val grep = FileOpsTool.handle(
                args("grep", root, "path" to grepTree.absolutePath, "pattern" to "needle"),
            )
            assertTrue(grep.getBoolean("ok"))
            assertEquals(1, grep.getInt("count"))
            assertEquals(2, grep.getInt("skippedBySymlink"))

            val replace = FileOpsTool.handle(
                args(
                    "replace", root,
                    "path" to grepTree.absolutePath, "find" to "needle",
                    "replacement" to "done", "dryRun" to false,
                ),
            )
            assertTrue(replace.getBoolean("ok"))
            assertEquals(2, replace.getInt("skippedSymlinks"))
            assertEquals("done real", File(grepTree, "real.txt").readText())
            assertEquals("needle secret", outsideFile.readText())

            // copy skips links and reports them.
            val copyTree = makeTree("copy_tree")
            val copyTarget = File(root, "copy_target")
            val copy = FileOpsTool.handle(
                args(
                    "copy", root,
                    "path" to copyTree.absolutePath, "target" to copyTarget.absolutePath,
                    "dryRun" to false,
                ),
            )
            assertTrue(copy.getBoolean("ok"))
            assertEquals(2, copy.getInt("skippedSymlinks"))
            assertTrue(File(copyTarget, "real.txt").isFile)
            assertFalse(Files.exists(File(copyTarget, "link_file.txt").toPath(), LinkOption.NOFOLLOW_LINKS))
            assertFalse(Files.exists(File(copyTarget, "link_dir").toPath(), LinkOption.NOFOLLOW_LINKS))

            // zip packs only real files.
            val zipTree = makeTree("zip_tree")
            val zipOut = File(root, "out.zip")
            val zip = FileOpsTool.handle(
                args(
                    "zip", root,
                    "path" to zipTree.absolutePath, "output" to zipOut.absolutePath,
                    "dryRun" to false,
                ),
            )
            assertTrue(zip.getBoolean("ok"))
            assertEquals(2, zip.getInt("skippedSymlinks"))
            ZipFile(zipOut).use { zf ->
                val names = zf.entries().toList().map { it.name }
                assertEquals(listOf("zip_tree/real.txt"), names)
            }

            // Recursive delete removes the tree and its links, not the targets.
            val deleteTree = makeTree("delete_tree")
            val delete = FileOpsTool.handle(
                args(
                    "delete", root,
                    "path" to deleteTree.absolutePath, "recursive" to true, "dryRun" to false,
                ),
            )
            assertTrue(delete.getBoolean("ok"))
            assertEquals(2, delete.getInt("removedSymlinks"))
            assertFalse(deleteTree.exists())
            assertEquals("needle secret", outsideFile.readText())
        } finally {
            base.deleteRecursively()
        }
    }

    @Test
    fun unzipThroughPlantedSymlinkRejected() {
        val base = Files.createTempDirectory("fileops_unzip").toFile()
        try {
            val root = File(base, "root").apply { mkdirs() }
            val outsideDir = File(base, "outside").apply { mkdirs() }
            val dest = File(root, "dest").apply { mkdirs() }
            link(File(dest, "linkdir"), outsideDir)

            val zipFile = File(root, "evil.zip")
            ZipOutputStream(zipFile.outputStream().buffered()).use { out ->
                out.putNextEntry(ZipEntry("linkdir/evil.txt"))
                out.write("pwned".toByteArray())
                out.closeEntry()
                out.putNextEntry(ZipEntry("good.txt"))
                out.write("good".toByteArray())
                out.closeEntry()
            }
            val unzip = FileOpsTool.handle(
                args(
                    "unzip", root,
                    "path" to zipFile.absolutePath, "outputDir" to dest.absolutePath,
                    "dryRun" to false, "overwrite" to true,
                ),
            )
            assertFalse(unzip.getBoolean("ok"))
            assertEquals("PATH_OUTSIDE_WORKSPACE", errorCode(unzip))
            assertFalse(File(outsideDir, "evil.txt").exists())
            // Preflight rejects the whole archive: even the good entry is not written.
            assertFalse(File(dest, "good.txt").exists())

            // A clean archive into a clean dest still works.
            val cleanDest = File(root, "clean_dest")
            val clean = FileOpsTool.handle(
                args(
                    "unzip", root,
                    "path" to zipFile.absolutePath, "outputDir" to cleanDest.absolutePath,
                    "dryRun" to false,
                ),
            )
            // linkdir/evil.txt is a plain nested path in a clean dest: allowed.
            assertTrue(clean.getBoolean("ok"))
            assertEquals("good", File(cleanDest, "good.txt").readText())
            assertEquals("pwned", File(cleanDest, "linkdir/evil.txt").readText())
        } finally {
            base.deleteRecursively()
        }
    }

    @Test
    fun legitimateRootsKeepWorking() {
        val base = Files.createTempDirectory("fileops_legit").toFile()
        try {
            val root = File(base, "root").apply { mkdirs() }

            val write = FileOpsTool.handle(
                args(
                    "write", root,
                    "path" to File(root, "sub/a.txt").absolutePath,
                    "content" to "hello root", "dryRun" to false,
                ),
            )
            assertTrue(write.getBoolean("ok"))

            val read = FileOpsTool.handle(
                args("read", root, "path" to File(root, "sub/a.txt").absolutePath),
            )
            assertTrue(read.getBoolean("ok"))
            assertTrue(read.getString("content").contains("hello root"))

            // Root itself: list/info/grep work, delete/rename of the root do not.
            assertTrue(FileOpsTool.handle(args("list", root, "path" to root.absolutePath)).getBoolean("ok"))
            assertTrue(FileOpsTool.handle(args("info", root, "path" to root.absolutePath)).getBoolean("ok"))
            val grepRoot = FileOpsTool.handle(
                args("grep", root, "path" to root.absolutePath, "pattern" to "hello"),
            )
            assertTrue(grepRoot.getBoolean("ok"))
            assertEquals(1, grepRoot.getInt("count"))

            val deleteRoot = FileOpsTool.handle(
                args(
                    "delete", root,
                    "path" to root.absolutePath, "recursive" to true, "dryRun" to false,
                ),
            )
            assertFalse(deleteRoot.getBoolean("ok"))
            assertTrue(root.exists())

            // Symlink to a target inside the root stays usable.
            val insideLink = File(root, "inside_link.txt")
            link(insideLink, File(root, "sub/a.txt"))
            val readLink = FileOpsTool.handle(args("read", root, "path" to insideLink.absolutePath))
            assertTrue(readLink.getBoolean("ok"))
            assertTrue(readLink.getString("content").contains("hello root"))

            // Copy/rename/diff/mkdir inside the root.
            val copy = FileOpsTool.handle(
                args(
                    "copy", root,
                    "path" to File(root, "sub").absolutePath,
                    "target" to File(root, "sub_copy").absolutePath, "dryRun" to false,
                ),
            )
            assertTrue(copy.getBoolean("ok"))
            assertEquals("hello root", File(root, "sub_copy/a.txt").readText())

            val copyIntoSelf = FileOpsTool.handle(
                args(
                    "copy", root,
                    "path" to File(root, "sub").absolutePath,
                    "target" to File(root, "sub/nested").absolutePath, "dryRun" to false,
                ),
            )
            assertFalse(copyIntoSelf.getBoolean("ok"))

            val mkdir = FileOpsTool.handle(
                args("mkdir", root, "path" to File(root, "made").absolutePath, "dryRun" to false),
            )
            assertTrue(mkdir.getBoolean("ok"))

            val rename = FileOpsTool.handle(
                args(
                    "rename", root,
                    "path" to File(root, "sub_copy/a.txt").absolutePath,
                    "target" to File(root, "made/b.txt").absolutePath, "dryRun" to false,
                ),
            )
            assertTrue(rename.getBoolean("ok"))
            assertEquals("hello root", File(root, "made/b.txt").readText())

            // Second root in the list is honored (resolutionRoots multi-root).
            val root2 = File(base, "root2").apply { mkdirs() }
            File(root2, "other.txt").writeText("second root")
            val multi = FileOpsTool.handle(
                JSONObject().put("action", "read")
                    .put("path", File(root2, "other.txt").absolutePath)
                    .put(
                        "allowedRoots",
                        JSONArray().put(root.absolutePath).put(root2.absolutePath),
                    ),
            )
            assertTrue(multi.getBoolean("ok"))
        } finally {
            base.deleteRecursively()
        }
    }
}
