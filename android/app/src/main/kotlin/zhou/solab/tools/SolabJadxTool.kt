package zhou.solab.tools

import android.content.Context
import jadx.api.JadxArgs
import jadx.api.JadxDecompiler
import jadx.api.impl.SimpleCodeWriter
import jadx.core.plugins.files.IJadxFilesGetter
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.nio.file.Path
import java.util.concurrent.CancellationException

/**
 * A1: jadx DEX→Java 反编译（移植自玄星逆核 JadxTool.kt）。
 *
 * 关键点：jadx 的 config/cache/temp 目录必须重定向到 app 私有 cacheDir
 * （Android 系统 temp 不可写）；NoOpCodeCache + SimpleCodeWriter 降低内存。
 */
object SolabJadxTool {

    // jadx 1.5.1 的 FileUtils / TempFilesGetter 静态初始化器在类加载时就调
    // Files.createTempDirectory()（走 java.io.tmpdir），早于 setFilesGetter 重定向。
    // 宿主默认 tmpdir 不可写会直接 ExceptionInInitializerError，所以必须在任何
    // jadx 类加载前把 java.io.tmpdir 指到 app 私有目录。
    @Volatile private var tmpReady = false
    private fun ensureJadxTmp(context: Context) {
        if (tmpReady) return
        synchronized(this) {
            if (tmpReady) return
            // m-49: java.io.tmpdir is JVM-global; only redirect it to a
            // directory that actually exists. A null cacheDir or failed
            // mkdirs must leave the previous tmpdir in place instead of
            // pointing every temp-file creation at a nonexistent dir.
            val cacheDir = context.cacheDir ?: return
            val dir = File(cacheDir, "jadx-sys-tmp")
            if (!dir.isDirectory && !dir.mkdirs() && !dir.isDirectory) return
            System.setProperty("java.io.tmpdir", dir.absolutePath)
            tmpReady = true
        }
    }

    // 整包 load/save 的 dex 总量闸门：超过则禁止整包路径（jadx 内存模型对 dex
    // 有约 10 倍膨胀，512MB 堆上 16MB dex 展开已 160MB+，再叠
    // 加 Flutter 引擎驻留就会把堆压穿——堆耗尽后任何线程分配 16 字节都会
    // FATAL（runCatching 兜不住其他线程的 OOM），必须入口预检拦截）。
    // 阈值随 growth limit 动态伸缩（largeMemoryClass × 3%），512MB 堆 ≈ 15MB。
    private val maxWholeApkDexBytes: Long
        get() = InputBasisMeasurer.wholeApkDexCapBytes(MemPressure.heapLimitMb())

    // D1（修订）：action=class 结果级 LRU——jadx load 是秒级重操作（整包或
    // 逐 dex 降级均需完整解析），链式探针/连续排查常对同一类重复反编译。
    // key=apk指纹|dexName|className，指纹含 size+mtime，文件变更自动失效；
    // max 32 条防内存膨胀（单个类的 Java 源码可达数十 KB）。
    private val classResultCache =
        LinkedHashMap<String, JSONObject>()
    private const val CLASS_CACHE_MAX = 32

    init {
        // 注册进 MemPressure 清理链：onTrimMemory / native 压力 / OOM 恢复时清空
        // （单类源码可达数十 KB × 32 条，压力场景下值得让下一次 load 重算）
        MemPressure.registerCleanup("jadx-class-cache") {
            synchronized(classResultCache) { classResultCache.clear() }
        }
    }

    private fun classCacheKey(input: File, dexName: String, className: String): String =
        "${input.absolutePath}|${input.length()}|${input.lastModified()}|$dexName|$className"

    private fun buildArgs(input: File, outDir: File, appCache: File): JadxArgs {
        return JadxArgs().apply {
            setInputFile(input)
            this.outDir = outDir
            // OOM 防护：限线程数压内存峰值；跳过资源解码（代码场景不需要 res/arsc）。
            threadsCount = 2
            isSkipResources = true
            codeWriterProvider = java.util.function.Function { jadxArgs -> SimpleCodeWriter(jadxArgs) }
            // 调研结论（GitHub jadx 官方）：NoOpCodeCache 每次全量重算、处理完即释放，
            // 内存占用最低。曾试过 InMemoryCodeCache 加速重复查询，但它是内存黑洞
            // （全量类驻留缓存），在 App 进程 512MB 堆下把堆压穿导致其他线程 FATAL
            // OOM 闪退——全部路径统一 NoOp，稳定性优先于重复查询速度。
            codeCache = jadx.api.impl.NoOpCodeCache()
            setFilesGetter(object : IJadxFilesGetter {
                override fun getConfigDir(): Path = File(appCache, "jadx-config").apply { mkdirs() }.toPath()
                override fun getCacheDir(): Path = File(appCache, "jadx-cache").apply { mkdirs() }.toPath()
                override fun getTempDir(): Path = File(appCache, "jadx-tmp").apply { mkdirs() }.toPath()
            })
        }
    }

