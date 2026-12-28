package com.psyche.kelivo.workspace

import android.app.Activity
import android.content.Intent
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.StatFs
import android.view.WindowManager
import com.psyche.kelivo.EngineChannelOwner
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.Executors
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

class WorkspacePlugin(private val context: Context) {
    private var attachedActivity: Activity? = null
    fun attachActivity(activity: Activity) {
        attachedActivity = activity
        directories.attachActivity(activity)
    }
    fun detachActivity(activity: Activity) {
        if (attachedActivity !== activity) return
        attachedActivity = null
        directories.detachActivity(activity)
    }
    companion object {
        const val CHANNEL_NAME = "app.workspace"
        const val EVENT_CHANNEL_NAME = "app.workspace/events"

        // A 32-bit APK can run on an ARM64 device. Match the app's native
        // libraries, not the device's preferred ABI, when selecting a rootfs.
        internal fun runtimeAbi(
            is64Bit: Boolean = Process.is64Bit(),
            abis: Array<String> = Build.SUPPORTED_ABIS,
        ): String {
            val supported = if (is64Bit) listOf("arm64-v8a", "x86_64") else listOf("armeabi-v7a")
            return abis.firstOrNull { it in supported } ?: ""
        }
    }

    // c-m10: bounded pool (was unbounded cached pool minting a thread per
    // concurrent workspace op). Excess work queues briefly, then rejects
    // with an error result instead of growing threads without limit.
    private val executor = ThreadPoolExecutor(
        4,
        8,
        60L,
        TimeUnit.SECONDS,
        ArrayBlockingQueue(64),
    )

    // B14：PTY 写/调整大小不能在主线程跑——PTY 缓冲满时 Os.write 会阻塞，主线程 ANR。
    // 单线程保证按键字节顺序不乱（cachedThreadPool 不保序），且一次卡住只影响 PTY 输入。
    private val ptyIoExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val events = WorkspaceEvents()
    private val execRunner = ExecRunner(events)
    private val ptySessions = PtySessions(events)
    private val directories = WorkspaceDirectoryAccess(context)
    private var externalMounts = emptyList<BindMount>()
    // E-m33: placeholder dirs under <rootfs>/mounts created by the app.
    private val placeholderNames = mutableSetOf<String>()
    private val placeholderLock = Any()
    // E-m33: per-destination extraction/patch serialization.
    private val destinationLocks = java.util.concurrent.ConcurrentHashMap<String, Any>()
    private var environmentBusy = false
    private val channelOwner = EngineChannelOwner("workspace")

