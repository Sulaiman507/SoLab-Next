package com.psyche.kelivo.workspace

import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.MessageDigest

data class BindMount(
    val host: String,
    val guest: String,
    val readOnly: Boolean = false,
)

data class ProotLaunch(
    val argv: List<String>,
    val processEnv: Map<String, String>,
    val workingDirectory: File,
)

object ProotCommand {
    const val EXEC_LIB = "libproot_exec.so"
    const val LOADER_LIB = "libproot_loader.so"
    const val TALLOC_LIB = "libtalloc.so"
    const val TALLOC_SONAME = "libtalloc.so.2"

    /** proot is also linked against this one (Android shared memory shim). */
    const val SHMEM_LIB = "libandroid-shmem.so"
    const val BASH_EVAL = "cd -- \"\$1\" && eval \"\$2\""

    fun validateGuestCwd(cwd: String): String {
        val trimmed = cwd.trim()
        require(trimmed.startsWith("/")) { "guest cwd must be an absolute path" }
        require(!trimmed.contains('\u0000')) { "guest cwd contains a NUL byte" }
        require(trimmed.split('/').none { it == ".." }) {
            "guest cwd must not contain .. segments"
        }
        return trimmed
    }

    fun build(
        nativeLibDir: File,
        rootfsDir: File,
        tmpDir: File,
        binds: List<BindMount>,
        cwd: String,
        command: String?,
        env: Map<String, String>,
        extraArgs: List<String> = emptyList(),
        shell: String? = null,
        includeLibraryPath: Boolean = File(nativeLibDir, TALLOC_LIB).isFile,
    ): ProotLaunch {
        val guestCwd = validateGuestCwd(cwd)
        require(extraArgs.none { it.contains('\u0000') }) { "PRoot argument contains a NUL byte" }
        val guestShell = shell?.takeIf { it.isNotBlank() } ?: if (
            RootfsInfo.guestFile(rootfsDir, "/bin/bash").let { it.isFile && it.canExecute() }
        ) "/bin/bash" else "/bin/sh"
        validateGuestCwd(guestShell)
        val argv = mutableListOf(
            File(nativeLibDir, EXEC_LIB).absolutePath,
            "--root-id",
            "--link2symlink",
            "--kill-on-exit",
            *extraArgs.toTypedArray(),
            "-r",
            rootfsDir.absolutePath,
            "-w",
            guestCwd,
        )
        for (bind in binds) {
            if (bind.host.isBlank() || bind.guest.isBlank()) continue
            argv += "-b"
            argv += "${bind.host}:${bind.guest}"
        }
        // PRoot bindings are writable. The app and file tools enforce the
        // user's read-only preference; arbitrary shell programs are not isolated.
        argv += listOf("-b", "/dev", "-b", "/proc", "-b", "/sys")
        argv += listOf("/usr/bin/env", "-i")

        val guestEnv = LinkedHashMap(env)
        // env -i discards the host environment. Export guest defaults so child
        // processes (including dpkg) receive PATH, not only bash's shell default.
        guestEnv.putIfAbsent("HOME", "/root")
        guestEnv.putIfAbsent("PATH", "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin")
        guestEnv.putIfAbsent("LANG", "C.UTF-8")
        if (command == null) {
            guestEnv.putIfAbsent("TERM", "xterm-256color")
        }
        for ((key, value) in guestEnv) {
            argv += "$key=$value"
        }

        if (command == null) {
            argv += listOf(guestShell, "-l")
        } else {
            argv += listOf(guestShell, "-lc", BASH_EVAL, "kelivo", guestCwd, command)
        }

        val processEnv = linkedMapOf(
            "PROOT_LOADER" to File(nativeLibDir, LOADER_LIB).absolutePath,
            "PROOT_TMP_DIR" to tmpDir.absolutePath,
            "TMPDIR" to tmpDir.absolutePath,
        )
        if (includeLibraryPath) {
            processEnv["LD_LIBRARY_PATH"] =
                tmpDir.absolutePath + File.pathSeparator + nativeLibDir.absolutePath
        }

        return ProotLaunch(
            argv = argv,
            processEnv = processEnv,
            workingDirectory = rootfsDir.parentFile ?: rootfsDir,
        )
    }