    /** APK 输入的 classesN.dex 总字节量；非 zip/读取失败返回 0（不设闸，走原路径）。 */
    private fun dexTotalBytes(input: File): Long = runCatching {
        ApkZipCache.shared.withZip(input) { zip ->
            zip.entries().asSequence()
                .filter { !it.isDirectory && it.name.matches(Regex("classes\\d*\\.dex", RegexOption.IGNORE_CASE)) }
                .sumOf { it.size }
        }
    }.getOrElse { e ->
        // 取消异常绝不能被当作“读不到”吞掉（否则取消信号在这里消失）。
        if (e is CancellationException) throw e
        0L
    }

    /**
     * 闸门超限时的 list 降级：逐个提取 classesN.dex 单独 load 只收集类名
     * （不反编译，NoOpCodeCache 用完即释放），聚合排序后分页。
     */
    private fun listClassNamesByDex(context: Context, input: File): List<String> {
        val names = sortedSetOf<String>()
        var seen = 0
        DexIo.eachDex(context, input) { _, dex ->
            dex.classes.forEach { classDef ->
                // DexIo.eachDex 已在每个 dex 前检查；类极多时仍需周期性检查，
                // 否则单个大 dex 内的聚合循环收不到取消信号。
                if (++seen % 1000 == 0) TaskCancel.check()
                names.add(
                    classDef.type.removePrefix("L").removeSuffix(";").replace('/', '.'),
                )
            }
        }
        return names.toList()
    }

    private fun extractDexEntry(input: File, appCache: File, dexName: String): File? {
        if (!dexName.matches(Regex("classes\\d*\\.dex", RegexOption.IGNORE_CASE))) return null
        val cacheDir = File(
            appCache,
            "jadx-target/${input.nameWithoutExtension}-${input.length()}-${input.lastModified()}",
        ).apply { mkdirs() }
        return ApkZipCache.shared.withZip(input) { zip ->
            val entry = zip.getEntry(dexName) ?: return@withZip null
            val output = File(cacheDir, dexName)
            if (!output.isFile || output.length() != entry.size) {
                zip.getInputStream(entry).use { ins -> output.outputStream().use { ins.copyTo(it) } }
            }
            output
        }
    }

