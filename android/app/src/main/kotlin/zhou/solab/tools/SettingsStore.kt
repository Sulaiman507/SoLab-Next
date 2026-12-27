package zhou.solab.tools

import android.content.Context
import android.net.Uri

class SettingsStore(context: Context) {
    private val prefs = context.getSharedPreferences("solab_so_engine", Context.MODE_PRIVATE)

    init {
        // A-M2: the accessToken / apkMcpToken / aiApiKey properties were dead
        // (no reader anywhere; snapshot and applyPatch had no callers) and
        // are removed. Scrub any legacy plaintext values left on disk by
        // older installs. commit() so the removal is durable immediately;
        // this only runs while a legacy key is still present.
        if (LEGACY_SECRET_KEYS.any { prefs.contains(it) }) {
            val editor = prefs.edit()
            LEGACY_SECRET_KEYS.forEach { editor.remove(it) }
            editor.commit()
        }
        if (!prefs.getBoolean("apkAutoProbeDefaultMigrated", false)) {
            prefs.edit()
                .putBoolean("apkMcpAutoProbe", false)
                .putBoolean("apkAutoProbeDefaultMigrated", true)
                .apply()
        }
    }

    var treeUri: Uri?
        get() = prefs.getString("treeUri", null)?.let(Uri::parse)
        set(value) = prefs.edit().putString("treeUri", value?.toString()).apply()

    /** True when the user explicitly accepted the "start service without a work directory"
     *  option from the no-work-directory prompt. When true the MCP server is allowed to start
     *  even though [treeUri] is null. The server and most meta/system tools keep working;
     *  only SO scanning or open-by-path operations will return `SO_NOT_FOUND / WORK_DIRECTORY_NOT_SELECTED`
     *  until the user actually picks a directory with the SAF tree picker. (The engine is fully SAF-based,
     *  so `/storage/emulated/0/MT2/mcp` is shown only as a human-readable suggestion — [defaultWorkDirPath]
     *  cannot be used as a real filesystem fallback without `MANAGE_EXTERNAL_STORAGE`.) Cleared whenever a
     *  real SAF tree is picked or the service is stopped. */
    var useDefaultWorkDir: Boolean
        get() = prefs.getBoolean("useDefaultWorkDir", false)
        set(value) = prefs.edit().putBoolean("useDefaultWorkDir", value).apply()

    /** Human-readable hint path shown when no SAF tree has been picked. Use as the suggested
     *  default workspace location so the app always has a sensible default even before the user
     *  opens the directory picker. The actual read still goes through SAF after the user grants it. */
    var defaultWorkDirPath: String
        get() = prefs.getString("defaultWorkDirPath", "/storage/emulated/0/MT2/mcp") ?: "/storage/emulated/0/MT2/mcp"
        set(value) = prefs.edit().putString("defaultWorkDirPath", value).apply()

    var port: Int
        get() = prefs.getInt("port", 8000)
        set(value) = prefs.edit().putInt("port", value.coerceIn(1024, 65535)).apply()

    var bindHost: String
        // B21：默认只绑回环。0.0.0.0 + 默认关闭认证 = 局域网内任何设备都能调用 MCP 工具。
        // 只影响「从未保存过 bindHost」的新安装；已保存过的值不变，用户要局域网访问时显式切到 0.0.0.0。
        get() = prefs.getString("bindHost", "127.0.0.1") ?: "127.0.0.1"
        set(value) = prefs.edit().putString("bindHost", if (value == "127.0.0.1") "127.0.0.1" else "0.0.0.0").apply()

    var authEnabled: Boolean
        get() = prefs.getBoolean("authEnabled", false)
        set(value) = prefs.edit().putBoolean("authEnabled", value).apply()

    var floatingEnabled: Boolean
        get() = prefs.getBoolean("floatingEnabled", false)
        set(value) = prefs.edit().putBoolean("floatingEnabled", value).apply()

    var wakeLockEnabled: Boolean
        get() = prefs.getBoolean("wakeLockEnabled", true)
        set(value) = prefs.edit().putBoolean("wakeLockEnabled", value).apply()

    var language: String
        get() = prefs.getString("language", "system") ?: "system"
        set(value) = prefs.edit().putString("language", value).apply()

    var themeMode: String
        get() = prefs.getString("themeMode", "system") ?: "system"
        set(value) = prefs.edit().putString("themeMode", if (value in setOf("system", "light", "dark")) value else "system").apply()