    private fun sha256Hex(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    /** Copy libtalloc.so to the SONAME proot actually DT_NEEDs. */
    fun stageTalloc(nativeLibDir: File, tmpDir: File) {
        val source = File(nativeLibDir, TALLOC_LIB)
        if (!source.isFile) return
        tmpDir.mkdirs()
        val staged = File(tmpDir, TALLOC_SONAME)
        // E-m29: length+mtime is not identity (same-length, newer but
        // different staged copy was kept forever); compare content
        // hash, and publish via temp+atomic rename so a concurrent
        // proot start never loads a half-written library.
        if (staged.isFile && staged.length() == source.length() &&
            sha256Hex(staged) == sha256Hex(source)
        ) {
            return
        }
        val tmp = File(tmpDir, "$TALLOC_SONAME.tmp-${System.nanoTime()}")
        try {
            source.copyTo(tmp, overwrite = true)
            try {
                Files.move(
                    tmp.toPath(),
                    staged.toPath(),
                    StandardCopyOption.ATOMIC_MOVE,
                    StandardCopyOption.REPLACE_EXISTING,
                )
            } catch (_: Exception) {
                Files.move(
                    tmp.toPath(),
                    staged.toPath(),
                    StandardCopyOption.REPLACE_EXISTING,
                )
            }
        } finally {
            tmp.delete()
        }
    }
}


internal fun validateExternalMounts(mounts: List<BindMount>) {
    val prefix = "/mounts/"
    require(mounts.size <= 10 && mounts.map { it.guest.lowercase() }.distinct().size == mounts.size)
    for (mount in mounts) {
        require(mount.guest.startsWith(prefix))
        val name = mount.guest.removePrefix(prefix)
        require(name.isNotEmpty() && name == name.trim() && name != "." && name != "..")
        require(name.none { it == '/' || it == '\\' || it == ':' || it.code < 32 || it.code == 127 })
        require(File(mount.host).isAbsolute && mount.host.none { it == ':' || it == '\u0000' })
        // E-M07: lexical shape alone let a mount alias the whole filesystem,
        // all of shared storage, or the app-data ancestors, reaching
        // read-only zones through /mounts. Canonical form also catches
        // symlink spellings such as /sdcard.
        require(!isBroadMountRoot(mount.host)) {
            "external mount host is too broad: ${mount.host}"
        }
        require(!isBroadMountRoot(File(mount.host).canonicalPath)) {
            "external mount host resolves to a broad root: ${mount.host}"
        }
    }
}

// E-M07: roots whose bind would expose far more than one chosen folder.
internal fun isBroadMountRoot(host: String): Boolean {
    var normalized = host.replace('\\', '/')
    while (normalized.length > 1 && normalized.endsWith("/")) {
        normalized = normalized.dropLast(1)
    }
    if (normalized in setOf("/", "/storage", "/storage/emulated", "/sdcard", "/data", "/data/user")) {
        return true
    }
    return Regex("^/storage/emulated/[0-9]+$").matches(normalized) ||
        Regex("^/data/user/[0-9]+$").matches(normalized)
}

private fun canonicalHost(path: String): String =
    runCatching { File(path).canonicalPath }.getOrDefault(path)

private fun hostOverlaps(a: String, b: String): Boolean {
    val left = canonicalHost(a)
    val right = canonicalHost(b)
    return left == right ||
        left.startsWith(right.trimEnd('/') + "/") ||
        right.startsWith(left.trimEnd('/') + "/")
}

// E-M07 defense in depth at exec time: the Dart provider and WorkspacePaths
// refuse mounts aliasing protected roots, but the bind table assembled here
// is what PRoot actually mounts. Drop any external mount overlapping a
// zone bind host (workspace/chat/skills/tmp) or the rootfs, in either
// direction, so a stale or hand-crafted mount list cannot re-open the
// alias. Dropped mounts simply do not appear under /mounts for this run.
internal fun filterExternalMounts(
    external: List<BindMount>,
    protectedHosts: List<String>,
): List<BindMount> = external.filter { mount ->
    !isBroadMountRoot(mount.host) &&
        !isBroadMountRoot(canonicalHost(mount.host)) &&
        protectedHosts.none { hostOverlaps(mount.host, it) }
}