    fun handle(context: Context, args: JSONObject): JSONObject {
        // 审计 C-2/F2：入口检查点——已取消则直接抛，让 runAsync 转成
        // TASK_CANCELLED，而不是继续跑完再报普通失败。
        TaskCancel.check()
        ensureJadxTmp(context)
        val (input, inputErr) = resolveInputFile(args)
        if (inputErr != null) return inputErr
        val inputPath = input!!.absolutePath
        val action = args.str("action", "save").ifBlank { "save" }
        val workDir = args.str("workDir")
        if (action == "save" && workDir.isBlank()) {
            return err("WORK_DIRECTORY_REQUIRED", "反编译产物必须写入工作目录，请先设置工作目录", "workDir", workDir)
        }
        val usesInternalCache = workDir.isBlank()
        val appCache = if (usesInternalCache) {
            listOf("jadx-config", "jadx-cache", "jadx-tmp", "jadx-scan", "jadx-target", "jadx-dex-fallback")
                .forEach { runCatching { File(context.cacheDir, it).deleteRecursively() } }
            File(context.cacheDir, "jadx-runtime").apply {
                deleteRecursively()
                mkdirs()
            }
        } else {
            File(workDir, "SoLab/cache/jadx").apply { mkdirs() }
        }

        val result = runCatching {
            when (action) {
                "list" -> {
                    val limit = args.intValue("limit", 500).coerceIn(1, 20000)
                    val offset = args.intValue("offset", 0).coerceAtLeast(0)
                    val outDir = File(appCache, "jadx-scan").apply { mkdirs() }
                    val wholeApk = input.extension.equals("apk", true)
                    if (wholeApk) {
                        // 类名目录不需要 Jadx 反编译。APK 一律直接读取 DEX，避免
                        // 小包也因 Android 宿主的 Jadx 静态初始化失败而误报限制。
                        val all = listClassNamesByDex(context, input)
                        val names = JSONArray()
                        all.drop(offset).take(limit).forEach { names.put(it) }
                        val returned = minOf(limit, maxOf(0, all.size - offset))
                        ok(JSONObject()
                            .put("action", "list")
                            .put("totalClasses", all.size)
                            .put("offset", offset)
                            .put("returned", returned)
                            .put("hasMore", offset + returned < all.size)
                            .put("nextOffset", if (offset + returned < all.size) offset + returned else JSONObject.NULL)
                            .put("note", "已直接读取全部 DEX 类名（排序聚合，未启动整包 Jadx）")
                            .put("classes", names))
                    } else {
                        JadxDecompiler(buildArgs(input, outDir, appCache)).use { jadx ->
                            // 取消检查点：load 是秒级~分钟级闭库调用，前后各查一次；
                            // 类遍历每 500 个查一次（jadx.classes 本身已加载完）。
                            TaskCancel.check()
                            jadx.load()
                            TaskCancel.check()
                            val names = JSONArray()
                            var skipped = 0
                            var count = 0
                            var seen = 0
                            for (cls in jadx.classes) {
                                if (++seen % 500 == 0) TaskCancel.check()
                                if (skipped < offset) { skipped++; continue }
                                if (count >= limit) break
                                names.put(cls.fullName)
                                count++
                            }
                            ok(JSONObject()
                                .put("action", "list")
                                .put("totalClasses", jadx.classes.size)
                                .put("offset", offset)
                                .put("returned", count)
                                .put("hasMore", offset + count < jadx.classes.size)
                                .put("nextOffset", if (offset + count < jadx.classes.size) offset + count else JSONObject.NULL)
                                .put("classes", names))
                        }
                    }
                }

                "class" -> {
                    val className = args.str("className")
                    if (className.isBlank()) {
                        return@runCatching err("INVALID_ARGUMENT", "action=class 需要 className", "className", "")
                    }
                    val dexName = args.str("dexName")
                    // m-48: same monitor as the cleanup hook.
                    synchronized(classResultCache) {
                        classResultCache[classCacheKey(input, dexName, className)]
                    }?.let {
                        return@runCatching it.put("cache", "hit")
                    }
                    val outDir = File(appCache, "jadx-scan").apply { mkdirs() }
                    // 整包 load 在 App 进程下可能 OOM/初始化失败；超闸门或失败时自动降级：
                    // 逐个提取 classesN.dex 到临时文件再找类（单 dex 负载小，已验证可行）
                    val wholeApk = input.extension.equals("apk", true)
                    if (wholeApk && dexName.isNotBlank()) {
                        val dexFile = extractDexEntry(input, appCache, dexName)
                            ?: return@runCatching err(
                                "DEX_NOT_FOUND",
                                "APK 中未找到 dexName: $dexName",
                                "dexName",
                                dexName,
                            )
                        return@runCatching decompileClass(
                            buildArgs(dexFile, outDir, appCache),
                            className,
                        ).put("sourceDex", dexName)
                    }
                    val overLimit = wholeApk && dexTotalBytes(input) > maxWholeApkDexBytes
                    // M-15 诊断（只留证据，不改错误码）：整包 load 的失败原因
                    // 必须保留到最终结果里，不能吞掉后只剩 CLASS_NOT_FOUND。
                    var wholeApkLoadError: String? = null
                    val direct = if (wholeApk && !overLimit) {
                        runCatching {
                            decompileClass(buildArgs(input, outDir, appCache), className)
                        }.getOrElse { e ->
                            // 取消异常绝不能被当作“直接路径失败”吞掉去走降级：
                            // 直接抛，让外层转成 TASK_CANCELLED。
                            if (e is CancellationException) throw e
                            wholeApkLoadError = loadErrorText(e)
                            null
                        }
                    } else {
                        null // 超/非 APK 输入走降级路径（异常直接抛给外层 handler）
                    }
                    if (direct != null) return@runCatching direct
                    if (!wholeApk) {
                        JadxDecompiler(buildArgs(input, outDir, appCache)).use { jadx ->
                            TaskCancel.check()
                            jadx.load()
                            TaskCancel.check()
                            val cls = jadx.classes.firstOrNull { it.fullName == className || it.name == className }
                                ?: return@use err("CLASS_NOT_FOUND", "未找到类: $className", "className", className)
                            // cls.code 触发单类反编译（可能耗时），读前再查一次。
                            TaskCancel.check()
                            return@use ok(JSONObject()
                                .put("action", "class")
                                .put("className", cls.fullName)
                                .put("code", cls.code))
                        }
                    }
                    // 降级：逐 dex 找类。M-15：结果分三态（找到 / 全部
                    // dex 都搜过确无 / 有 dex 加载失败故不确定），证据随
                    // diagnostics 返回；错误码保持 CLASS_NOT_FOUND 不变。
                    val outcome = decompileClassFromDexes(input, appCache, className)
                    if (outcome is DexClassSearchOutcome.Found) {
                        return@runCatching outcome.result
                    }
                    val dexDiag = when (outcome) {
                        is DexClassSearchOutcome.Absent -> outcome.diagnostics
                        is DexClassSearchOutcome.Inconclusive -> outcome.diagnostics
                        is DexClassSearchOutcome.Found -> error("unreachable")
                    }
                    val diag = dexDiag.copy(
                        wholeApkAttempted = wholeApk && !overLimit,
                        wholeApkLoadError = wholeApkLoadError,
                        overWholeApkLimit = overLimit,
                    )
                    err("CLASS_NOT_FOUND",
                        classNotFoundMessage(className, diag),
                        "className", className,
                        "dexesSearched" to diag.dexesSearched,
                        "dexesFailed" to diag.dexesFailed,
                        "firstLoadError" to diag.firstLoadError,
                        "searchConclusive" to diag.conclusive,
                        "wholeApkLoadAttempted" to diag.wholeApkAttempted,
                        "wholeApkLoadError" to diag.wholeApkLoadError,
                        "overWholeApkLimit" to diag.overWholeApkLimit)
                }

                else -> { // save
                    // 预检：dex 总量超阈值直接拒绝整包导出（load 阶段就把堆压穿），
                    // 引导分 dex 降级路径，而不是炸掉宿主进程。
                    val dexTotal = dexTotalBytes(input)
                    if (dexTotal > maxWholeApkDexBytes) {
                        return@runCatching err("APK_SAVE_LIMIT_EXCEEDED",
                            "dex 总量 ${dexTotal / 1024 / 1024}MB 超过整包导出上限 ${maxWholeApkDexBytes / 1024 / 1024}MB（App 进程堆有限，" +
                                "load 阶段即 OOM）。降级路径：改用 jadx_decompile(action=class) 只读目标类；" +
                                "或用 action=class 只反编译目标类。", "path", inputPath)
                    }
                    val baseName = safeArtifactName(input.nameWithoutExtension, "jadx")
                    // M-16 全保护：先写同级临时目录，全部成功后才原子换名
                    // 发布；失败/取消只清临时目录，上一份完整产物原样保留
                    // （旧实现 save 一开始就删旧产物，失败即两头落空）。
                    val outputParent = outputRoot(context, args, "output/jadx")
                    recoverSaveOutput(outputParent, baseName)
                    val outDir = File(outputParent, baseName)
                    val tempDir = File(
                        outputParent,
                        ".jadx-save-tmp-$baseName-${System.nanoTime()}",
                    )
                    try {
                        check(tempDir.mkdirs() || tempDir.isDirectory) {
                            "无法创建 jadx 临时输出目录: ${tempDir.absolutePath}"
                        }
                        val total = JadxDecompiler(
                            buildArgs(input, tempDir, appCache),
                        ).use { jadx ->
                            // load/save 都是分钟级闭库调用，前后各查一次。
                            TaskCancel.check()
                            jadx.load()
                            TaskCancel.check()
                            val count = jadx.classes.size
                            TaskCancel.check()
                            jadx.save()
                            count
                        }
                        publishSaveOutput(tempDir, outDir)
                        ok(JSONObject()
                            .put("action", "save")
                            .put("outputDir", outDir.absolutePath)
                            .put("totalClasses", total)
                            .put("hint", "反编译源码已导出到 outputDir,可用文件工具读取具体 .java 文件"))
                    } finally {
                        // 发布成功后 tempDir 已被换名走，这里只清失败残件。
                        runCatching {
                            if (tempDir.exists()) tempDir.deleteRecursively()
                        }
                    }
                }
            }
        }.getOrElse { e ->
            // 取消异常绝不能被下面的通用处理转成 JADX_FAILED：直接抛，
            // 由 runAsync 转成 TASK_CANCELLED 结构化错误。
            if (e is CancellationException) throw e
            // M-16：失败绝不删已有 save 产物。list/class 失败与 save
            // 产物无关；save 本身写临时目录、成功才换名发布，失败残件
            // 已在 save 分支的 finally 清理（旧实现在此无条件删产物
            // 目录，任何 action 失败都会毁掉上一份完整导出）。
            val causeChain = generateSequence<Throwable>(e) { it.cause }
            val oom = e is OutOfMemoryError || causeChain.any { it is OutOfMemoryError }
            if (oom) {
                // action=class 也 OOM 说明进程堆已被之前的调用碎片化/耗尽，
                // 不是"换个小动作"能救的——给出真实可行的恢复路径
                err("JADX_OOM",
                    "jadx 内存不足（App 进程 512MB 堆耗尽，单类反编译同样需要整包 load）。" +
                        "恢复路径：① 等待其他分析任务结束释放堆后重试；" +
                        "② 仍 OOM 则重启 App 清空堆（jadx 加载的缓存不随单次调用释放）；" +
                        "③ 替代方案：用 dex_search / dex_class_outline / smali_read 直接读字节码，不依赖 jadx。", "path", inputPath)
            } else {
                // ExceptionInInitializerError 等 jadx 内部静态初始化失败：Android 宿主下
                // 整包 load 常见（线程/内存受限触发），单 dex 可绕过——归为可降级的限制
                val initFailure = causeChain.any {
                    it is ExceptionInInitializerError || it is NoClassDefFoundError
                }
                val rootCause = causeChain.last()
                val causeText = causeChain.joinToString(" <- ") {
                    "${it.javaClass.name}: ${it.message ?: ""}"
                }
                val code = if (initFailure) "JADX_LIMIT" else "JADX_FAILED"
                val wholeApk = input.extension.equals("apk", true)
                // M-02：workaround 文案必须与分类一致——旧实现只看
                // wholeApk，JADX_FAILED 也宣称“初始化失败、非 APK
                // 损坏”；类已污染时还引导去走同样会失败的逐 dex 降级。
                // 只改文案，错误码与分类逻辑不变。
                val workaround = jadxFailureWorkaround(
                    wholeApk = wholeApk,
                    initFailure = initFailure,
                    poisonedClass = causeChain.any { it is NoClassDefFoundError },
                )
                err(code, "jadx 反编译失败: ${e.message ?: e.javaClass.simpleName}。根因链(Caused by): $causeText（最内层: ${rootCause.javaClass.name}）。$workaround", "path", inputPath)
            }
        }
        // D1: class 成功结果写缓存（err 与命中结果不写；命中已带 cache 标记）
        if (action == "class" && result.optBoolean("ok", false) && !result.has("cache")) {
            runCatching {
                val key = classCacheKey(input!!, args.str("dexName"), args.str("className"))
                synchronized(classResultCache) {
                    if (classResultCache.size >= CLASS_CACHE_MAX) {
                        classResultCache.remove(classResultCache.keys.first())
                    }
                    classResultCache[key] = result
                }
            }
        }
        if (usesInternalCache) runCatching { appCache.deleteRecursively() }
        return result
    }

