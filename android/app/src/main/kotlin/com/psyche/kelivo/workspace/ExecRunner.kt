package com.psyche.kelivo.workspace

import android.util.Log
import java.io.File
import java.io.InputStream
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

data class ExecRequest(
    val runId: String,
    val nativeLibDir: File,
    val rootfsDir: File,
    val tmpDir: File,
    val binds: List<BindMount>,
    val cwd: String,
    val command: String,
    val env: Map<String, String>,
    val timeoutMs: Long,
    val keepStdinOpen: Boolean = false,
    val prootArguments: List<String> = emptyList(),
    val shell: String? = null,
)

class ExecRunner(
    private val events: WorkspaceEvents,
) {
    private val runs = ConcurrentHashMap<String, Running>()

    fun start(request: ExecRequest) {
        cancel(request.runId)
        request.tmpDir.mkdirs()
        ProotCommand.stageTalloc(request.nativeLibDir, request.tmpDir)
        RootfsCertificates.ensureInstalled(request.rootfsDir)
        val launch = ProotCommand.build(
            nativeLibDir = request.nativeLibDir,
            rootfsDir = request.rootfsDir,
            tmpDir = request.tmpDir,
            binds = request.binds,
            cwd = request.cwd,
            command = request.command,
            env = request.env,
            extraArgs = request.prootArguments,
            shell = request.shell,
        )
        val builder = ProcessBuilder(launch.argv)
            .directory(launch.workingDirectory)
            .redirectErrorStream(false)
        builder.environment().putAll(launch.processEnv)
        val process = builder.start()
        if (!request.keepStdinOpen) try {
            process.outputStream.close()
        } catch (_: Exception) {
        }

        val running = Running(process)
        runs[request.runId] = running
        val startedAt = System.nanoTime()
        if (request.keepStdinOpen) events.emit(mapOf("type" to "started", "runId" to request.runId))

        val stdoutReader = Thread({ drain(process.inputStream, request.runId, "stdout") }, "ws-out-${request.runId}")
            .apply { isDaemon = true; start() }
        val stderrReader = Thread({ drain(process.errorStream, request.runId, "stderr") }, "ws-err-${request.runId}")
            .apply { isDaemon = true; start() }

        Thread({
            val finished = try {
                // E-m25: timeoutMs <= 0 means no timeout (consistent
                // with the keepStdinOpen branch), never "kill in 1ms".
                if (request.timeoutMs <= 0L) {
                    process.waitFor()
                    true
                } else {
                    process.waitFor(request.timeoutMs, TimeUnit.MILLISECONDS)
                }
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
                false
            }
            val cancelled = running.cancelled.get()
            val timedOut = !finished && !cancelled
            if (!finished || cancelled) {
                killProcessTree(process)
            }
            val exitCode = when {
                cancelled || timedOut -> -1
                else -> try {
                    process.exitValue()
                } catch (_: IllegalThreadStateException) {
                    killProcessTree(process)
                    -1
                }
            }
            val durationMs = TimeUnit.NANOSECONDS.toMillis(System.nanoTime() - startedAt)
            val payload = linkedMapOf<String, Any?>(
                "type" to "exit",
                "runId" to request.runId,
                "exitCode" to exitCode,
                "timedOut" to timedOut,
                "durationMs" to durationMs,
            )
            if (cancelled) {
                payload["cancelled"] = true
            }
            // Deliver the last protocol response before reporting process exit.
            stdoutReader.join(1500)
            stderrReader.join(1500)
            try { process.outputStream.close() } catch (_: Exception) {}
            events.emit(payload)
            runs.remove(request.runId, running)
        }, "ws-wait-${request.runId}").apply { isDaemon = true; start() }
    }

    fun writeStdin(runId: String, data: ByteArray) {
        val running = runs[runId] ?: error("process is not running")
        synchronized(running) {
            check(!running.cancelled.get()) { "process was cancelled" }
            running.process.outputStream.write(data)
            running.process.outputStream.flush()
        }
    }

    fun cancel(runId: String): Boolean {
        val running = runs[runId] ?: return false
        running.cancelled.set(true)
        killProcessTree(running.process)
        return true
    }

    fun cancelAll() {
        runs.keys.toList().forEach { cancel(it) }
    }

    private fun drain(stream: InputStream, runId: String, type: String) {
        val buffer = ByteArray(8192)
        try {
            stream.use { input ->
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    if (read == 0) continue
                    events.emit(
                        mapOf(
                            "type" to type,
                            "runId" to runId,
                            "data" to buffer.copyOf(read),
                        ),
                    )
                }
            }
        } catch (error: Exception) {
            Log.d(TAG, "drain $type ended: ${error.message}")
        }
    }

    private class Running(val process: Process) {
        val cancelled = AtomicBoolean(false)
    }

    private companion object {
        const val TAG = "WorkspaceExec"
    }
}