    /** Accent color preset for the whole UI. */
    var accentColor: String
        get() = prefs.getString("accentColor", "teal") ?: "teal"
        set(value) = prefs.edit().putString(
            "accentColor",
            if (value in setOf("blue", "teal", "indigo", "purple", "green", "orange", "red", "mono")) value else "teal",
        ).apply()

    /** true = pure black OLED dark background; false = elevated dark gray. */
    var pureBlackDark: Boolean
        get() = prefs.getBoolean("pureBlackDark", true)
        set(value) = prefs.edit().putBoolean("pureBlackDark", value).apply()

    /** compact | comfortable | spacious */
    var uiDensity: String
        get() = prefs.getString("uiDensity", "comfortable") ?: "comfortable"
        set(value) = prefs.edit().putString(
            "uiDensity",
            if (value in setOf("compact", "comfortable", "spacious")) value else "comfortable",
        ).apply()

    /** small | medium | large | xlarge for corner radii */
    var cornerStyle: String
        get() = prefs.getString("cornerStyle", "medium") ?: "medium"
        set(value) = prefs.edit().putString(
            "cornerStyle",
            if (value in setOf("small", "medium", "large", "xlarge")) value else "medium",
        ).apply()

    /** system | reduced | full — full keeps standard UI motion; reduced softens; system follows OS. */
    var motionMode: String
        get() = prefs.getString("motionMode", "system") ?: "system"
        set(value) = prefs.edit().putString(
            "motionMode",
            if (value in setOf("system", "reduced", "full")) value else "system",
        ).apply()

    /** Show advanced client-config / tool-catalog blocks on the home tab. */
    var showAdvancedHome: Boolean
        get() = prefs.getBoolean("showAdvancedHome", false)
        set(value) = prefs.edit().putBoolean("showAdvancedHome", value).apply()

    /** FieldRefs A/B 开关（蓝图 v2.1 P0-1「查询优先、索引可选」）：
     *  true = 方案 A：analyze 后惰性预建全量字段引用 SQLite 索引（默认，现状）；
     *  false = 方案 B：不构建不查询索引，field_xref 直接走全量扫描回退。
     *  进程内同步由 [zhou.solab.engine.FieldRefsIndexStore.indexEnabled] 承担。 */
    var fieldRefsIndexEnabled: Boolean
        get() = prefs.getBoolean("fieldRefsIndexEnabled", true)
        set(value) = prefs.edit().putBoolean("fieldRefsIndexEnabled", value).apply()

    /** FieldRefs 模式（自适应三态，2026-09-02）：
     *  auto = 自适应（默认）：冷启动即扫描开工，同一 APK 出现重复字段查询
     *    时后台自动建索引，建好后自动切索引查询——无需用户手动区分；
     *  on  = 始终预建索引（原方案 A）；
     *  off = 始终扫描（原方案 B）。
     *  旧 fieldRefsIndexEnabled 值迁移：true→on，false→off；mode 优先。 */
    var fieldRefsIndexMode: String
        get() {
            val mode = prefs.getString("fieldRefsIndexMode", "")
            if (mode != null && mode in setOf("auto", "on", "off")) return mode
            // 迁移：无 mode 时按旧 enabled 键推导（true→on，false→off），默认 auto。
            return if (prefs.contains("fieldRefsIndexEnabled")) {
                if (prefs.getBoolean("fieldRefsIndexEnabled", true)) "on" else "off"
            } else {
                "auto"
            }
        }
        set(value) {
            val normalized = if (value in setOf("auto", "on", "off")) value else "auto"
            prefs.edit().putString("fieldRefsIndexMode", normalized).apply()
        }

    /** Use high-contrast labels and stronger separators. */
    var highContrast: Boolean
        get() = prefs.getBoolean("highContrast", false)
        set(value) = prefs.edit().putBoolean("highContrast", value).apply()

    /** Optional larger type scale multiplier: normal | large | xlarge */
    var textScale: String
        get() = prefs.getString("textScale", "normal") ?: "normal"
        set(value) = prefs.edit().putString(
            "textScale",
            if (value in setOf("normal", "large", "xlarge")) value else "normal",
        ).apply()

    var predictiveBackEnabled: Boolean
        get() = prefs.getBoolean("predictiveBackEnabled", true)
        set(value) = prefs.edit().putBoolean("predictiveBackEnabled", value).apply()