    /**
     * 在给定 [args] 配置下 load 并反编译单个类；任何异常向上抛（由调用方决定降级）。
     * 取消异常不在此处理——直接抛给调用方（调用方的 runCatching 显式重抛）。
     * internal 而非 private：单测直接验证取消检查点（同 ApkArchiveTool 的
     * internal 测试接缝先例）。
     */
    internal fun decompileClass(args: JadxArgs, className: String): JSONObject {
        // load 与 cls.code 都是闭库调用，前后查一次，取消信号不被 load 吞掉。
        TaskCancel.check()
        JadxDecompiler(args).use { jadx ->
            jadx.load()
            TaskCancel.check()
            val cls = jadx.classes.firstOrNull { it.fullName == className || it.name == className }
                ?: return err(
                    "CLASS_NOT_FOUND", "未找到类: $className", "className", className,
                    // M-15 证据：jadx 对损坏 dex 可能不抛异常、只加载出
                    // 0 个类；加载类数随 diagnostics 返回，供逐 dex
                    // 降级分辨“搜过确无”与“静默加载失败”。码不变。
                    "loadedClasses" to jadx.classes.size,
                )
            TaskCancel.check()
            return ok(JSONObject()
                .put("action", "class")
                .put("className", cls.fullName)
                .put("code", cls.code))
        }
    }

