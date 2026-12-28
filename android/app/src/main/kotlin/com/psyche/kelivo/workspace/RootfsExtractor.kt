package com.psyche.kelivo.workspace

import java.io.BufferedInputStream
import java.io.EOFException
import java.io.File
import java.io.InputStream
import java.io.OutputStream
import java.nio.file.Files
import java.util.Locale
import java.util.zip.GZIPInputStream
import org.tukaani.xz.XZInputStream

object RootfsExtractor {
    private const val BLOCK = 512
    private const val BUFFER = 64 * 1024
    private const val PROGRESS_MS = 200L

    // E-m32: hostile-archive budgets (real rootfs images are far
    // below both); exceeding either aborts instead of filling disk.
    internal const val MAX_ENTRIES = 1_000_000
    internal const val MAX_TOTAL_BYTES = 16L * 1024 * 1024 * 1024

    data class ExtractResult(
        val entries: Int,
        val bytes: Long,
        val skippedSpecialEntries: Int,
        val skippedHardlinks: Int,
    )

    fun extract(
        archive: File,
        destDir: File,
        format: String,
        onProgress: (entries: Int, bytes: Long, currentEntry: String) -> Unit = { _, _, _ -> },
    ): ExtractResult {
        require(archive.isFile && archive.length() > 0L) {
            "archive is missing or empty: ${archive.absolutePath}"
        }
        destDir.mkdirs()
        // Anchor all entries to the original directory, even if its path is
        // replaced by a symlink later in the extraction.
        val root = destDir.canonicalFile
        require(root.isDirectory) { "rootfs destination is not a directory" }
        val raw = BufferedInputStream(archive.inputStream(), BUFFER)
        val input = when (format.lowercase(Locale.US)) {
            "tar.gz", "tgz" -> GZIPInputStream(raw)
            "tar.xz", "txz" -> XZInputStream(raw)
            "tar" -> raw
            else -> {
                raw.close()
                throw IllegalArgumentException("unsupported rootfs format: $format")
            }
        }
        // Directory modes are deferred until after unpacking (see below).
        val deferredDirModes = mutableListOf<Pair<File, Int>>()
        val state = UnpackState()
        try {
            input.use { stream ->
                unpack(stream, root, deferredDirModes, state, onProgress)
            }
            // E-m38: hardlinks deferred to a second pass so archive
            // order (link before target) cannot abort the install.
            for ((target, link) in state.deferredHardlinks) {
                if (!writeHardlink(root, target, link)) {
                    state.skippedHardlinks++
                }
            }
        } finally {
            // E-m32: restore deferred dir modes/mtimes even when unpack
            // throws midway (staging is discarded by Dart, but a
            // partially-kept tree must not stay world-writable).
            for ((dir, mode) in deferredDirModes) {
                applyMode(dir, mode)
            }
            for ((dir, mtime) in state.deferredDirMtimes) {
                try {
                    dir.setLastModified(mtime)
                } catch (_: Exception) {
                }
            }
        }
        return ExtractResult(
            entries = state.entries,
            bytes = state.bytes,
            skippedSpecialEntries = state.skippedSpecial,
            skippedHardlinks = state.skippedHardlinks,
        )
        // Directory modes/mtimes are restored in the finally above,
        // after the whole archive is unpacked (like GNU tar).
    }

    private class UnpackState {
        var entries = 0
        var bytes = 0L
        var skippedSpecial = 0
        var skippedHardlinks = 0
        val deferredHardlinks = mutableListOf<Pair<File, String>>()
        val deferredDirMtimes = mutableListOf<Pair<File, Long>>()
    }

    internal fun sanitizeTarPath(path: String): String {
        val normalized = path.replace('\\', '/').trim()
        require(!normalized.startsWith("/")) { "absolute tar path rejected: $path" }
        require(!normalized.contains('\u0000')) { "tar path contains a NUL byte" }
        val parts = normalized.split('/')
        require(parts.none { it == ".." }) {
            "tar path escapes destination: $path"
        }
        return parts.filter { it.isNotEmpty() && it != "." }.joinToString("/")
    }

    // root is the canonical directory captured once by extract(). Never
    // re-resolve it here: an entry must be strictly below that fixed boundary.
    internal fun resolveInside(root: File, path: String): File {
        val sanitized = sanitizeTarPath(path)
        require(sanitized.isNotEmpty()) { "tar path is blank" }
        val target = File(root, sanitized).canonicalFile
        require(target.path.startsWith(root.path + File.separator)) {
            "tar path escapes destination: $path"
        }
        return target
    }