    var autoStartGuideAcknowledged: Boolean
        get() = prefs.getBoolean("autoStartGuideAcknowledged", false)
        set(value) = prefs.edit().putBoolean("autoStartGuideAcknowledged", value).apply()

    var externalProbeUrl: String
        get() = prefs.getString("externalProbeUrl", "") ?: ""
        set(value) = prefs.edit().putString("externalProbeUrl", value).apply()

    var disclaimerAccepted: Boolean
        get() = prefs.getBoolean("disclaimerAccepted", false)
        set(value) = prefs.edit().putBoolean("disclaimerAccepted", value).apply()

    var indexCacheEnabled: Boolean
        get() = prefs.getBoolean("indexCacheEnabled", true)
        set(value) = prefs.edit().putBoolean("indexCacheEnabled", value).apply()

    /** 语义索引是否跳过数据性/生成代码子树（B2-3，**默认关闭＝保持现状**）。
     *
     *  打开后，asm/ 下路径命中 NOISY_LIBRARY_PATH 词表（highlighter/languages、
     *  intl/messages、l10n、generated）的文件**整文件不建语义行**——这些子树是
     *  词表/文案堆积处，索引体积与构建耗时的大头，业务定位收益极低。
     *  进程内同步由 [zhou.solab.engine.BlutterSearchIndex.skipNoisySubtrees] 承担
     *  （每次 blutter 工具调用时回读）；开关状态记入索引 meta，改了开关会让旧索引
     *  判定为未就绪并触发重建，不会出现"改了开关但读到旧索引"。
     *  注：开启后这些文件的原文仍可用 search scope=asm fullScan=true 全量扫描检索。 */
    var semanticIndexSkipNoisyPaths: Boolean
        get() = prefs.getBoolean("semanticIndexSkipNoisyPaths", false)
        set(value) = prefs.edit().putBoolean("semanticIndexSkipNoisyPaths", value).apply()

    var parseMetadataInList: Boolean
        get() = prefs.getBoolean("parseMetadataInList", true)
        set(value) = prefs.edit().putBoolean("parseMetadataInList", value).apply()

    var defaultLimit: Int
        get() = prefs.getInt("defaultLimit", 80)
        set(value) = prefs.edit().putInt("defaultLimit", value.coerceIn(10, 500)).apply()

    var stringLimit: Int
        get() = prefs.getInt("stringLimit", 120)
        set(value) = prefs.edit().putInt("stringLimit", value.coerceIn(10, 1000)).apply()

    var disasmLimit: Int
        get() = prefs.getInt("disasmLimit", 240)
        set(value) = prefs.edit().putInt("disasmLimit", value.coerceIn(20, 5000)).apply()

    var disasmMaxBytes: Int
        get() = prefs.getInt("disasmMaxBytes", 4096)
        set(value) = prefs.edit().putInt("disasmMaxBytes", value.coerceIn(256, 65536)).apply()

    /** Active native disassembly/assembly backend.
     *  - "rizin": Rizin librz_* backend, statically linked into librz_native.so (sole backend).
     *  Capstone/Keystone have been fully removed; Rizin is the only disassembly/assembly engine.
     *  The selection is applied through NativeEngine.select() at server start. */
    var nativeBackend: String
        get() = prefs.getString("nativeBackend", "rizin") ?: "rizin"
        set(value) = prefs.edit().putString("nativeBackend", "rizin").apply()

    /** Emulation readiness flag for the Unidbg integration. When true, the emulate_call
     *  tool can load and execute exported functions of the SO under Unidbg to verify
     *  patch semantics. UnidbgEmulator.available() is checked at runtime so the flag
     *  is safe to leave on even if the device cannot emulate. */
    var emulationEnabled: Boolean
        get() = prefs.getBoolean("emulationEnabled", true)
        set(value) = prefs.edit().putBoolean("emulationEnabled", value).apply()

    /** Hard cap on the textual size of a single tool result (characters). 0 disables it.
     *  When set, McpHttpServer truncates the JSON payload text past this limit and appends
     *  a "[truncated]" marker — bounding the LLM context cost of chatty tools
     *  (read_disasm, list, search) without losing the ability to page via cursors. */
    var toolResultMaxChars: Int
        get() = prefs.getInt("toolResultMaxChars", 0)
        set(value) = prefs.edit().putInt("toolResultMaxChars", value.coerceIn(0, 1_000_000)).apply()