    // M-15 诊断证据：逐 dex 查找到底搜了几个、失败几个、首个失败原因。
    // 只作 diagnostics 字段与文案依据，不参与任何错误码映射。
    internal data class JadxSearchDiagnostics(
        val dexesSearched: Int = 0,
        val dexesFailed: Int = 0,
        val firstLoadError: String? = null,
        val wholeApkAttempted: Boolean = false,
        val wholeApkLoadError: String? = null,
        val overWholeApkLimit: Boolean = false,
    ) {
        // 至少搜过一个 dex 且无一失败，才敢断言“类不存在”；
        // 一个 dex 都没搜到（无 classes*.dex 或全部失败）同样不确定。
        val conclusive: Boolean
            get() = dexesSearched > 0 && dexesFailed == 0
    }

    // M-15 三态分离：找到 / 全部 dex 搜过确无 / 有 dex 加载失败故
    // 不确定。旧实现用 JSONObject? 把后两态压成同一个 null，调用方
    // 无从分辨，只能一律宣称“降级查找仍未命中”。
    internal sealed class DexClassSearchOutcome {
        data class Found(val result: JSONObject) : DexClassSearchOutcome()
        data class Absent(
            val diagnostics: JadxSearchDiagnostics,
        ) : DexClassSearchOutcome()
        data class Inconclusive(
            val diagnostics: JadxSearchDiagnostics,
        ) : DexClassSearchOutcome()
    }