internal fun processPid(process: Process): Long? {
    try {
        val method = process.javaClass.methods.firstOrNull { it.name == "pid" && it.parameterCount == 0 }
        val value = method?.invoke(process) as? Number
        if (value != null && value.toLong() > 0L) return value.toLong()
    } catch (_: Exception) {
    }
    try {
        val field = process.javaClass.getDeclaredField("pid")
        field.isAccessible = true
        val value = (field.get(process) as? Number)?.toLong()
        if (value != null && value > 0L) return value
    } catch (_: Exception) {
    }
    return Regex("pid[= ](\\d+)").find(process.toString())?.groupValues?.get(1)?.toLongOrNull()
}

// E-m26: SIGTERM first with a grace period, then SIGKILL the snapshot
// plus a re-scan for children forked during grace (asymmetric with the
// PTY path before). The grace wait runs on a daemon thread because
// cancel() is called from the platform thread.
internal fun killProcessTree(process: Process, graceMs: Long = 1500L) {
    val pid = processPid(process)
    if (pid == null) {
        try {
            process.destroy()
        } catch (_: Exception) {
        }
        Thread({
            try {
                Thread.sleep(graceMs.coerceAtLeast(0L))
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
            }
            try {
                process.destroyForcibly()
            } catch (_: Exception) {
            }
        }, "ws-kill-grace").apply { isDaemon = true; start() }
        return
    }
    val targets = mutableListOf<Long>()
    collectDescendants(pid, targets)
    targets += pid
    targets.forEach { target ->
        try {
            android.os.Process.sendSignal(target.toInt(), 15)
        } catch (_: Exception) {
        }
    }
    Thread({
        val deadline = System.nanoTime() +
            TimeUnit.MILLISECONDS.toNanos(graceMs.coerceAtLeast(0L))
        while (targets.any { isProcessAlive(it) }) {
            if (System.nanoTime() >= deadline) break
            try {
                Thread.sleep(100)
            } catch (_: InterruptedException) {
                Thread.currentThread().interrupt()
                break
            }
        }
        targets.forEach { target ->
            try {
                android.os.Process.sendSignal(target.toInt(), 9)
            } catch (_: Exception) {
            }
        }
        if (isProcessAlive(pid)) killDescendants(pid, 9)
        try {
            process.destroyForcibly()
        } catch (_: Exception) {
        }
    }, "ws-kill-grace-$pid").apply { isDaemon = true; start() }
}

// E-m24: a zombie still has a /proc entry; treat Z/X state as dead so
// grace loops do not burn the full timeout on an unreaped child.
internal fun isProcessAlive(pid: Long): Boolean {
    if (pid <= 0L) return false
    return try {
        val text = File("/proc/$pid/stat").readText()
        val close = text.lastIndexOf(')')
        if (close < 0) return File("/proc/$pid").isDirectory
        val state = text.substring(close + 1).trim().split(Regex("\\s+"))
            .firstOrNull()
        state != null && state != "Z" && state != "X" && state != "x"
    } catch (_: Exception) {
        false
    }
}

