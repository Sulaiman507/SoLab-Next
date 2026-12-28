package com.psyche.kelivo.workspace

import android.os.ParcelFileDescriptor
import android.system.Os
import android.util.Log
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

class PtySessions(
    private val events: WorkspaceEvents,
) {
    private val sessions = ConcurrentHashMap<String, PtySession>()

    fun open(
        sessionId: String,
        nativeLibDir: File,
        rootfsDir: File,
        tmpDir: File,
        binds: List<BindMount>,
        cwd: String,
        env: Map<String, String>,
        cols: Int,
        rows: Int,
        prootArguments: List<String> = emptyList(),
        shell: String? = null,
    ): Int {
        close(sessionId)
        tmpDir.mkdirs()
        ProotCommand.stageTalloc(nativeLibDir, tmpDir)
        RootfsCertificates.ensureInstalled(rootfsDir)
        val launch = ProotCommand.build(
            nativeLibDir = nativeLibDir,
            rootfsDir = rootfsDir,
            tmpDir = tmpDir,
            binds = binds,
            cwd = cwd,
            command = null,
            env = env,
            extraArgs = prootArguments,
            shell = shell,
        )
        val session = PtySession(sessionId, events)
        val pid = session.start(launch, rows = rows, cols = cols)
        sessions[sessionId] = session
        return pid
    }

    fun write(sessionId: String, data: ByteArray) {
        sessions[sessionId]?.write(data)
    }

    fun resize(sessionId: String, cols: Int, rows: Int) {
        sessions[sessionId]?.resize(rows = rows, cols = cols)
    }

    fun close(sessionId: String) {
        sessions.remove(sessionId)?.close()
    }

    fun closeAll() {
        sessions.keys.toList().forEach { close(it) }
    }
}

class PtySession(
    private val sessionId: String,
    private val events: WorkspaceEvents,
) {
    private var masterFd: Int = -1
    private var masterPfd: ParcelFileDescriptor? = null
    private var pid: Int = -1
    private var pidStartTime: Long? = null
    private val closed = AtomicBoolean(false)

    fun start(launch: ProotLaunch, rows: Int, cols: Int): Int {
        val pidOut = IntArray(1)
        val hostEnv = launch.processEnv.map { "${it.key}=${it.value}" }.toTypedArray()
        val args = launch.argv.drop(1).toTypedArray()
        // E-m36: clamp before the native unsigned-short cast.
        val fd = PtyJni.createSubprocess(
            launch.argv.first(),
            launch.workingDirectory.absolutePath,
            args,
            hostEnv,
            pidOut,
            rows.coerceIn(1, 1000),
            cols.coerceIn(1, 1000),
        )
        if (fd < 0) {
            throw IllegalStateException("failed to open workspace PTY")
        }
        masterFd = fd
        masterPfd = ParcelFileDescriptor.fromFd(fd)
        pid = pidOut[0]
        pidStartTime = processStartTime(pid.toLong())
        Thread({ readLoop() }, "ws-pty-$sessionId").apply { isDaemon = true; start() }
        return pid
    }

    fun write(data: ByteArray) {
        val descriptor = masterPfd?.fileDescriptor ?: return
        if (data.isEmpty()) return
        var offset = 0
        while (offset < data.size) {
            val written = Os.write(descriptor, data, offset, data.size - offset)
            if (written <= 0) break
            offset += written
        }
    }

    fun resize(rows: Int, cols: Int) {
        val fd = masterFd
        if (fd < 0) return
        PtyJni.setPtyWindowSize(fd, rows.coerceIn(1, 1000), cols.coerceIn(1, 1000))
    }

    fun close() {
        if (!closed.compareAndSet(false, true)) return
        val fd = masterFd
        masterFd = -1
        val childPid = pid
        try {
            masterPfd?.close()
        } catch (_: Exception) {
        }
        masterPfd = null
        if (fd >= 0) {
            try {
                PtyJni.close(fd)
            } catch (_: Exception) {
            }
        }
        // 只关 master fd 不会杀死忽略 SIGHUP 的子进程（nohup/服务端），
        // proot 与 guest 会永久泄漏并继续持有 pacman/dpkg 锁：
        // 先 SIGTERM 整棵树，宽限后 SIGKILL（见 killProcessTreeByPid）。
        // 宽限等待放在守护线程里，close() 本身不阻塞调用线程
        // （ptyClose 走方法通道，在主线程上）。
        if (childPid > 0 && isProcessAlive(childPid.toLong())) {
            val startTime = pidStartTime
            Thread(
                { killProcessTreeByPid(childPid.toLong(), KILL_GRACE_MS, startTime) },
                "ws-pty-kill-$sessionId",
            )
                .apply { isDaemon = true; start() }
        }
    }

    private fun readLoop() {
        val buffer = ByteArray(4096)
        try {
            while (!closed.get()) {
                val descriptor = masterPfd?.fileDescriptor ?: break
                val read = try {
                    Os.read(descriptor, buffer, 0, buffer.size)
                } catch (error: Exception) {
                    Log.d(TAG, "pty read ended: ${error.message}")
                    break
                }
                if (read <= 0) break
                events.emit(
                    mapOf(
                        "type" to "pty",
                        "sessionId" to sessionId,
                        "data" to buffer.copyOf(read),
                    ),
                )
            }
        } finally {
            val exitCode = if (pid > 0) waitForBounded(pid) else -1
            close()
            events.emit(
                mapOf(
                    "type" to "ptyExit",
                    "sessionId" to sessionId,
                    "exitCode" to exitCode,
                ),
            )
        }
    }

    // PtyJni.waitFor 没有超时：放到守护线程里限时 join，
    // 忽略所有信号的子进程也不能让 ptyExit 永远发不出去。
    // 超时后返回 -1；残留的等待线程是守护线程，随子进程死亡自行结束。
    private fun waitForBounded(childPid: Int, timeoutMs: Long = WAIT_TIMEOUT_MS): Int {
        val result = AtomicInteger(-1)
        val waiter = Thread({
            result.set(
                try {
                    PtyJni.waitFor(childPid)
                } catch (_: Exception) {
                    -1
                },
            )
        }, "ws-pty-wait-$sessionId").apply { isDaemon = true; start() }
        try {
            waiter.join(timeoutMs)
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
        }
        return result.get()
    }

    private companion object {
        const val TAG = "WorkspacePty"
        const val KILL_GRACE_MS = 1500L
        const val WAIT_TIMEOUT_MS = 5000L
    }
}