    internal fun loadErrorText(e: Throwable): String =
        "${e.javaClass.name}: ${e.message ?: ""}".take(300)

    // M-15 文案：按证据说话。超限时没尝试过整包 load 就不能宣称
    // “整包 load 失败”；有 dex 加载失败时必须明说结果不确定。
    internal fun classNotFoundMessage(
        className: String,
        diag: JadxSearchDiagnostics,
    ): String {
        val suffix = "可先用 jadx_decompile(action=list) 确认真实类名" +
            "（支持 offset 分页），或 dex_search 反查"
        return when {
            diag.dexesFailed > 0 ->
                "未找到类: $className，但结果不确定：逐 dex 查找中 " +
                    "${diag.dexesFailed} 个 dex 加载失败（成功搜索 " +
                    "${diag.dexesSearched} 个），目标类可能位于加载失败的 " +
                    "dex 中。首个加载错误: ${diag.firstLoadError ?: "未知"}。" +
                    suffix
            diag.dexesSearched == 0 ->
                "未找到类: $className，但结果不确定：APK 中未发现可搜索的 " +
                    "classes*.dex，未能搜索任何 dex。" + suffix
            diag.overWholeApkLimit ->
                "未找到类: $className（dex 总量超过整包上限，未尝试整包 " +
                    "load；已逐 dex 查找，全部 ${diag.dexesSearched} 个 " +
                    "dex 均已搜索仍未命中）。" + suffix
            diag.wholeApkLoadError != null ->
                "未找到类: $className（整包 load 失败后已逐 dex 降级查找，" +
                    "全部 ${diag.dexesSearched} 个 dex 均已搜索仍未命中）。" +
                    "整包加载错误: ${diag.wholeApkLoadError}。" + suffix
            else ->
                "未找到类: $className（已逐 dex 查找，全部 " +
                    "${diag.dexesSearched} 个 dex 均已搜索仍未命中）。" + suffix
        }
    }

    // M-02 文案（纯函数，单测直测三分支）：与分类标志同源。
    // 类已污染（NoClassDefFoundError）时逐 dex 降级复用同一批类，
    // 引导降级是死路，唯一出路是重启 App；未分类失败不许宣称
    // “初始化失败、非 APK 损坏”，根因链才是证据。
    internal fun jadxFailureWorkaround(
        wholeApk: Boolean,
        initFailure: Boolean,
        poisonedClass: Boolean,
    ): String = when {
        poisonedClass ->
            "jadx 类已因先前初始化失败被污染（NoClassDefFoundError）：" +
                "同一进程内 action=class 逐 dex 降级复用同一批类，同样会" +
                "失败，请重启 App 后再试；重启前可用 dex_search / " +
                "dex_class_outline / smali_read 直接读字节码。"
        initFailure && wholeApk ->
            "整包加载触发 jadx 内部初始化失败（App 进程限制，非 APK 损坏）。按需精准反编译：" +
                "① dex_search/class_outline/dex_xref 定位目标类所在 dex → ② 对目标类 jadx action=class 精准反编译；" +
                "仅确需全量源码时才使用 save。勿逐个全量反编译（Flutter 包业务逻辑在 libapp.so，dex 里主要是广告 SDK/原生层）。"
        initFailure ->
            "jadx 内部初始化失败（App 进程限制）。可尝试 action=class " +
                "只反编译目标类；若持续失败请重启 App。"
        wholeApk ->
            "失败原因未归类为初始化限制，不能断定 APK 是否损坏——以上根因链" +
                "即现有证据。action=class 逐 dex 查找可作诊断探针（先用 " +
                "dex_search/class_outline 定位目标类所在 dex 再精准反编译），" +
                "但不保证成功；也可先用 dex_search / dex_class_outline / " +
                "smali_read 直接读字节码确认 dex 本身可读。"
        else ->
            "失败原因未归类为初始化限制，不能断定输入是否损坏——以上根因链" +
                "即现有证据。可尝试 action=class 只反编译目标类，但不保证成功。"
    }