// E-m23: /proc/<pid>/stat field 22 (starttime). After comm, fields are
// 3.. so starttime is index 19 of the post-comm split.
internal fun processStartTime(pid: Long): Long? {
    if (pid <= 0L) return null
    return try {
        val text = File("/proc/$pid/stat").readText()
        val close = text.lastIndexOf(')')
        if (close < 0) return null
        text.substring(close + 1).trim().split(Regex("\\s+"))
            .getOrNull(19)?.toLongOrNull()
    } catch (_: Exception) {
        null
    }
}

private fun childrenOf(pid: Long): List<Long> {
    val children = mutableListOf<Long>()
    val proc = File("/proc")
    if (!proc.isDirectory) return children
    proc.listFiles()?.forEach { dir ->
        val child = dir.name.toLongOrNull() ?: return@forEach
        try {
            val stat = File(dir, "stat")
            if (!stat.isFile) return@forEach
            val text = stat.readText()
            val close = text.lastIndexOf(')')
            if (close < 0) return@forEach
            val fields = text.substring(close + 1).trim().split(Regex("\\s+"))
            // /proc/pid/stat: after comm, field 2 is state, field 3 is ppid
            val ppid = fields.getOrNull(1)?.toLongOrNull() ?: return@forEach
            if (ppid == pid) children += child
        } catch (_: Exception) {
        }
    }
    return children
}

// 以后序收集整棵树：先子孙、后父进程，与旧 killDescendants 的发信号顺序一致。
private fun collectDescendants(pid: Long, out: MutableList<Long>) {
    childrenOf(pid).forEach { child ->
        collectDescendants(child, out)
        out += child
    }
}

private fun killDescendants(pid: Long, signal: Int) {
    val targets = mutableListOf<Long>()
    collectDescendants(pid, targets)
    targets += pid
    targets.forEach { target ->
        try {
            android.os.Process.sendSignal(target.toInt(), signal)
        } catch (_: Exception) {
        }
    }
}

// PTY 子进程由 JNI fork，没有 Process 对象，只能按 pid 杀树：
// 先 SIGTERM，宽限期内退完则不再 SIGKILL；否则按快照 SIGKILL 整棵树
// （快照是关键：TERM 杀死 leader 后，忽略 TERM 的子进程会改挂到 init，
// 届时再从 leader 遍历 /proc 已找不到它）。
internal fun killProcessTreeByPid(
    pid: Long,
    graceMs: Long = 1500L,
    expectedStartTime: Long? = null,
) {
    if (pid <= 0L) return
    // E-m23: pid-reuse guard — if the leader's start time no longer
    // matches the captured one, this pid is a different process now.
    if (expectedStartTime != null &&
        processStartTime(pid) != expectedStartTime
    ) {
        return
    }
    val targets = mutableListOf<Long>()
    collectDescendants(pid, targets)
    if (targets.isEmpty() && !isProcessAlive(pid)) return
    targets += pid
    targets.forEach { target ->
        try {
            android.os.Process.sendSignal(target.toInt(), 15)
        } catch (_: Exception) {
        }
    }
    val deadline = System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(graceMs.coerceAtLeast(0L))
    while (targets.any { isProcessAlive(it) }) {
        if (System.nanoTime() >= deadline) break
        try {
            Thread.sleep(100)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
            break
        }
    }
    targets.forEach { target ->
        try {
            android.os.Process.sendSignal(target.toInt(), 9)
        } catch (_: Exception) {
        }
    }
    // 宽限期内新产生的子进程不在快照中，若 leader 仍在再补一次 SIGKILL。
    if (isProcessAlive(pid) &&
        (expectedStartTime == null ||
            processStartTime(pid) == expectedStartTime)
    ) {
        killDescendants(pid, 9)
    }
}