    fun configure(messenger: BinaryMessenger, authoritative: Boolean = false) {
        // E-M14: a second engine must not re-register on this singleton; it
        // would steal the single WorkspaceEvents sink and share the exec/pty
        // session maps with the owning isolate. The UI engine is
        // authoritative and takes over if a background engine configured
        // first; the old engine's handlers and sink are dropped then.
        val claimed = channelOwner.claim(messenger, authoritative) { previous ->
            MethodChannel(previous, CHANNEL_NAME).setMethodCallHandler(null)
            EventChannel(previous, EVENT_CHANNEL_NAME).setStreamHandler(null)
            events.resetSink()
        }
        if (!claimed) return
        EventChannel(messenger, EVENT_CHANNEL_NAME).setStreamHandler(events)
        MethodChannel(messenger, CHANNEL_NAME).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "probe" -> result.success(probe())
                    "setEnvironmentBusy" -> {
                        environmentBusy = asMap(call.arguments)["busy"] == true
                        if (environmentBusy) {
                            execRunner.cancelAll()
                            ptySessions.closeAll()
                        }
                        result.success(null)
                    }
                    "inspectRootfs" -> runAsync(result, "invalid_rootfs") {
                        val args = asMap(call.arguments)
                        RootfsInfo.inspect(File(requiredString(args, "rootfsDir")), requiredString(args, "arch"))
                    }
                    "setExternalMounts" -> {
                        val next = parseBinds(asMap(call.arguments)["mounts"])
                        validateExternalMounts(next)
                        if (next != externalMounts) {
                            // E-m17: mount changes apply to subsequently
                            // started sessions only; running shells and
                            // terminals keep their bind snapshot instead
                            // of being killed mid-work.
                            externalMounts = next
                        }
                        result.success(null)
                    }
                    "hasDirectoryStorageAccess" -> result.success(directories.hasStorageAccess())
                    "requestDirectoryStorageAccess" -> directories.requestStorageAccess(result)
                    "pickDirectory" -> directories.pick(result)
                    "resolveDirectory" -> runAsync(result, "external_folder_unavailable") {
                        directories.resolve(requiredString(asMap(call.arguments), "token"))
                    }
                    "releaseDirectory" -> runAsync(result) {
                        directories.release(requiredString(asMap(call.arguments), "token"))
                        null
                    }
                    "exec" -> {
                        require(!environmentBusy) { "environment is being replaced" }
                        exec(asMap(call.arguments))
                        result.success(mapOf("started" to true))
                    }
                    "stdinWrite" -> runAsync(result) {
                        val args = asMap(call.arguments)
                        execRunner.writeStdin(requiredString(args, "runId"), args["data"] as ByteArray)
                        null
                    }
                    "cancel" -> {
                        val runId = asMap(call.arguments)["runId"]?.toString().orEmpty()
                        result.success(runId.isNotEmpty() && execRunner.cancel(runId))
                    }
                    "ptyOpen" -> {
                        require(!environmentBusy) { "environment is being replaced" }
                        result.success(mapOf("pid" to ptyOpen(asMap(call.arguments))))
                    }
                    "ptyWrite" -> {
                        val args = asMap(call.arguments)
                        runPtyIo(result) { ptyWrite(args) }
                    }
                    "ptyResize" -> {
                        val args = asMap(call.arguments)
                        runPtyIo(result) { ptyResize(args) }
                    }
                    "ptyClose" -> {
                        val sessionId = asMap(call.arguments)["sessionId"]?.toString().orEmpty()
                        if (sessionId.isNotEmpty()) ptySessions.close(sessionId)
                        result.success(null)
                    }
                    "extractRootfs" -> runAsync(result) { extractRootfs(asMap(call.arguments)) }
                    "patchRootfs" -> runAsync(result) { patchRootfs(asMap(call.arguments)) }
                    "sha256File" -> runAsync(result) {
                        Sha256.file(asMap(call.arguments)["path"]?.toString().orEmpty())
                    }
                    "keepScreenOn" -> {
                        keepScreenOn(asMap(call.arguments)["enabled"] == true)
                        result.success(null)
                    }
                    "freeSpace" -> result.success(freeSpace(asMap(call.arguments)))
                    else -> result.notImplemented()
                }
            } catch (error: IllegalArgumentException) {
                result.error("invalid_args", error.message, null)
            } catch (error: Exception) {
                result.error("workspace", error.message, null)
            }
        }
    }

    fun dispose() {
        directories.dispose()
        execRunner.cancelAll()
        ptySessions.closeAll()
        executor.shutdownNow()
        ptyIoExecutor.shutdownNow()
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean =
        directories.onActivityResult(requestCode, resultCode, data)

    fun onRequestPermissionsResult(requestCode: Int): Boolean =
        directories.onRequestPermissionsResult(requestCode)

    private fun probe(): Map<String, Any?> {
        val nativeLibDir = File(context.applicationInfo.nativeLibraryDir)
        val proot = File(nativeLibDir, ProotCommand.EXEC_LIB)
        val loader = File(nativeLibDir, ProotCommand.LOADER_LIB)
        // proot is dynamically linked against these two; a build that ships
        // proot without them reports "supported" and then fails every exec with
        // an exec-time dlopen error, which reads as a broken environment.
        val talloc = File(nativeLibDir, ProotCommand.TALLOC_LIB)
        val shmem = File(nativeLibDir, ProotCommand.SHMEM_LIB)
        if (proot.isFile) proot.setExecutable(true, false)
        if (loader.isFile) loader.setExecutable(true, false)
        val supported = proot.isFile && proot.canExecute() && loader.isFile && loader.canExecute() &&
            talloc.isFile && shmem.isFile
        val reason = when {
            supported -> null
            !proot.isFile -> "proot missing: ${proot.absolutePath}"
            !proot.canExecute() -> "proot not executable: ${proot.absolutePath}"
            !loader.isFile -> "loader missing: ${loader.absolutePath}"
            !loader.canExecute() -> "loader not executable: ${loader.absolutePath}"
            !talloc.isFile -> "proot dependency missing: ${talloc.absolutePath}"
            else -> "proot dependency missing: ${shmem.absolutePath}"
        }
        return hashMapOf(
            "supported" to supported,
            "abi" to runtimeAbi(),
            "prootPath" to proot.takeIf { it.isFile }?.absolutePath,
            "loaderPath" to loader.takeIf { it.isFile }?.absolutePath,
            "nativeLibDir" to nativeLibDir.absolutePath,
            "reason" to reason,
        )
    }

    private fun exec(args: Map<*, *>) {
        val runId = requiredString(args, "runId")
        execRunner.start(
            ExecRequest(
                runId = runId,
                nativeLibDir = File(context.applicationInfo.nativeLibraryDir),
                rootfsDir = File(requiredString(args, "rootfsDir")),
                tmpDir = File(requiredString(args, "tmpDir")),
                binds = commandBinds(args),
                cwd = ProotCommand.validateGuestCwd(requiredString(args, "cwd")),
                command = requiredString(args, "command"),
                env = parseEnv(args["env"]),
                timeoutMs = number(args["timeoutMs"], 60_000L),
                keepStdinOpen = args["keepStdinOpen"] == true,
                prootArguments = parseStringList(args["prootArguments"]),
                shell = args["shell"]?.toString(),
            ),
        )
    }

    private fun ptyOpen(args: Map<*, *>): Int {
        return ptySessions.open(
            sessionId = requiredString(args, "sessionId"),
            nativeLibDir = File(context.applicationInfo.nativeLibraryDir),
            rootfsDir = File(requiredString(args, "rootfsDir")),
            tmpDir = File(requiredString(args, "tmpDir")),
            binds = commandBinds(args),
            cwd = ProotCommand.validateGuestCwd(requiredString(args, "cwd")),
            env = parseEnv(args["env"]),
            cols = number(args["cols"], 80L).toInt(),
            rows = number(args["rows"], 24L).toInt(),
            prootArguments = parseStringList(args["prootArguments"]),
            shell = args["shell"]?.toString(),
        )
    }

    private fun ptyWrite(args: Map<*, *>) {
        val sessionId = requiredString(args, "sessionId")
        val data = args["data"] as? ByteArray ?: ByteArray(0)
        ptySessions.write(sessionId, data)
    }

    private fun ptyResize(args: Map<*, *>) {
        ptySessions.resize(
            sessionId = requiredString(args, "sessionId"),
            cols = number(args["cols"], 80L).toInt(),
            rows = number(args["rows"], 24L).toInt(),
        )
    }

    private fun extractRootfs(args: Map<*, *>): Map<String, Any> {
        val destDir = requiredString(args, "destDir")
        // E-m33: serialize concurrent extractions to one destination.
        val lock = destinationLocks.getOrPut(
            File(destDir).canonicalPath,
        ) { Any() }
        return synchronized(lock) { extractRootfsLocked(args, destDir) }
    }

    private fun extractRootfsLocked(
        args: Map<*, *>,
        destDir: String,
    ): Map<String, Any> {
        val format = requiredString(args, "format")
        var lastEmit = 0L
        val result = RootfsExtractor.extract(
            archive = File(requiredString(args, "archivePath")),
            destDir = File(destDir),
            format = format,
        ) { entries, bytes, currentEntry ->
            val now = System.currentTimeMillis()
            if (now - lastEmit < 200L && currentEntry.isNotEmpty()) return@extract
            lastEmit = now
            events.emit(
                hashMapOf(
                    "type" to "extract",
                    "destDir" to destDir,
                    "entries" to entries,
                    "bytes" to bytes,
                    "currentEntry" to currentEntry,
                ),
            )
        }
        return mapOf(
            "ok" to true,
            "entries" to result.entries,
            "bytes" to result.bytes,
            "skippedSpecialEntries" to result.skippedSpecialEntries,
            "skippedHardlinks" to result.skippedHardlinks,
        )
    }

    private fun patchRootfs(args: Map<*, *>): Map<String, Any> {
        val lock = destinationLocks.getOrPut(
            File(requiredString(args, "rootfsDir")).canonicalPath,
        ) { Any() }
        return synchronized(lock) { patchRootfsLocked(args) }
    }

    private fun patchRootfsLocked(args: Map<*, *>): Map<String, Any> {
        RootfsPatcher.patch(
            rootfsDir = File(requiredString(args, "rootfsDir")),
            dnsServers = parseStringList(args["dnsServers"]),
            hostname = args["hostname"]?.toString()?.trim().orEmpty().ifBlank { "localhost" },
            aptMirrorBaseUrl = args["aptMirrorBaseUrl"]?.toString()?.trim()?.takeIf { it.isNotEmpty() },
            ubuntuCodename = args["ubuntuCodename"]?.toString().orEmpty(),
            arch = requiredString(args, "arch"),
            // Dart declares the Android network GIDs it needs mapped into the
            // guest; /proc/self/status is only a fallback (it is empty when the
            // app process has no supplementary groups, e.g. no INTERNET).
            groupIds = (parseLongList(args["gids"]) + RootfsPatcher.readSupplementaryGids()).distinct(),
        )
        return mapOf("ok" to true)
    }

    /**
     * Disk pre-check for the Dart rootfs installer. Walks to the nearest
     * existing ancestor of [path] and reports space the app can still use.
     */
    private fun freeSpace(args: Map<*, *>): Map<String, Long> {
        val raw = requiredString(args, "path")
        var target = File(raw)
        while (!target.exists()) {
            target = target.parentFile
                ?: throw IllegalArgumentException("no existing ancestor for $raw")
        }
        val stat = StatFs(target.absolutePath)
        return mapOf(
            "freeBytes" to stat.availableBytes,
            "totalBytes" to stat.totalBytes,
        )
    }

    private fun keepScreenOn(enabled: Boolean) {
        val window = attachedActivity?.window ?: return
        if (enabled) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }

    /** 在 PTY 专用单线程上执行，错误码与原同步路径一致（invalid_args / workspace）。 */
    private fun runPtyIo(result: MethodChannel.Result, block: () -> Unit) {
        try {
            ptyIoExecutor.execute {
                try {
                    block()
                    mainHandler.post { result.success(null) }
                } catch (error: IllegalArgumentException) {
                    mainHandler.post { result.error("invalid_args", error.message, null) }
                } catch (error: Exception) {
                    mainHandler.post { result.error("workspace", error.message, null) }
                }
            }
        } catch (error: java.util.concurrent.RejectedExecutionException) {
            result.error("workspace", error.message, null)
        }
    }

    private fun runAsync(result: MethodChannel.Result, errorCode: String = "workspace", block: () -> Any?) {
        try {
            executor.execute {
                try {
                    val value = block()
                    mainHandler.post { result.success(value) }
                } catch (error: Exception) {
                    mainHandler.post { result.error(errorCode, error.message, null) }
                }
            }
        } catch (error: java.util.concurrent.RejectedExecutionException) {
            result.error(errorCode, "workspace executor busy: too many concurrent operations", null)
        }
    }

    private fun asMap(value: Any?): Map<*, *> = value as? Map<*, *> ?: emptyMap<Any, Any>()

    private fun requiredString(args: Map<*, *>, key: String): String {
        // Validate blank-ness but hand back the raw value: trimming here rewrote
        // protocol arguments silently (a directory named "my project " then
        // resolved to a different path in shell than in the file tools).
        val text = args[key]?.toString().orEmpty()
        require(text.isNotBlank()) { "missing $key" }
        return text
    }

    private fun number(value: Any?, fallback: Long): Long = when (value) {
        is Number -> value.toLong()
        is String -> value.toLongOrNull() ?: fallback
        else -> fallback
    }

    private fun parseEnv(raw: Any?): Map<String, String> {
        val map = raw as? Map<*, *> ?: return emptyMap()
        val out = LinkedHashMap<String, String>()
        for ((key, value) in map) {
            if (key == null || value == null) continue
            out[key.toString()] = value.toString()
        }
        return out
    }

    private fun parseStringList(raw: Any?): List<String> {
        val list = raw as? List<*> ?: return emptyList()
        return list.mapNotNull { it?.toString()?.trim()?.takeIf { item -> item.isNotEmpty() } }
    }

    private fun parseLongList(raw: Any?): List<Long> {
        val list = raw as? List<*> ?: return emptyList()
        return list.mapNotNull { entry ->
            when (entry) {
                is Number -> entry.toLong()
                is String -> entry.trim().toLongOrNull()
                else -> null
            }
        }
    }

    private fun parseBinds(raw: Any?): List<BindMount> {
        val list = raw as? List<*> ?: return emptyList()
        return list.mapNotNull { item ->
            val map = item as? Map<*, *> ?: return@mapNotNull null
            val host = map["host"]?.toString().orEmpty()
            val guest = map["guest"]?.toString().orEmpty()
            if (host.isBlank() || guest.isBlank()) return@mapNotNull null
            BindMount(host, guest, map["readOnly"] == true)
        }
    }

    private fun commandBinds(args: Map<*, *>): List<BindMount> {
        val rootfs = File(requiredString(args, "rootfsDir"))
        val mountRoot = File(rootfs, "mounts")
        require(mountRoot.canonicalPath.startsWith(rootfs.canonicalPath + "/"))
        mountRoot.mkdirs()
        // E-M07: drop external mounts aliasing a zone root or the rootfs
        // before placeholders/guards/binds are built from the list.
        val zoneBinds = parseBinds(args["binds"]).filterNot {
            it.guest.startsWith("/mounts/")
        }
        val safeExternalMounts = filterExternalMounts(
            externalMounts,
            zoneBinds.map { it.host } + rootfs.absolutePath,
        )
        if (safeExternalMounts.size != externalMounts.size) {
            android.util.Log.w(
                "KelivoWorkspace",
                "dropping external mounts overlapping protected roots",
            )
        }
        val names = safeExternalMounts.map { it.guest.substringAfterLast('/') }.toSet()
        // E-m33: only delete placeholders the app itself created
        // (tracked in placeholderNames); a guest-created empty dir
        // under /mounts is the guest's, not ours to remove.
        synchronized(placeholderLock) {
            mountRoot.listFiles()?.filter {
                it.name !in names && it.name in placeholderNames &&
                    it.isDirectory && it.list()?.isEmpty() == true
            }?.forEach {
                if (it.delete()) placeholderNames.remove(it.name)
            }
            for (mount in safeExternalMounts) {
                val name = mount.guest.substringAfterLast('/')
                val target = File(mountRoot, name)
                require(target.canonicalFile.parentFile == mountRoot.canonicalFile)
                if (!target.exists()) {
                    target.mkdirs()
                    placeholderNames.add(name)
                }
            }
        }
        // E-m16: surface guard-install failure in the log with the
        // exec continuing (best-effort guard, not a sandbox boundary);
        // the failure is no longer silent.
        if (!MountWriteGuards.install(rootfs, safeExternalMounts)) {
            android.util.Log.w(
                "KelivoWorkspace",
                "mount write guards not fully installed for ${rootfs.absolutePath}",
            )
        }
        return zoneBinds + safeExternalMounts
    }
}