    // M-16 发布：临时目录与产物同级，换名是同一文件系统内的原子操作。
    // 旧产物先换名成备份，新产物就位后才删备份；中途失败把备份换回，
    // 任何一步失败都不会出现“旧的没了、新的不完整”。
    internal fun publishSaveOutput(tempDir: File, finalDir: File) {
        check(tempDir.isDirectory) {
            "jadx 临时输出目录不存在: ${tempDir.absolutePath}"
        }
        val parent = finalDir.parentFile
            ?: error("jadx 输出目录无父目录: ${finalDir.absolutePath}")
        val backup = File(
            parent,
            ".jadx-save-backup-${finalDir.name}-${System.nanoTime()}",
        )
        var movedOld = false
        try {
            if (finalDir.exists()) {
                check(finalDir.renameTo(backup)) {
                    "无法暂存旧 jadx 产物: ${finalDir.absolutePath}"
                }
                movedOld = true
            }
            check(tempDir.renameTo(finalDir)) {
                "无法发布 jadx 产物: ${finalDir.absolutePath}"
            }
            if (movedOld) runCatching { backup.deleteRecursively() }
        } catch (e: Throwable) {
            if (movedOld && !finalDir.exists() && backup.exists()) {
                runCatching { backup.renameTo(finalDir) }
            }
            throw e
        }
    }

    // M-16 恢复：save 开始前收拾上次崩溃/被杀留下的残件。产物目录
    // 缺失而备份还在，说明上次死在换名中途——先把备份恢复成产物，
    // 再清临时目录与多余备份，绝不让恢复动作本身毁掉唯一一份。
    internal fun recoverSaveOutput(outputParent: File, baseName: String) {
        outputParent.mkdirs()
        val finalDir = File(outputParent, baseName)
        val backups = outputParent.listFiles()
            ?.filter { it.name.startsWith(".jadx-save-backup-$baseName-") }
            ?.sortedByDescending { it.lastModified() }
            .orEmpty()
        if (!finalDir.exists() && backups.isNotEmpty()) {
            runCatching { backups.first().renameTo(finalDir) }
        }
        if (finalDir.exists()) {
            backups.forEach { runCatching { it.deleteRecursively() } }
        }
        outputParent.listFiles()
            ?.filter { it.name.startsWith(".jadx-save-tmp-$baseName-") }
            ?.forEach { runCatching { it.deleteRecursively() } }
    }

    // M-15：jadx 对截断/垃圾 dex 不抛异常（实测：load 后 0 类、
    // 照常返回 CLASS_NOT_FOUND），只靠异常计数会把损坏 dex 算成
    // “已搜索”。提取后先验 dex 头：magic、声明文件大小与实际
    // 大小一致；头里声明的类数供事后核对 jadx 实际加载数。
    internal data class DexHeaderInfo(
        val problem: String?,
        val classDefs: Int,
    )

    internal fun dexHeaderInfo(file: File): DexHeaderInfo {
        val bytes = runCatching {
            file.inputStream().use { it.readNBytes(112) }
        }.getOrElse { e ->
            return DexHeaderInfo("读取失败: ${loadErrorText(e)}", 0)
        }
        if (bytes.size < 112) {
            return DexHeaderInfo("文件过小（${file.length()} 字节）", 0)
        }
        val magicOk = bytes[0] == 'd'.code.toByte() &&
            bytes[1] == 'e'.code.toByte() &&
            bytes[2] == 'x'.code.toByte() &&
            bytes[3] == '\n'.code.toByte()
        if (!magicOk) return DexHeaderInfo("magic 不是 dex", 0)
        fun u32(offset: Int): Long =
            (bytes[offset].toLong() and 0xFF) or
                ((bytes[offset + 1].toLong() and 0xFF) shl 8) or
                ((bytes[offset + 2].toLong() and 0xFF) shl 16) or
                ((bytes[offset + 3].toLong() and 0xFF) shl 24)
        val declaredSize = u32(32)
        if (declaredSize != file.length()) {
            return DexHeaderInfo(
                "声明大小 $declaredSize 与实际 ${file.length()} 不一致" +
                    "（截断或损坏）",
                0,
            )
        }
        return DexHeaderInfo(null, u32(96).toInt())
    }