    /** When true, a failed disassembly falls back to .byte pseudo-instructions so the
     *  disasm window always returns something readable. When false, an engine failure
     *  yields an empty text window (useful for detecting backend regressions). */
    var disasmPseudoFallback: Boolean
        get() = prefs.getBoolean("disasmPseudoFallback", true)
        set(value) = prefs.edit().putBoolean("disasmPseudoFallback", value).apply()

    var hexdumpMaxBytes: Int
        get() = prefs.getInt("hexdumpMaxBytes", 512)
        set(value) = prefs.edit().putInt("hexdumpMaxBytes", value.coerceIn(16, 4096)).apply()

    var maxRequestKb: Int
        get() = prefs.getInt("maxRequestKb", 1024)
        set(value) = prefs.edit().putInt("maxRequestKb", value.coerceIn(64, 16384)).apply()

    var outputConflictStrategy: String
        get() = prefs.getString("outputConflictStrategy", "rename") ?: "rename"
        set(value) = prefs.edit().putString("outputConflictStrategy", if (value == "overwrite") "overwrite" else "rename").apply()

    var writePatchReport: Boolean
        get() = prefs.getBoolean("writePatchReport", true)
        set(value) = prefs.edit().putBoolean("writePatchReport", value).apply()

    var editStrictValidation: Boolean
        get() = prefs.getBoolean("editStrictValidation", true)
        set(value) = prefs.edit().putBoolean("editStrictValidation", value).apply()

    var editCheckDeep: Boolean
        get() = prefs.getBoolean("editCheckDeep", true)
        set(value) = prefs.edit().putBoolean("editCheckDeep", value).apply()

    var buildCopyToWorkDir: Boolean
        get() = prefs.getBoolean("buildCopyToWorkDir", true)
        set(value) = prefs.edit().putBoolean("buildCopyToWorkDir", value).apply()

    var maxPatchBytes: Int
        get() = prefs.getInt("maxPatchBytes", 4096)
        set(value) = prefs.edit().putInt("maxPatchBytes", value.coerceIn(1, 65536)).apply()

    var maxBuildOutputs: Int
        get() = prefs.getInt("maxBuildOutputs", 200)
        set(value) = prefs.edit().putInt("maxBuildOutputs", value.coerceIn(10, 2000)).apply()

    var maxSnapshots: Int
        get() = prefs.getInt("maxSnapshots", 20)
        set(value) = prefs.edit().putInt("maxSnapshots", value.coerceIn(1, 100)).apply()

    var auditLogEnabled: Boolean
        get() = prefs.getBoolean("auditLogEnabled", true)
        set(value) = prefs.edit().putBoolean("auditLogEnabled", value).apply()

    var autoSnapshotBeforeEdit: Boolean
        get() = prefs.getBoolean("autoSnapshotBeforeEdit", false)
        set(value) = prefs.edit().putBoolean("autoSnapshotBeforeEdit", value).apply()

    var auditPersist: Boolean
        get() = prefs.getBoolean("auditPersist", true)
        set(value) = prefs.edit().putBoolean("auditPersist", value).apply()

    var maxCompareRanges: Int
        get() = prefs.getInt("maxCompareRanges", 500)
        set(value) = prefs.edit().putInt("maxCompareRanges", value.coerceIn(10, 5000)).apply()

    var defaultBuildVariants: Int
        get() = prefs.getInt("defaultBuildVariants", 8)
        set(value) = prefs.edit().putInt("defaultBuildVariants", value.coerceIn(1, 64)).apply()

    var maxAudits: Int
        get() = prefs.getInt("maxAudits", 100)
        set(value) = prefs.edit().putInt("maxAudits", value.coerceIn(10, 1000)).apply()

    var editAutoPersist: Boolean
        get() = prefs.getBoolean("editAutoPersist", false)
        set(value) = prefs.edit().putBoolean("editAutoPersist", value).apply()

    var defaultDisasmBytes: Int
        get() = prefs.getInt("defaultDisasmBytes", 256)
        set(value) = prefs.edit().putInt("defaultDisasmBytes", value.coerceIn(16, 16384)).apply()

    var includeCategoryInSchema: Boolean
        get() = prefs.getBoolean("includeCategoryInSchema", true)
        set(value) = prefs.edit().putBoolean("includeCategoryInSchema", value).apply()