    private fun unpack(
        input: InputStream,
        destDir: File,
        deferredDirModes: MutableList<Pair<File, Int>>,
        state: UnpackState,
        onProgress: (entries: Int, bytes: Long, currentEntry: String) -> Unit,
    ) {
        val reader = TarStream(input)
        var lastEmit = 0L
        fun emit(name: String, force: Boolean = false) {
            val now = System.currentTimeMillis()
            if (!force && now - lastEmit < PROGRESS_MS) return
            lastEmit = now
            onProgress(state.entries, state.bytes, name)
        }

        while (true) {
            val entry = reader.nextEntry() ?: break
            require(state.entries < MAX_ENTRIES) {
                "rootfs archive exceeds entry budget ($MAX_ENTRIES)"
            }
            require(entry.size >= 0 && state.bytes + entry.size <= MAX_TOTAL_BYTES) {
                "rootfs archive exceeds extracted-bytes budget"
            }
            val written = writeEntry(
                reader, destDir, entry, deferredDirModes, state,
            )
            state.bytes += written
            state.entries++
            emit(entry.name)
        }
        emit("", force = true)
    }

    private fun writeEntry(
        reader: TarStream,
        root: File,
        entry: TarEntry,
        deferredDirModes: MutableList<Pair<File, Int>>,
        state: UnpackState,
    ): Long {
        if (entry.name.isEmpty()) {
            require(entry.kind == TarKind.DIRECTORY) {
                "non-directory tar entry targets extraction root"
            }
            reader.skipCount(entry.size)
            reader.align(entry.size)
            return 0L
        }
        val target = resolveInside(root, entry.name)
        target.parentFile?.mkdirs()
        var written = 0L
        when (entry.kind) {
            TarKind.DIRECTORY -> {
                // E-m32: dir entry over a regular file is a type
                // conflict; fail loudly instead of applying a
                // directory mode to a file.
                require(!target.exists() || target.isDirectory) {
                    "tar directory entry conflicts with existing file: ${entry.name}"
                }
                target.mkdirs()
                check(target.isDirectory) {
                    "cannot create tar directory: ${entry.name}"
                }
                // Keep it writable while files are still being extracted
                // into it; the exact mode is restored after the whole
                // archive is unpacked (see extract()).
                applyMode(target, entry.mode or 0b010_000_000)
                deferredDirModes.add(target to entry.mode)
            }
            TarKind.SYMLINK -> {
                if (!writeSymlink(root, target, entry.link)) {
                    state.skippedSpecial++
                }
            }
            // E-m38: defer; target may appear later in the archive.
            TarKind.HARDLINK -> state.deferredHardlinks.add(target to entry.link)
            TarKind.FILE -> {
                require(!target.isDirectory) {
                    "tar file entry conflicts with existing directory: ${entry.name}"
                }
                target.outputStream().use { out -> reader.drainInto(out, entry.size) }
                applyMode(target, entry.mode)
                written = entry.size
            }
            TarKind.OTHER -> {
                // E-m39: device/FIFO/sparse entries are dropped (the
                // guest recreates device nodes via proot binds), but
                // never silently: count + log each one.
                state.skippedSpecial++
                android.util.Log.w(
                    "KelivoWorkspace",
                    "skipping special tar entry: ${entry.name}",
                )
                reader.skipCount(entry.size)
            }
        }
        if (entry.kind != TarKind.FILE && entry.kind != TarKind.OTHER) {
            reader.skipCount(entry.size)
        }
        reader.align(entry.size)
        if (entry.mtime > 0 && entry.kind != TarKind.SYMLINK) {
            if (entry.kind == TarKind.DIRECTORY) {
                // E-m32: dir mtime deferred; later file creation
                // inside would clobber it.
                state.deferredDirMtimes.add(target to entry.mtime * 1000)
            } else {
                try {
                    target.setLastModified(entry.mtime * 1000)
                } catch (_: Exception) {
                }
            }
        }
        return written
    }

    private fun writeSymlink(root: File, target: File, linkName: String): Boolean {
        if (linkName.isBlank()) return false
        if (File(linkName).isAbsolute) {
            // Guest-absolute target (e.g. /usr/bin/python). Keep as written.
        } else {
            val resolved = File(target.parentFile ?: root, linkName).canonicalFile
            require(resolved.path == root.path || resolved.path.startsWith(root.path + File.separator)) {
                "symlink escapes destination: ${target.name} -> $linkName"
            }
        }
        if (target.exists() || Files.isSymbolicLink(target.toPath())) {
            // E-m32: symlink over a non-empty directory cannot replace
            // it; skip+report instead of aborting the whole extraction.
            if (target.isDirectory && !Files.isSymbolicLink(target.toPath()) &&
                (target.list()?.isNotEmpty() == true)
            ) {
                android.util.Log.w(
                    "KelivoWorkspace",
                    "skipping symlink over non-empty directory: ${target.name}",
                )
                return false
            }
            target.delete()
        }
        Files.createSymbolicLink(target.toPath(), File(linkName).toPath())
        return true
    }

