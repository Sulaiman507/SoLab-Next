package zhou.solab.tools

import jadx.api.JadxArgs
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.File
import java.util.concurrent.CancellationException
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/**
 * 审计 C-2/F2：取消检查点——jadx / APKEditor 长任务收到停止信号时，
 * 必须抛 CancellationException（由通道层转成 TASK_CANCELLED），
 * 而不是被 runCatching 吞掉、转成 JADX_FAILED / APKEDITOR_FAILED
 * 普通失败，或（逐 dex 降级路径）默默继续下一个 dex。
 *
 * 每个单测都先 reset() 再（按需）cancel()：TaskCancel 是代际令牌，
 * 不复位会把取消标记带到下一个单测（同一 JVM 内代际共享）。
 *
 * 覆盖边界（诚实说明）：本文件只证明“调用前已取消”的情形——入口检查点
 * 与逐 dex 循环顶检查点。中途重抛（外层 getOrElse、直接路径 getOrElse、
 * 日志回调里的检查）无法用“调用前取消”确定性触发（入口检查先抛），
 * 以仔细读代码验证；循环单测证明的正是同一重抛写法在运行时的行为。
 * 另：merge 路径没有中途取消单测——ApkBundle.loadApkDirectory 在空目录
 * 上先抛 FileNotFoundException，测不到第二条日志回调，属库行为，
 * 不为此写依赖未验证库行为的单测。
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE)
class TaskCancelCheckpointsTest {
    private lateinit var dir: File

    @Before
    fun setUp() {
        // 新代际：清掉上一单测可能留下的取消标记。
        TaskCancel.reset()
        dir = kotlin.io.path.createTempDirectory("task-cancel-test").toFile()
    }

    @After
    fun tearDown() {
        // 推进代际：本单测的取消标记不带到下一单测。
        TaskCancel.reset()
        dir.deleteRecursively()
    }

    @Test
    fun jadxHandleThrowsOnCancelInsteadOfFailedJson() {
        TaskCancel.cancel()
        val context = RuntimeEnvironment.getApplication()
        val missing = File(dir, "missing.apk")
        assertThrows(CancellationException::class.java) {
            SolabJadxTool.handle(
                context,
                JSONObject().put("path", missing.absolutePath).put("action", "list"),
            )
        }
        // 旧实现：入口无检查，resolveInputFile 返回 FILE_NOT_FOUND 错误 JSON，
        // 不抛异常——本单测在旧代码上失败。
    }

    @Test
    fun apkEditorHandleThrowsOnCancelInsteadOfFailedJson() {
        TaskCancel.cancel()
        val context = RuntimeEnvironment.getApplication()
        val missing = File(dir, "missing.apk")
        assertThrows(CancellationException::class.java) {
            SolabApkEditorTool.handle(
                context,
                JSONObject().put("path", missing.absolutePath).put("action", "decode"),
            )
        }
        // 旧实现：入口无检查，直接返回 FILE_NOT_FOUND 错误 JSON，不抛异常。
    }

    @Test
    fun decompileClassFromDexesStopsAtFirstDexOnCancel() {
        // 两个 dex 条目都是垃圾字节：若循环继续跑，load 失败会被吞掉、
        // 返回 null；若循环在第一个 dex 前停下，则抛取消异常。
        // 垃圾字节永远不会被加载（循环顶检查先抛），所以本单测不依赖
        // jadx 对坏 dex 的具体报错。
        val apk = File(dir, "two-dex.apk")
        ZipOutputStream(apk.outputStream()).use { zip ->
            zip.putNextEntry(ZipEntry("classes.dex"))
            zip.write("not a real dex".toByteArray())
            zip.closeEntry()
            zip.putNextEntry(ZipEntry("classes2.dex"))
            zip.write("not a real dex either".toByteArray())
            zip.closeEntry()
        }
        val appCache = File(dir, "app-cache").apply { mkdirs() }
        TaskCancel.cancel()
        assertThrows(CancellationException::class.java) {
            SolabJadxTool.decompileClassFromDexes(apk, appCache, "com.example.Missing")
        }
        // 旧实现：无循环顶检查，两个 dex 的 load 失败都被 getOrNull 吞掉、
        // 循环跑完返回 null——本单测在旧代码上失败。
    }

    @Test
    fun decompileClassThrowsOnCancelAtStart() {
        TaskCancel.cancel()
        assertThrows(CancellationException::class.java) {
            SolabJadxTool.decompileClass(JadxArgs(), "com.example.Missing")
        }
        // 旧实现：无起始检查，直接进 jadx.load()（空输入抛 jadx 异常或
        // 返回 CLASS_NOT_FOUND），不抛取消异常。
    }

    @Test
    fun noCancelStillReturnsErrorJsonForInvalidInput() {
        val context = RuntimeEnvironment.getApplication()
        val missing = File(dir, "missing.apk")
        val jadxResult = SolabJadxTool.handle(
            context,
            JSONObject().put("path", missing.absolutePath).put("action", "list"),
        )
        assertFalse(jadxResult.getBoolean("ok"))
        assertEquals("FILE_NOT_FOUND", jadxResult.getJSONObject("error").optString("code"))

        val editorResult = SolabApkEditorTool.handle(
            context,
            JSONObject().put("path", missing.absolutePath).put("action", "decode"),
        )
        assertFalse(editorResult.getBoolean("ok"))
        assertEquals("FILE_NOT_FOUND", editorResult.getJSONObject("error").optString("code"))
    }
}