    /** Lean tool exposure: when true, tools/list only advertises a compact core set plus the
     *  meta/discovery tools instead of the full 25-tool surface. The full per-tool schema is
     *  still available via meta_info (action=describe), dramatically reducing LLM
     *  context usage while keeping every capability reachable. */
    var leanTools: Boolean
        get() = prefs.getBoolean("leanTools", true)
        set(value) = prefs.edit().putBoolean("leanTools", value).apply()

    var logMaxLines: Int
        get() = prefs.getInt("logMaxLines", 180)
        set(value) = prefs.edit().putInt("logMaxLines", value.coerceIn(50, 2000)).apply()

    var collectToolStats: Boolean
        get() = prefs.getBoolean("collectToolStats", true)
        set(value) = prefs.edit().putBoolean("collectToolStats", value).apply()

    var toolStatsPersist: Boolean
        get() = prefs.getBoolean("toolStatsPersist", true)
        set(value) = prefs.edit().putBoolean("toolStatsPersist", value).apply()

    var adaptiveLeanTools: Boolean
        get() = prefs.getBoolean("adaptiveLeanTools", true)
        set(value) = prefs.edit().putBoolean("adaptiveLeanTools", value).apply()

    var maxConcurrentTools: Int
        get() = prefs.getInt("maxConcurrentTools", 1)
        set(value) = prefs.edit().putInt("maxConcurrentTools", value.coerceIn(1, 16)).apply()

    var requestTimeoutMs: Int
        get() = prefs.getInt("requestTimeoutMs", 30000)
        set(value) = prefs.edit().putInt("requestTimeoutMs", value.coerceIn(5000, 300000)).apply()

    /**
     * Per-tool rate limit expressed as max calls per minute. 0 disables
     * the limiter. When set, a sliding 60s window is enforced per tool
     * name in McpHttpServer.callTool; over-the-limit calls are rejected
     * with code RATE_LIMITED before any heavy work runs.
     */
    var toolCallRateLimitPerMin: Int
        get() = prefs.getInt("toolCallRateLimitPerMin", 0)
        set(value) = prefs.edit().putInt("toolCallRateLimitPerMin", value.coerceIn(0, 60000)).apply()

    /**
     * Comma-separated list of tool names refused with code TOOL_DISABLED
     * regardless of presence in the catalog. Lets an operator disable a
     * destructive tool (edit_asm, edit_hex, ...) without
     * rebuilding the binary. Whitespace is tolerated.
     */
    var disabledTools: String
        get() = prefs.getString("disabledTools", "") ?: ""
        set(value) = prefs.edit().putString("disabledTools", value).apply()

    var scanApks: Boolean
        get() = prefs.getBoolean("scanApks", true)
        set(value) = prefs.edit().putBoolean("scanApks", value).apply()

    var scanSubdirectories: Boolean
        get() = prefs.getBoolean("scanSubdirectories", true)
        set(value) = prefs.edit().putBoolean("scanSubdirectories", value).apply()

    var maxScanDepth: Int
        get() = prefs.getInt("maxScanDepth", 8)
        set(value) = prefs.edit().putInt("maxScanDepth", value.coerceIn(0, 32)).apply()

    var skipFilesLargerThanMb: Int
        get() = prefs.getInt("skipFilesLargerThanMb", 512)
        set(value) = prefs.edit().putInt("skipFilesLargerThanMb", value.coerceIn(16, 4096)).apply()

    var logLevel: String
        get() = prefs.getString("logLevel", "I") ?: "I"
        set(value) = prefs.edit().putString("logLevel", if (value in setOf("I", "W", "E")) value else "I").apply()

    var autoCheckUpdates: Boolean
        get() = prefs.getBoolean("autoCheckUpdates", true)
        set(value) = prefs.edit().putBoolean("autoCheckUpdates", value).apply()

    /**
     * Independent gate for the boot receiver: when true the foreground
     * service is started after `BOOT_COMPLETED`. This flag deliberately defaults to `false`.
     */
    var bootAutoStart: Boolean
        get() = prefs.getBoolean("bootAutoStart", false)
        set(value) = prefs.edit().putBoolean("bootAutoStart", value).apply()

    // ---- APK MCP bridge ----
    var apkMcpUrl: String
        get() = prefs.getString("apkMcpUrl", "") ?: ""
        set(value) = prefs.edit().putString("apkMcpUrl", value.trim()).apply()