    private fun writeHardlink(root: File, target: File, linkName: String): Boolean {
        if (linkName.isBlank()) return false
        val source = resolveInside(root, linkName.trimStart('/'))
        if (!source.isFile) {
            android.util.Log.w(
                "KelivoWorkspace",
                "skipping hardlink with missing source: $linkName",
            )
            return false
        }
        if (target.exists() || Files.isSymbolicLink(target.toPath())) {
            if (target.isDirectory && !Files.isSymbolicLink(target.toPath()) &&
                (target.list()?.isNotEmpty() == true)
            ) {
                return false
            }
            target.delete()
        }
        target.parentFile?.mkdirs()
        // E-m38: real hardlink when the filesystem allows it; copy is
        // the fallback (some Android filesystems refuse createLink).
        val linked = runCatching {
            Files.createLink(target.toPath(), source.toPath())
            true
        }.getOrDefault(false)
        if (!linked) {
            source.copyTo(target, overwrite = true)
            target.setReadable(source.canRead(), true)
            target.setWritable(source.canWrite(), true)
            target.setExecutable(source.canExecute(), true)
        }
        return true
    }

    private fun applyMode(file: File, mode: Int) {
        try {
            val os = Class.forName("android.system.Os")
            val chmod = os.getMethod("chmod", String::class.java, Int::class.javaPrimitiveType)
            chmod.invoke(null, file.absolutePath, mode)
            return
        } catch (_: Throwable) {
        }
        try {
            // E-m39: consistent owner-only fallback (Java cannot
            // express group/other bits; granting everyone read/exec
            // for an owner-only mode was the inconsistency).
            file.setReadable(mode and 0b100_000_000 != 0, true)
            file.setWritable(mode and 0b010_000_000 != 0, true)
            file.setExecutable(mode and 0b001_000_000 != 0, true)
        } catch (_: Exception) {
        }
    }

    private enum class TarKind { FILE, DIRECTORY, SYMLINK, HARDLINK, OTHER }

    private class TarEntry(
        val name: String,
        val mode: Int,
        val size: Long,
        val mtime: Long,
        val kind: TarKind,
        val link: String,
    )

    private class TarStream(private val source: InputStream) {
        private val block = ByteArray(BLOCK)
        private val payload = ByteArray(BUFFER)

        fun nextEntry(
            depth: Int = 0,
            nameOverride: String? = null,
            linkOverride: String? = null,
        ): TarEntry? {
            val header = readHeader() ?: return null
            if (header.name.isEmpty() && nameOverride == null && linkOverride == null &&
                header.kind == TarKind.OTHER && header.size == 0L
            ) {
                align(header.size)
                return nextEntry()
            }
            return when (header.typeFlag) {
                'L' -> {
                    require(depth < 8) { "tar long-name nesting too deep" }
                    val name = readPayloadText(header.size)
                    align(header.size)
                    nextEntry(depth + 1, name, linkOverride)
                }
                'K' -> {
                    require(depth < 8) { "tar long-link nesting too deep" }
                    val link = readPayloadText(header.size)
                    align(header.size)
                    nextEntry(depth + 1, nameOverride, link)
                }
                'x', 'g' -> {
                    require(depth < 8) { "tar pax nesting too deep" }
                    val fields = parsePax(readPayloadText(header.size))
                    align(header.size)
                    nextEntry(depth + 1, fields["path"] ?: nameOverride, fields["linkpath"] ?: linkOverride)
                }
                else -> {
                    val name = nameOverride ?: header.name
                    val link = linkOverride ?: header.link
                    if (name.isEmpty()) {
                        skipCount(header.size)
                        align(header.size)
                        return nextEntry()
                    }
                    TarEntry(
                        // B16：绝对路径条目按 GNU tar 惯例去掉前导 "/" 后解到目标目录内
                        // （原来原样放行，随后 resolveInside 拒绝，整个解压被一个条目中止）。
                        // ".." 逃逸仍由 sanitizeTarPath 拒绝。
                        name = sanitizeTarPath(name.trimStart('/')),
                        mode = header.mode,
                        size = header.size,
                        mtime = header.mtime,
                        kind = header.kind,
                        link = link,
                    )
                }
            }
        }

