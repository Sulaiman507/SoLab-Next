package zhou.solab.engine

import org.json.JSONObject
import java.io.File

internal fun EngineRuntime.flutterBlutter(args: JSONObject): JSONObject = guarded {
    // U1: bind the Blutter store root from the Dart-resolved workspace root
    // for THIS call (args["blutterWorkDir"]), not the mutable engine workDir.
    // The engine workDir is a single process-wide variable: if the previous
    // call left it pointing at another scope's root, binding from it would
    // resolve that scope's jobs. Dart sends the resolved root on every
    // blutter call (_handleSoAnalyze / _handleClassOutline); fall back to
    // the engine workDir only for callers that do not send one.
    val callWorkDir = args.optString("blutterWorkDir").takeIf { it.isNotBlank() }?.let { raw ->
        runCatching { WorkDirectory(context, null, File(raw).canonicalPath) }.getOrNull()
    } ?: workDir
    blutter.handle(args, callWorkDir)
}

/**
 * D20：Blutter job 列举（供 so_analyze(action=handles) 做句柄映射）。
 * 先绑 Blutter 根（与 handle 入口一致），否则工作目录下列不到东西。
 * U1：列举结果由 BlutterResultStore.listJobs 按当前 owner scope 过滤。
 */
internal fun EngineRuntime.blutterJobs(): JSONObject = guarded {
    blutter.bindRoot(workDir)
    blutter.listJobs()
}
