package zhou.solab.tools

import java.io.File
import java.util.zip.ZipFile

 // M-05: measuring the input basis for [InputBudgetPolicy].
 //
 // Every function returns null for "could not measure" and a real byte
 // count (possibly a measured true zero: empty readable directory,
 // empty file, zip with no dex) otherwise. The previous helpers in
 // SolabChannel returned 0 for both, and zero always passed the budget
 // gate whenever the heap reading was trustworthy, so a huge decode
 // directory that could not be counted bypassed the gate built for it.
internal object InputBasisMeasurer {

    private fun saturatingAdd(total: Long, add: Long): Long =
        if (add > 0 && total > Long.MAX_VALUE - add) Long.MAX_VALUE else total + add

     // Recursive content bytes of a decode directory (apkRebuild build
     // input). Null when the directory is missing, is not a directory,
     // or any subdirectory cannot be listed: a partial sum would
     // understate the basis, which is exactly the M-05 hole. Symlinked
     // directories are counted through their target once (canonical
     // visited set), so a symlink cycle cannot loop or double-count.
    fun directoryContentBytes(dir: File, excludeRootApkOutputs: Boolean = false): Long? {
        if (!dir.isDirectory) return null
        return try {
            var total = 0L
            val visited = HashSet<String>()
            val stack = ArrayDeque<Pair<File, Boolean>>()
            stack.addLast(dir to true)
            while (stack.isNotEmpty()) {
                val (current, isRoot) = stack.removeLast()
                val canonical = try {
                    current.canonicalPath
                } catch (_: Exception) {
                    return null
                }
                if (!visited.add(canonical)) continue
                val children = current.listFiles() ?: return null
                for (child in children) {
                    when {
                        child.isDirectory -> stack.addLast(child to false)
                        // m-51: a previous build output (*.apk at the
                        // decode-dir root) is not build input; counting
                        // it false-refused rebuilds. Nested .apk files
                        // are payload and still count.
                        child.isFile && excludeRootApkOutputs && isRoot &&
                            child.name.endsWith(".apk", ignoreCase = true) -> Unit
                        child.isFile -> total = saturatingAdd(total, child.length())
                        // Broken symlink / special file: the build tool
                        // cannot read payload from it either; it adds no
                        // heap basis. Not a measurement failure.
                        else -> Unit
                    }
                }
            }
            total
        } catch (_: Exception) {
            null
        }
    }

     // Total uncompressed bytes of all zip entries (central directory
     // only). Null when the zip table cannot be read or an entry size
     // is unknown in both forms; the caller then falls back to the
     // whole-file basis instead of trusting a made-up zero.
    fun apkUncompressedBytes(apk: File): Long? {
        return try {
            ZipFile(apk).use { zip ->
                var total = 0L
                val entries = zip.entries()
                while (entries.hasMoreElements()) {
                    val entry = entries.nextElement()
                    if (entry.isDirectory) continue
                    val size = when {
                        entry.size >= 0 -> entry.size
                        entry.compressedSize >= 0 -> entry.compressedSize
                        else -> return null
                    }
                    total = saturatingAdd(total, size)
                }
                total
            }
        } catch (_: Exception) {
            null
        }
    }

     // Dex entry sizes from the central directory. Null when the zip
     // table cannot be read or a dex entry size is unknown; an empty
     // map is a measured "this zip has no dex".
    fun dexEntrySizes(apk: File): Map<String, Long>? {
        return try {
            ZipFile(apk).use { zip ->
                val sizes = LinkedHashMap<String, Long>()
                val entries = zip.entries()
                while (entries.hasMoreElements()) {
                    val entry = entries.nextElement()
                    if (entry.isDirectory) continue
                    if (!entry.name.matches(DexIo.classesDexRegex)) continue
                    val size = when {
                        entry.size >= 0 -> entry.size
                        entry.compressedSize >= 0 -> entry.compressedSize
                        else -> return null
                    }
                    sizes[entry.name] = size
                }
                sizes
            }
        } catch (_: Exception) {
            null
        }
    }

     // m-50: jadx action=class without dexName loads the whole APK
     // only while total dex stays under the tool cap; past it the tool
     // falls back to per-dex loads. The honest basis is therefore
     // total dex under the cap, largest single dex over it. Single
     // source for the cap so channel and tool cannot drift apart.
    fun wholeApkDexCapBytes(heapLimitMb: Int): Long =
        heapLimitMb.toLong() * 3L / 100L * 1024L * 1024L

    fun jadxClassBasisBytes(dexSizes: Collection<Long>, heapLimitMb: Int): Long? {
        if (dexSizes.isEmpty()) return null
        val total = dexSizes.fold(0L) { acc, size -> saturatingAdd(acc, size) }
        return if (total <= wholeApkDexCapBytes(heapLimitMb)) total
        else dexSizes.max()
    }

     // Largest existing regular file among the candidates, or null when
     // none of them exists as a file. An existing empty file is a
     // measured zero, not unmeasurable.
    fun wholeFileBytes(candidates: List<String?>): Long? {
        var best: Long? = null
        for (candidate in candidates) {
            val path = candidate?.trim().orEmpty()
            if (path.isEmpty()) continue
            val file = File(path)
            if (!file.isFile) continue
            val length = file.length()
            if (best == null || length > best) best = length
        }
        return best
    }
}