        private class Header(
            val name: String,
            val mode: Int,
            val size: Long,
            val mtime: Long,
            val kind: TarKind,
            val link: String,
            val typeFlag: Char,
        )

        private fun readHeader(): Header? {
            val got = readInto(block)
            if (got == 0) return null
            if (got < BLOCK) throw EOFException("tar ended mid-header")
            if (block.all { it == 0.toByte() }) return null
            val name = text(0, 100)
            val prefix = text(345, 155)
            val full = listOf(prefix, name).filter { it.isNotBlank() }.joinToString("/")
            val flag = block[156].toInt().toChar()
            val kind = when (flag) {
                '0', '\u0000' -> TarKind.FILE
                '5' -> TarKind.DIRECTORY
                '2' -> TarKind.SYMLINK
                '1' -> TarKind.HARDLINK
                else -> TarKind.OTHER
            }
            return Header(
                name = full,
                mode = octal(100, 8).toInt(),
                size = octal(124, 12),
                mtime = octal(136, 12),
                kind = kind,
                link = text(157, 100),
                typeFlag = flag,
            )
        }

        fun drainInto(out: OutputStream, size: Long) {
            var remaining = size
            while (remaining > 0) {
                checkAlive()
                val want = minOf(payload.size.toLong(), remaining).toInt()
                val read = source.read(payload, 0, want)
                if (read < 0) throw EOFException("tar payload ended early")
                out.write(payload, 0, read)
                remaining -= read
            }
        }

        fun skipCount(size: Long) {
            var remaining = size
            while (remaining > 0) {
                checkAlive()
                val skipped = source.skip(remaining)
                if (skipped > 0) {
                    remaining -= skipped
                } else if (source.read() >= 0) {
                    remaining--
                } else {
                    throw EOFException("tar payload ended early")
                }
            }
        }

        fun align(size: Long) {
            val pad = size % BLOCK
            if (pad != 0L) skipCount(BLOCK - pad)
        }

        private fun readPayloadText(size: Long): String {
            require(size <= Int.MAX_VALUE) { "tar record too large: $size" }
            val bytes = ByteArray(size.toInt())
            val read = readInto(bytes)
            if (read != bytes.size) throw EOFException("tar payload ended early")
            return String(bytes, Charsets.UTF_8).trimEnd('\u0000', '\n')
        }

        private fun readInto(buffer: ByteArray): Int {
            var offset = 0
            while (offset < buffer.size) {
                val read = source.read(buffer, offset, buffer.size - offset)
                if (read < 0) break
                offset += read
            }
            return offset
        }

        private fun text(offset: Int, width: Int): String {
            var end = offset + width
            for (i in offset until offset + width) {
                if (block[i] == 0.toByte()) {
                    end = i
                    break
                }
            }
            return String(block, offset, end - offset, Charsets.UTF_8).trim()
        }

        private fun octal(offset: Int, width: Int): Long {
            val first = block[offset].toInt() and 0xFF
            if (first and 0x80 != 0) {
                var value = 0L
                for (i in 1 until width) {
                    value = (value shl 8) or (block[offset + i].toLong() and 0xFF)
                }
                return value
            }
            val digits = text(offset, width).filter { it in '0'..'7' }
            return digits.toLongOrNull(8) ?: 0L
        }

        private fun parsePax(text: String): Map<String, String> {
            val fields = mutableMapOf<String, String>()
            var cursor = 0
            while (cursor < text.length) {
                val space = text.indexOf(' ', cursor)
                if (space < 0) break
                val length = text.substring(cursor, space).toIntOrNull() ?: break
                // B16：长度 <= 0 或比「长度字段本身」还短的记录是损坏的 PAX 头；
                // 原来 substring(space + 1, end) 会抛 StringIndexOutOfBoundsException。
                if (length <= 0) break
                val end = (cursor + length).coerceAtMost(text.length)
                if (end < space + 1) break
                val record = text.substring(space + 1, end).trimEnd('\n')
                val equals = record.indexOf('=')
                if (equals > 0) {
                    fields[record.substring(0, equals)] = record.substring(equals + 1)
                }
                cursor += length
            }
            return fields
        }

        private fun checkAlive() {
            if (Thread.currentThread().isInterrupted) {
                throw InterruptedException("rootfs extract cancelled")
            }
        }
    }
}