    // 整包 load 失败后的降级路径：逐个提取 classesN.dex 到临时文件，
    // 对每个 dex 单独 load 找目标类（单 dex 负载小，可绕过整包
    // OOM/初始化失败）。M-15：返回三态结果并保留每个 dex 的成败
    // 证据，不再把“加载失败”与“确无此类”压成同一个 null。
    // 取消时直接抛 CancellationException（循环即停）。internal 而非
    // private：单测直接验证取消与诊断（同 decompileClass 先例）。
    internal fun decompileClassFromDexes(
        input: File,
        appCache: File,
        className: String,
    ): DexClassSearchOutcome {
        val dexDir = File(appCache, "jadx-dex-fallback/${input.nameWithoutExtension}").apply {
            deleteRecursively()
            mkdirs()
        }
        var searched = 0
        var failed = 0
        var firstLoadError: String? = null
        fun noteFailure(e: Throwable) {
            failed++
            if (firstLoadError == null) firstLoadError = loadErrorText(e)
        }
        try {
            ApkZipCache.shared.withZip(input) { zip ->
                val dexEntries = zip.entries().asSequence()
                    .filter { !it.isDirectory && it.name.matches(Regex("classes\\d*\\.dex", RegexOption.IGNORE_CASE)) }
                    .sortedBy { it.name }
                    .toList()
                for ((index, entry) in dexEntries.withIndex()) {
                    // 每个 dex 前查一次：取消时立即停，不继续下一个 dex。
                    TaskCancel.check()
                    val dexFile = File(dexDir, entry.name)
                    var declaredClasses = 0
                    val result = runCatching {
                        zip.getInputStream(entry).use { ins ->
                            dexFile.outputStream().use { ins.copyTo(it) }
                        }
                        val header = dexHeaderInfo(dexFile)
                        if (header.problem != null) {
                            throw IllegalStateException(
                                "dex 头校验失败（${entry.name}）: " +
                                    header.problem,
                            )
                        }
                        declaredClasses = header.classDefs
                        decompileClass(
                            buildArgs(dexFile, dexDir, appCache),
                            className,
                        )
                    }.getOrElse { e ->
                        // 取消异常绝不能被当作“这个 dex 没找到类”吞掉继续：
                        // 直接抛，循环即停。其余失败留证据后继续下一个。
                        if (e is CancellationException) throw e
                        noteFailure(e)
                        null
                    } ?: continue
                    when {
                        result.optBoolean("ok", false) ->
                            return DexClassSearchOutcome.Found(
                                result.put("sourceDex", entry.name)
                                    .put(
                                        "note",
                                        "已逐 dex 反编译" +
                                            "（源自 $entry，第 ${index + 1}/" +
                                            "${dexEntries.size} 个）",
                                    ),
                            )
                        result.optJSONObject("error")?.optString("code") ==
                            "CLASS_NOT_FOUND" -> {
                            val loaded = result.optJSONObject("error")
                                ?.optJSONObject("diagnostics")
                                ?.optInt("loadedClasses", -1) ?: -1
                            if (declaredClasses > 0 && loaded == 0) {
                                noteFailure(
                                    IllegalStateException(
                                        "jadx 静默加载失败（${entry.name}）: " +
                                            "dex 声明 $declaredClasses 个类，" +
                                            "实际加载 0 个",
                                    ),
                                )
                            } else {
                                searched++
                            }
                        }
                        else -> noteFailure(
                            IllegalStateException(
                                result.optString("message", "未知 jadx 错误"),
                            ),
                        )
                    }
                }
            }
        } finally {
            runCatching { dexDir.deleteRecursively() }
        }
        val diag = JadxSearchDiagnostics(
            dexesSearched = searched,
            dexesFailed = failed,
            firstLoadError = firstLoadError,
        )
        return if (diag.conclusive) {
            DexClassSearchOutcome.Absent(diag)
        } else {
            DexClassSearchOutcome.Inconclusive(diag)
        }
    }
}