    var apkMcpAutoProbe: Boolean
        get() = prefs.getBoolean("apkMcpAutoProbe", false)
        set(value) = prefs.edit().putBoolean("apkMcpAutoProbe", value).apply()

    var apkMcpMergeTools: Boolean
        get() = prefs.getBoolean("apkMcpMergeTools", true)
        set(value) = prefs.edit().putBoolean("apkMcpMergeTools", value).apply()

    var apkMcpProbeTimeoutMs: Int
        get() = prefs.getInt("apkMcpProbeTimeoutMs", 8000)
        set(value) = prefs.edit().putInt("apkMcpProbeTimeoutMs", value.coerceIn(2000, 30000)).apply()

    // ---- UX / combo ----
    // ---- AI deep analysis ----
    var aiProvider: String
        get() = prefs.getString("aiProvider", "openai") ?: "openai"
        set(value) = prefs.edit().putString("aiProvider", if (value in setOf("openai", "anthropic")) value else "openai").apply()

    var aiEndpoint: String
        get() = prefs.getString("aiEndpoint", "https://api.openai.com/v1") ?: "https://api.openai.com/v1"
        set(value) = prefs.edit().putString("aiEndpoint", value.trim().trimEnd('/')).apply()

    var aiModel: String
        get() = prefs.getString("aiModel", "gpt-4.1-mini") ?: "gpt-4.1-mini"
        set(value) = prefs.edit().putString("aiModel", value.trim()).apply()

    var aiTemperature: Float
        get() = prefs.getFloat("aiTemperature", 0.2f)
        set(value) = prefs.edit().putFloat("aiTemperature", value.coerceIn(0f, 2f)).apply()

    var aiMaxIterations: Int
        get() = prefs.getInt("aiMaxIterations", 28)
        set(value) = prefs.edit().putInt("aiMaxIterations", value.coerceIn(4, 80)).apply()

    var aiHistorySoftLimit: Int
        get() = prefs.getInt("aiHistorySoftLimit", 24)
        set(value) = prefs.edit().putInt("aiHistorySoftLimit", value.coerceIn(8, 120)).apply()

    var aiCustomHeadersJson: String
        get() = prefs.getString("aiCustomHeadersJson", "{}") ?: "{}"
        set(value) = prefs.edit().putString("aiCustomHeadersJson", value.ifBlank { "{}" }).apply()

    var aiCustomBodyJson: String
        get() = prefs.getString("aiCustomBodyJson", "{}") ?: "{}"
        set(value) = prefs.edit().putString("aiCustomBodyJson", value.ifBlank { "{}" }).apply()

    var aiSystemPrompt: String
        get() = prefs.getString("aiSystemPrompt", DEFAULT_AI_SYSTEM_PROMPT) ?: DEFAULT_AI_SYSTEM_PROMPT
        set(value) = prefs.edit().putString(
            "aiSystemPrompt",
            value.ifBlank { DEFAULT_AI_SYSTEM_PROMPT },
        ).apply()

    companion object {
        // A-M2: preference keys of the removed dead secret properties,
        // scrubbed from disk on first construction after upgrade.
        private val LEGACY_SECRET_KEYS = listOf("accessToken", "apkMcpToken", "aiApiKey")

        const val DEFAULT_AI_SYSTEM_PROMPT =
            """You are SOMCP Deep Reverse Agent for Android native .so analysis.
Always call MCP tools to gather evidence before concluding. Prefer this workflow:
1) so_analyze(action=open), or reuse an open workspace
2) so_analyze with action=rz_functions/rz_cfg/rz_xrefs/rz_crypto as needed
3) so_analyze(action=analysis_report) for structured findings
4) so_analyze with a targeted disasm/hexdump/strings/search action only when necessary

Rules:
- Never invent symbols, addresses, or conclusions without tool evidence.
- Prefer real symbol names; if stripped, locate by address (fcn.xxxx or so_function:...@0x...).
- Keep intermediate tool results concise; final answer must be a structured reverse-engineering report with sections:
  Overview, Security, Key Functions, Crypto/Network, Attack Surface, Feasibility, Next Steps.
- Use Chinese if the user message is Chinese, otherwise English.
- If a tool fails, explain the failure and continue with alternative tools when possible."""
    }
}
