package zhou.solab.tools

import com.android.apksig.ApkVerifier
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.InputStream
import java.security.MessageDigest
import java.security.cert.X509Certificate
import java.util.Locale

object ApkArchiveTool {
    private const val DEFAULT_LIST_LIMIT = 100
    private const val MAX_LIST_LIMIT = 500
    private const val DEFAULT_READ_LIMIT = 4096
    private const val MAX_READ_LIMIT = 64 * 1024
    private const val TEXT_SAMPLE_LIMIT = 8192
    private const val DEFAULT_STRING_LIMIT = 100
    private const val MAX_STRING_LIMIT = 1000

    // M-14: the three whole-entry reads in this tool (resources.arsc,
    // every .dex for withReferences, a .dex for strings) used to be
    // uncapped readBytes() while apkArchive is exempt from
    // checkInputBudget on a streaming assumption that did not hold
    // for them. One heap-derived cap now bounds each entry before
    // allocation: heap/8 clamped to 16..64 MiB (512MB heap -> 64MiB,
    // the same ceiling as the .so heap budget). Declared zip size is
    // checked first and the stream itself is capped while reading,
    // so a lying or unknown size cannot slip past.
    internal const val ARCHIVE_ENTRY_CAP_MIN_BYTES: Long = 16L * 1024 * 1024
    internal const val ARCHIVE_ENTRY_CAP_MAX_BYTES: Long = 64L * 1024 * 1024

    internal fun archiveEntryCapBytes(heapLimitMb: Int): Long =
        (heapLimitMb.toLong() * 1024L * 1024L / 8L)
            .coerceIn(ARCHIVE_ENTRY_CAP_MIN_BYTES, ARCHIVE_ENTRY_CAP_MAX_BYTES)

    internal class ArchiveEntryTooLargeException(
        val entryName: String,
        val entrySize: Long,
        val capBytes: Long,
    ) : Exception(
        "条目 $entryName 体积 ${entrySize} 字节超过 apk_archive 整条目读取上限 " +
            "$capBytes 字节（堆上限/8，封顶 64MiB），已拒绝整读进堆以免 OOM。" +
            "替代动作：list 不要带 withReferences；单条目用 action=read 带 offset/limit 分窗读；" +
            "dex 字符串改用 dex_search/string_scan 逐 dex 查；resources.arsc 过大时先 read 分窗看原始字节。",
    )

    // Streaming capped read. Exact-size entries allocate once (no
    // ByteArrayOutputStream doubling copy on top of a 64MiB entry);
    // unknown or lying sizes fall back to chunked accumulation that
    // still stops at the cap.
    internal fun readEntryCapped(
        input: InputStream,
        entryName: String,
        declaredSize: Long,
        capBytes: Long,
    ): ByteArray {
        if (declaredSize > capBytes) {
            throw ArchiveEntryTooLargeException(entryName, declaredSize, capBytes)
        }
        if (declaredSize >= 0) {
            val buffer = ByteArray(declaredSize.toInt())
            var read = 0
            while (read < buffer.size) {
                val count = input.read(buffer, read, buffer.size - read)
                if (count <= 0) break
                read += count
            }
            if (read < buffer.size) return buffer.copyOf(read)
            val extra = input.read()
            if (extra == -1) return buffer
            // Declared size lied: keep accumulating under the same cap.
            val out = ByteArrayOutputStream(buffer.size + 8192)
            out.write(buffer)
            out.write(extra)
            return readRestCapped(input, out, entryName, capBytes)
        }
        return readRestCapped(input, ByteArrayOutputStream(32 * 1024), entryName, capBytes)
    }

    private fun readRestCapped(
        input: InputStream,
        out: ByteArrayOutputStream,
        entryName: String,
        capBytes: Long,
    ): ByteArray {
        val chunk = ByteArray(64 * 1024)
        while (true) {
            val count = input.read(chunk)
            if (count <= 0) break
            if (out.size().toLong() + count > capBytes) {
                throw ArchiveEntryTooLargeException(
                    entryName,
                    out.size().toLong() + count,
                    capBytes,
                )
            }
            out.write(chunk, 0, count)
        }
        return out.toByteArray()
    }

    private fun readZipEntryCapped(
        zip: java.util.zip.ZipFile,
        entry: java.util.zip.ZipEntry,
    ): ByteArray = zip.getInputStream(entry).use { input ->
        readEntryCapped(
            input,
            entry.name,
            entry.size,
            archiveEntryCapBytes(MemPressure.heapLimitMb()),
        )
    }

    private fun archiveError(error: Throwable, fallback: String): JSONObject =
        if (error is ArchiveEntryTooLargeException) {
            err("INPUT_TOO_LARGE", error.message ?: fallback, "entry", error.entryName)
        } else if (error is java.util.concurrent.CancellationException) {
            throw error
        } else {
            err("ARCHIVE_READ_FAILED", error.message ?: fallback)
        }

    fun handle(args: JSONObject): JSONObject {
        val (apk, inputError) = resolveInputFile(args)
        if (inputError != null) return inputError
        if (!apk!!.name.endsWith(".apk", ignoreCase = true)) {
            return err("INVALID_ARGUMENT", "path 必须指向 APK 文件", "path", apk.absolutePath)
        }
        return when (args.str("action", "list").lowercase(Locale.ROOT)) {
            "list" -> list(apk, args)
            "read" -> read(apk, args)
            "strings" -> strings(apk, args)
            "certificates" -> certificates(apk)
            "resources" -> resources(apk, args)
            else -> err("UNKNOWN_ACTION", "未知 action（支持 list/read/strings/certificates/resources）", "action", args.str("action"))
        }
    }

    /**
     * 本工具链内置签名证书 SHA-256（android/key.properties keystore，
     * 从 dist 成品提取）。命中即说明该 APK 是本工具链 apk_sign 签名的
     * 产物——不是第三方原包。公开指纹，非敏感信息。
     */
    val BUILTIN_CERT_SHA256 =
        "5A:69:17:AB:87:D8:4A:81:FB:83:8E:C6:1F:73:7C:A3:9A:D7:0B:85:35:82:01:D1:39:66:A9:3A:77:21:A5:49"

    /** 去签兼容注入的代理 Application 类名（ApkSignatureBypassInjector.PROXY_CLASS）。 */
    private const val SIGNATURE_PROXY_CLASS = "zhou.solab.signature.SignatureProxyApplication"

    /** 任一签名证书指纹等于内置证书 → 该包是本工具链签名的产物。 */
    internal fun isBuiltinCert(fp: String): Boolean =
        fp.replace(":", "").equals(BUILTIN_CERT_SHA256.replace(":", ""), ignoreCase = true)

    /**
     * manifest 字节里找签名代理 Application 痕迹。AXML 字符串池是 UTF-8 或
     * UTF-16LE 编码，两种字节序列都查；纯子串搜索，不做 AXML 解析。
     */
    internal fun manifestContainsProxy(bytes: ByteArray): Boolean {
        fun indexOf(haystack: ByteArray, needle: ByteArray): Boolean {
            if (needle.isEmpty() || haystack.size < needle.size) return false
            outer@ for (i in 0..haystack.size - needle.size) {
                for (j in needle.indices) {
                    if (haystack[i + j] != needle[j]) continue@outer
                }
                return true
            }
            return false
        }
        val utf8 = SIGNATURE_PROXY_CLASS.toByteArray(Charsets.UTF_8)
        val utf16 = SIGNATURE_PROXY_CLASS.toByteArray(Charsets.UTF_16LE)
        return indexOf(bytes, utf8) || indexOf(bytes, utf16)
    }

    internal fun streamContainsProxy(
        input: InputStream,
        chunkSize: Int = 64 * 1024,
    ): Boolean {
        val overlap = SIGNATURE_PROXY_CLASS.length * 2 - 1
        var tail = ByteArray(0)
        val chunk = ByteArray(chunkSize.coerceAtLeast(1))
        while (true) {
            val count = input.read(chunk)
            if (count <= 0) break
            val window = tail + chunk.copyOf(count)
            if (manifestContainsProxy(window)) return true
            tail = if (window.size > overlap) {
                window.copyOfRange(window.size - overlap, window.size)
            } else {
                window
            }
        }
        return false
    }

    private fun list(apk: File, args: JSONObject): JSONObject = runCatching {
        val query = args.str("query").trim().lowercase(Locale.ROOT)
        // 前缀过滤（2026-09-21 复测 D1）：schema 早已声明 entryPrefix，但这一侧
        // 过去只读 query —— 调用方按名字过滤，拿到的是全量条目（连 META-INF 都在），
        // 会误判「过滤生效了」。与 query 同为包含式之外的收窄条件。
        val entryPrefix = args.str("entryPrefix").trim()
        val offset = args.intValue("offset", 0).coerceAtLeast(0)
        val limit = args.intValue("limit", DEFAULT_LIST_LIMIT).coerceIn(1, MAX_LIST_LIMIT)
        // 引用标记（2026-09-19 复测待办）：withReferences=true 时逐条目判断
        // 「路径或文件名是否出现在 dex 字符串池里」——用于回答「这个 assets/so
        // 条目还有没有代码引用」。需要一次全 dex 串扫描（按指纹缓存），默认关。
        val withReferences = args.optBoolean("withReferences", false)
        val entries = JSONArray()
        var referenced = 0
        var total = 0
        ApkZipCache.shared.withZip(apk) { zip ->
            val dexStrings = if (withReferences) dexStringsOf(zip, apk) else emptySet()
            zip.entries().asSequence().filterNot { it.isDirectory }.forEach { entry ->
                if (query.isNotEmpty() && !entry.name.lowercase(Locale.ROOT).contains(query)) return@forEach
                if (entryPrefix.isNotEmpty() && !entry.name.startsWith(entryPrefix)) return@forEach
                if (total >= offset && entries.length() < limit) {
                    val item = JSONObject()
                        .put("path", entry.name)
                        .put("size", entry.size.coerceAtLeast(0L))
                        .put("compressedSize", entry.compressedSize.coerceAtLeast(0L))
                        .put("compressionMethod", if (entry.method == 0) "stored" else "deflated")
                    if (withReferences) {
                        val basename = entry.name.substringAfterLast('/')
                        val hit = dexStrings.contains(entry.name) || dexStrings.contains(basename)
                        item.put("referencedFromDex", hit)
                        if (hit) referenced++
                    }
                    entries.put(item)
                }
                total++
            }
        }
        ok(
            JSONObject()
                .put("tool", "apk_archive")
                .put("action", "list")
                .put("path", apk.absolutePath)
                .put("query", query)
                .put("entryPrefix", entryPrefix)
                .put(
                    "prefixNote",
                    if (entryPrefix.isEmpty()) {
                        "传 entryPrefix 可按前缀收窄（如 lib/、res/、classes），与 query 是**交集**语义。"
                    } else if (total == 0) {
                        "entryPrefix=$entryPrefix 命中 0 条：前缀是**严格区分大小写**的 zip 路径前缀" +
                            "（LIB/ 与 lib/ 不同），也确认结尾的 / 是否写对（lib/ 会命中 lib/... 而 lib 会命中 lib、library 两类前缀）。"
                    } else {
                        "entryPrefix=$entryPrefix 命中 $total 条（与 query 为交集语义，大小写敏感）。"
                    },
                )
                .put("offset", offset)
                .put("limit", limit)
                .put("total", total)
                .put("entries", entries)
                .put("withReferences", withReferences)
                .put(
                    "referencesNote",
                    if (withReferences) {
                        "referencedFromDex=true 表示该条目路径/文件名出现在 dex 字符串池中（代码可能引用它）；" +
                            "保守判据：只认字面命中，可能漏报拼接路径。已标记 $referenced 条。"
                    } else {
                        "传 withReferences=true 可标记「条目是否出现在 dex 字符串池」（需一次全 dex 串扫描）。"
                    },
                )
                .put("nextOffset", if (offset + entries.length() < total) offset + entries.length() else JSONObject.NULL),
        )
    }.getOrElse { error ->
        archiveError(error, "无法读取 APK 条目")
    }

    private fun read(apk: File, args: JSONObject): JSONObject {
        val name = args.str("entry").trim()
        if (name.isEmpty() || name.startsWith('/') || name.split('/').any { it == ".." }) {
            return err(
                "INVALID_ARGUMENT",
                "read/strings 动作必须传 entry（APK 内的合法文件路径，如 classes.dex / resources.arsc）。" +
                    "不确定条目名时先调 apk_archive(action=list) 查看；未传 entry 而非路径非法时填 entry 即可",
                "entry", name,
            )
        }
        val offset = args.optLong("offset", 0L).coerceAtLeast(0L)
        val limit = args.intValue("limit", DEFAULT_READ_LIMIT).coerceIn(1, MAX_READ_LIMIT)
        return runCatching {
            ApkZipCache.shared.withZip(apk) { zip ->
                val entry = zip.getEntry(name) ?: return@withZip err("ENTRY_NOT_FOUND", "APK 内不存在条目: $name", "entry", name)
                if (entry.isDirectory) return@withZip err("INVALID_ARGUMENT", "entry 必须是文件，不能是目录", "entry", name)
                // m-40: size == -1 (data descriptor) is unknown, not
                // zero. Coercing to 0 returned an empty read presented
                // as complete. Read limit+1 to learn truncation.
                val sizeKnown = entry.size >= 0
                val size = entry.size
                if (sizeKnown && offset > size) return@withZip err("INVALID_ARGUMENT", "offset 超出条目大小 $size", "offset", offset)
                val windowPlus = zip.getInputStream(entry).use { input ->
                    skipFully(input, offset)
                    val want = if (sizeKnown) minOf(limit.toLong(), size - offset).toInt() else limit + 1
                    readUpTo(input, want)
                }
                val truncated = if (sizeKnown) offset + windowPlus.size < size
                    else windowPlus.size > limit
                val window = if (windowPlus.size > limit) windowPlus.copyOf(limit) else windowPlus
                val sample = zip.getInputStream(entry).use { input ->
                    readUpTo(input, if (sizeKnown) minOf(TEXT_SAMPLE_LIMIT.toLong(), size).toInt() else TEXT_SAMPLE_LIMIT)
                }
                val text = isText(sample)
                ok(
                    JSONObject()
                        .put("tool", "apk_archive")
                        .put("action", "read")
                        .put("path", apk.absolutePath)
                        .put("entry", name)
                        .put("size", if (sizeKnown) size else JSONObject.NULL)
                        .put("sizeKnown", sizeKnown)
                        .put("compressedSize", entry.compressedSize.coerceAtLeast(0L))
                        .put("offset", offset)
                        .put("bytes", window.size)
                        .put("truncated", truncated)
                        .put("encoding", if (text) "UTF-8" else "binary")
                        .put("content", if (text) String(window, Charsets.UTF_8) else JSONObject.NULL)
                        .put("hexPreview", if (text) JSONObject.NULL else window.joinToString(" ") { "%02X".format(it) })
                        .put("nextOffset", if (truncated) offset + window.size else JSONObject.NULL),
                )
            }
        }.getOrElse { error ->
            err("ARCHIVE_READ_FAILED", error.message ?: "无法读取 APK 条目")
        }
    }

    // M-01 (Stage 4 batch 3): certificates must never silently report []
    // for an APK that carries v1 signature files. The META-INF v1 files
    // are enumerated in the same zip pass as the manifest proxy scan and
    // always returned; when v1 did not verify, v1Conflict plus the
    // apksig issues say why, and certificatesUnreliable marks the empty
    // or unverified certificate list as "not evidence of unsigned".
    // Deliberately NOT done (step 2, needs on-device proof first):
    // extracting unverified certificates from the PKCS#7 block in
    // META-INF/*.RSA. CertificateFactory PKCS#7 support differs between
    // the JVM test runtime and Android Conscrypt, and a planted
    // META-INF file could claim any identity, so no unverified
    // certificate may ever feed selfSignedByToolchain or
    // processedArtifact. Identity below uses signerCertificates only
    // when apksig verified the APK overall.
    private fun certificates(apk: File): JSONObject = runCatching {
        var proxyInjected = false
        val v1Files = mutableListOf<String>()
        ApkZipCache.shared.withZip(apk) { zip ->
            zip.entries().asSequence().filterNot { it.isDirectory }.forEach { entry ->
                if (isV1SignatureFile(entry.name)) v1Files.add(entry.name)
                if (entry.name == "AndroidManifest.xml") {
                    // Same-shape fourth whole-entry read (not one of
                    // M-14's three): stream the proxy substring scan
                    // in bounded windows instead of loading a hostile
                    // manifest whole. Result is identical, including
                    // matches crossing a chunk boundary.
                    proxyInjected = zip.getInputStream(entry).use {
                        streamContainsProxy(it)
                    }
                }
            }
        }
        v1Files.sort()
        // verify() throws on a missing/malformed binary manifest instead
        // of returning a failed Result. That must not discard the zip
        // evidence above, so the failure is reported in-band
        // (verificationError) with verified=false, not as a tool error.
        var verificationError: String? = null
        val result = runCatching {
            ApkVerifier.Builder(apk).build().verify()
        }.getOrElse { error ->
            if (error is java.util.concurrent.CancellationException) throw error
            verificationError = "${error.javaClass.simpleName}: ${error.message ?: "验签未能完成"}"
            null
        }
        val certificates = JSONArray()
        result?.signerCertificates?.forEach { certificates.put(certificateJson(it)) }
        val verified = result?.isVerified == true
        val verifiedUsingV1 = result?.isVerifiedUsingV1Scheme == true
        // 已处理产物身份检测：内置证书指纹命中 = 本工具链 apk_sign 的产物，
        // 不是第三方原包；manifest 含签名代理类 = 已做过 signature_bypass 注入。
        // 指纹只认验签通过的证书：未验证证书（v1 文件在场但验签失败、或
        // 验签根本没跑成）绝不参与身份判定。
        val selfSigned = result?.takeIf { verified }?.signerCertificates?.any {
            isBuiltinCert(fingerprint(it, "SHA-256"))
        } == true
        val unreliable = certificatesUnreliable(
            certificateCount = certificates.length(),
            v1SignatureFileCount = v1Files.size,
            verified = verified,
        )
        val issues = if (result != null) {
            verificationIssues(result)
        } else {
            listOfNotNull(verificationError)
        }
        val payload = JSONObject()
            .put("tool", "apk_archive")
            .put("action", "certificates")
            .put("path", apk.absolutePath)
            .put("verified", verified)
            .put("verifiedUsingV1", verifiedUsingV1)
            .put("verifiedUsingV2", result?.isVerifiedUsingV2Scheme == true)
            .put("verifiedUsingV3", result?.isVerifiedUsingV3Scheme == true)
            .put("selfSignedByToolchain", selfSigned)
            .put("signatureProxyInjected", proxyInjected)
            .put("processedArtifact", selfSigned || proxyInjected)
            .put("certificates", certificates)
            .put("v1SignatureFiles", JSONArray(v1Files.take(MAX_V1_SIGNATURE_FILES_LISTED)))
            .put("v1SignatureFilesTotal", v1Files.size)
            .put("verificationIssues", JSONArray(issues))
            .put("certificatesUnreliable", unreliable)
        if (verificationError != null) {
            payload.put("verificationError", verificationError)
        }
        if (result == null && v1Files.isNotEmpty() ||
            result != null && hasV1Conflict(result, v1Files.size)
        ) {
            payload.put(
                "v1Conflict",
                v1ConflictMessage(
                    listedFiles = v1Files.take(MAX_V1_SIGNATURE_FILES_LISTED),
                    totalFiles = v1Files.size,
                    v1Issues = result?.let { v1IssueDetails(it) } ?: emptyList(),
                    verificationError = verificationError,
                ),
            )
        }
        if (unreliable) {
            payload.put(
                "certificatesNote",
                "certificates 为空或未经验证不等于未签名：META-INF 存在 v1 签名文件" +
                    "但 apksig 未能验证其证书（见 v1Conflict/verificationIssues）。" +
                    "未验证证书不参与 selfSignedByToolchain/processedArtifact 身份判定，" +
                    "本工具也不提取 PKCS#7 未验证证书冒充签名者。",
            )
        }
        ok(payload)
    }.getOrElse { error ->
        if (error is java.util.concurrent.CancellationException) throw error
        err("CERTIFICATE_READ_FAILED", error.message ?: "无法读取 APK 签名证书")
    }

    private const val MAX_V1_SIGNATURE_FILES_LISTED = 32

    // Same META-INF rule as ApkAnalyzer: JAR signature files plus the
    // manifest. Extension match is case-insensitive, the manifest name
    // is exact, matching what apksig itself looks for.
    internal fun isV1SignatureFile(name: String): Boolean {
        if (name == "META-INF/MANIFEST.MF") return true
        if (!name.startsWith("META-INF/")) return false
        return name.endsWith(".RSA", ignoreCase = true) ||
            name.endsWith(".DSA", ignoreCase = true) ||
            name.endsWith(".EC", ignoreCase = true) ||
            name.endsWith(".SF", ignoreCase = true)
    }

    // Empty certificates with v1 files present, or certificates from a
    // failed verification, must not be read as "unsigned / original".
    internal fun certificatesUnreliable(
        certificateCount: Int,
        v1SignatureFileCount: Int,
        verified: Boolean,
    ): Boolean =
        (certificateCount == 0 && v1SignatureFileCount > 0) ||
            (certificateCount > 0 && !verified)

    internal fun v1ConflictMessage(
        listedFiles: List<String>,
        totalFiles: Int,
        v1Issues: List<String>,
        verificationError: String?,
    ): String {
        val filesText = listedFiles.joinToString() +
            if (totalFiles > listedFiles.size) " 等共 $totalFiles 个" else ""
        val base = if (verificationError != null) {
            "META-INF 存在 v1 签名文件（$filesText）但 apksig 验签未能完成" +
                "（$verificationError），v1 证书未经验证；文件在场不等于 v1 可信，" +
                "certificates 为空也不等于未签名。需要第三方交叉验证时用 MT 验签。"
        } else {
            "META-INF 存在 v1 签名文件（$filesText）但 apksig 判定 " +
                "v1 未通过（常见于 v1 摘要未覆盖全部条目/后续增改文件）。以 apksig 的 v1=false 为准判断" +
                "「v1 是否可信」；需要第三方交叉验证时用 MT 验签。"
        }
        return base + if (v1Issues.isNotEmpty()) {
            " 同次验签给出的 v1 具体判定：${v1Issues.joinToString("；")}"
        } else {
            ""
        }
    }

    // A v1 conflict is v1 files present while v1 did not verify AND
    // that is actually a failure: overall verification failed, or the
    // v1 signers (including ignored ones) carry errors. When minSdk
    // >= 24 apksig ignores v1 by design and reports v1=false with no
    // errors on a fully verified APK; that is not a conflict and must
    // not be reported as one on every modern signed APK.
    internal fun hasV1Conflict(
        result: ApkVerifier.Result,
        v1SignatureFileCount: Int,
    ): Boolean =
        v1SignatureFileCount > 0 &&
            !result.isVerifiedUsingV1Scheme &&
            (!result.isVerified || v1IssueDetails(result).isNotEmpty())

    // v1 failure specifics from the same verification Result (moved here
    // from SolabChannel so analyze() and certificates share one copy):
    // v1 signer errors, else overall JAR_SIG errors, deduped, max 5.
    internal fun v1IssueDetails(
        result: ApkVerifier.Result,
    ): List<String> = runCatching {
        val issues = buildList {
            addAll(result.v1SchemeSigners.flatMap { it.errors })
            addAll(result.v1SchemeIgnoredSigners.flatMap { it.errors })
            if (isEmpty()) {
                addAll(result.errors.filter { it.issue.name.startsWith("JAR_SIG") })
            }
        }
        issues
            .map { issue -> formatIssue(issue) }
            .distinct()
            .take(5)
    }.getOrDefault(emptyList())

    // All apksig errors and warnings (overall plus v1 signers, including
    // ignored v1 signers when v2/v3 passed), prefixed by severity,
    // deduped, capped so a hostile APK cannot flood the result.
    internal fun verificationIssues(
        result: ApkVerifier.Result,
    ): List<String> = runCatching {
        val formatted = buildList {
            result.errors.forEach { add("ERROR: ${formatIssue(it)}") }
            result.v1SchemeSigners.forEach { signer ->
                signer.errors.forEach { add("ERROR: ${formatIssue(it)}") }
            }
            result.v1SchemeIgnoredSigners.forEach { signer ->
                signer.errors.forEach { add("ERROR: ${formatIssue(it)}") }
            }
            result.warnings.forEach { add("WARNING: ${formatIssue(it)}") }
            result.v1SchemeSigners.forEach { signer ->
                signer.warnings.forEach { add("WARNING: ${formatIssue(it)}") }
            }
            result.v1SchemeIgnoredSigners.forEach { signer ->
                signer.warnings.forEach { add("WARNING: ${formatIssue(it)}") }
            }
        }
        formatted.distinct().take(10)
    }.getOrDefault(emptyList())

    private fun formatIssue(issue: ApkVerifier.IssueWithParams): String {
        val params = issue.params.joinToString(", ") {
            it?.toString().orEmpty()
        }
        return if (params.isBlank()) issue.issue.name else "${issue.issue.name}[$params]"
    }

    /**
     * 资源表读取（2026-09-19 复测对照的缺口能力）。
     *
     * action=resources：按 query（名字/类型/值子串）或 id（0x7f010000 / @string/app_name）
     * 查询 resources.arsc，返回 0xPPTTEEEE 资源 id、类型、名字与各配置的值
     * （同一 id 的多语言/多密度会各返回一条，不展开完整配置矩阵；复杂值为空）。
     */
    private fun resources(apk: File, args: JSONObject): JSONObject {
        val query = args.str("query").trim()
        val idRaw = args.str("id").trim()
        val limit = args.intValue("limit", DEFAULT_LIST_LIMIT).coerceIn(1, MAX_LIST_LIMIT)
        val targetId = if (idRaw.isEmpty()) null else parseResourceId(idRaw)
        if (idRaw.isNotEmpty() && targetId == null) {
            return err(
                "INVALID_ARGUMENT",
                "id 需为 0xPPTTEEEE 形式（如 0x7f010000）或十进制数值；" +
                    "按名字/类型/值查找请改用 query（例如 query=app_name）。",
                "id", idRaw,
            )
        }
        return runCatching {
            ApkZipCache.shared.withZip(apk) { zip ->
                val entry = zip.getEntry("resources.arsc")
                    ?: return@withZip err("ENTRY_NOT_FOUND", "APK 内没有 resources.arsc", "entry", "resources.arsc")
                val bytes = readZipEntryCapped(zip, entry)
                val parsed = ArscResourceReader.read(bytes)
                var items = parsed.entries
                if (targetId != null) {
                    items = items.filter { it.id == targetId }
                } else if (query.isNotEmpty()) {
                    items = items.filter {
                        it.name.contains(query, ignoreCase = true) ||
                            it.typeName.contains(query, ignoreCase = true) ||
                            it.value.contains(query, ignoreCase = true)
                    }
                }
                val returned = items.take(limit)
                val array = JSONArray()
                for (item in returned) {
                    array.put(
                        JSONObject()
                            .put("id", "0x%08x".format(item.id))
                            .put("type", item.typeName)
                            .put("name", item.name)
                            .put("valueType", item.dataTypeName)
                            .put("value", item.value)
                            .put("package", item.packageName),
                    )
                }
                ok(
                    JSONObject()
                        .put("tool", "apk_archive")
                        .put("action", "resources")
                        .put("path", apk.absolutePath)
                        .put("query", query)
                        .put("id", idRaw)
                        .put("total", items.size)
                        .put("returned", returned.size)
                        .put("truncated", items.size > returned.size || parsed.truncated)
                        .put("parseTruncated", parsed.truncated)
                        .put("types", JSONArray(parsed.typeNames))
                        .put(
                            "note",
                            // F-26/v9 复测：note 与行为对齐——多语言/多密度**会**
                            // 返回多条（同一资源 id 每个配置一条），只是不展开
                            // 完整配置矩阵；复杂值（item_list/attr）value 为空，
                            // 可看 valueType=complex。
                            "同一资源 id 的每个配置各返回一条（如中英两个 app_name 会并列），"
                                + "不展开完整配置矩阵；复杂值（item_list/attr）value 为空，可看 valueType=complex。",
                        )
                        .put("entries", array),
                )
            }
        }.getOrElse { error -> archiveError(error, "无法读取 resources.arsc") }
    }

    /**
     * 资源 id 解析（A6，2026-09-19 审核）：
     * - 带 0x/@0x 前缀 → 十六进制；
     * - **裸数字按十进制**（旧实现一律按 16 进制，"123" 被当成 0x123 = 291）；
     * - `@string/app_name` 这类名字形式返回 null，由调用方提示改用 query。
     */
    internal fun parseResourceId(raw: String): Int? {
        if (raw.startsWith("@") && raw.contains('/')) return null
        val lower = raw.lowercase()
        val isHex = lower.startsWith("0x") || lower.startsWith("@0x")
        val text = raw.removePrefix("@").removePrefix("0x").removePrefix("0X")
        val value = if (isHex) text.toLongOrNull(16) else text.toLongOrNull(10)
        return value?.toInt()?.takeIf { it != 0 }
    }

    /** APK 内 dex 字符串集（按 mtime+size 指纹缓存）：归档引用标记用。 */
    private val dexStringCache = LinkedHashMap<String, Set<String>>()

    init {
        // M-14: up to 4 APKs, each a union of per-dex 200k-capped
        // string sets, sit in this cache. It was the one cache here
        // with no MemPressure cleanup, so
        // trim/OOM-recovery could not reclaim it. Same registration
        // pattern as SolabJadxTool's class cache.
        MemPressure.registerCleanup("apk-archive-dex-string-cache") {
            synchronized(dexStringCache) { dexStringCache.clear() }
        }
    }

    internal fun dexStringCacheSizeForTest(): Int =
        synchronized(dexStringCache) { dexStringCache.size }

    internal fun clearDexStringCacheForTest() {
        synchronized(dexStringCache) { dexStringCache.clear() }
    }

    private fun dexStringsOf(zip: java.util.zip.ZipFile, apk: File): Set<String> {
        val key = apk.canonicalPath + "|" + apk.lastModified() + "|" + apk.length()
        // B12：轻量池 2+ 线程并发调用本工具，LinkedHashMap 非线程安全；
        // 读/写/淘汰都在 dexStringCache 监视器内（耗时的 dex 读取在锁外）。
        synchronized(dexStringCache) { dexStringCache[key] }?.let { return it }
        val out = HashSet<String>()
        val entries = zip.entries()
        while (entries.hasMoreElements()) {
            val entry = entries.nextElement()
            if (entry.isDirectory || !entry.name.endsWith(".dex", ignoreCase = true)) continue
            val bytes = readZipEntryCapped(zip, entry)
            if (DexStringPool.looksLikeDex(bytes)) {
                out += DexStringPool.read(bytes, minLen = 3, limit = 200_000)
            }
        }
        synchronized(dexStringCache) {
            if (dexStringCache.size >= 4) {
                dexStringCache.remove(dexStringCache.keys.first())
            }
            dexStringCache[key] = out
        }
        return out
    }

    private fun strings(apk: File, args: JSONObject): JSONObject {
        val name = args.str("entry").trim()
        if (name.isEmpty() || name.startsWith('/') || name.split('/').any { it == ".." }) {
            return err(
                "INVALID_ARGUMENT",
                "read/strings 动作必须传 entry（APK 内的合法文件路径，如 classes.dex / resources.arsc）。" +
                    "不确定条目名时先调 apk_archive(action=list) 查看；未传 entry 而非路径非法时填 entry 即可",
                "entry", name,
            )
        }
        val minLen = args.intValue("minLen", 4).coerceIn(3, 64)
        val limit = args.intValue("limit", DEFAULT_STRING_LIMIT).coerceIn(1, MAX_STRING_LIMIT)
        val query = args.str("query").trim()
        return runCatching {
            ApkZipCache.shared.withZip(apk) { zip ->
                val entry = zip.getEntry(name) ?: return@withZip err("ENTRY_NOT_FOUND", "APK 内不存在条目: $name", "entry", name)
                if (entry.isDirectory) return@withZip err("INVALID_ARGUMENT", "entry 必须是文件，不能是目录", "entry", name)
                // DEX 走字符串池直读（2026-09-19 复测 DEF-11）：字节扫串对 dex
                // 只会命中 id 表噪音（真实字符串在 data 区，顺序扫永远到不了）。
                if (name.endsWith(".dex", ignoreCase = true)) {
                    val bytes = readZipEntryCapped(zip, entry)
                    if (DexStringPool.looksLikeDex(bytes)) {
                        val pool = DexStringPool.read(bytes, minLen, limit, query)
                        return@withZip ok(
                            JSONObject()
                                .put("tool", "apk_archive")
                                .put("action", "strings")
                                .put("path", apk.absolutePath)
                                .put("entry", name)
                                .put("source", "dex_string_pool")
                                .put("minLen", minLen)
                                .put("limit", limit)
                                .put("query", query)
                                .put("returned", pool.size)
                                .put("truncated", pool.size >= limit)
                                .put("strings", JSONArray(pool)),
                        )
                    }
                }
                val values = LinkedHashSet<String>()
                fun add(value: StringBuilder) {
                    if (value.length >= minLen && values.size < limit) {
                        val text = value.toString().take(512)
                        if (query.isEmpty() ||
                            text.contains(query, ignoreCase = true)
                        ) {
                            values += text
                        }
                    }
                    value.clear()
                }
                zip.getInputStream(entry).use { input ->
                    val buffer = ByteArray(64 * 1024)
                    val ascii = StringBuilder()
                    val utf16 = StringBuilder()
                    var lowByte = -1
                    while (values.size < limit) {
                        val count = input.read(buffer)
                        if (count <= 0) break
                        for (index in 0 until count) {
                            val value = buffer[index].toInt() and 0xff
                            if (value in 0x20..0x7e) ascii.append(value.toChar()) else add(ascii)
                            if (lowByte < 0) {
                                lowByte = value
                            } else {
                                if (value == 0 && lowByte in 0x20..0x7e) utf16.append(lowByte.toChar()) else add(utf16)
                                lowByte = -1
                            }
                        }
                    }
                    add(ascii)
                    add(utf16)
                }
                ok(
                    JSONObject()
                        .put("tool", "apk_archive")
                        .put("action", "strings")
                        .put("path", apk.absolutePath)
                        .put("entry", name)
                        // 非 DEX 条目仍是顺序字节扫串（stored 文本/二进制条目适用）；
                        // 如实标注来源，调用方据此判断可信度。
                        .put("source", "byte_scan")
                        .put("minLen", minLen)
                        .put("limit", limit)
                        .put("query", query)
                        .put("returned", values.size)
                        .put("truncated", values.size >= limit)
                        .put("strings", JSONArray(values.toList())),
                )
            }
        }.getOrElse { error ->
            archiveError(error, "无法读取 APK 条目")
        }
    }

    private fun certificateJson(certificate: X509Certificate): JSONObject = JSONObject()
        .put("subject", certificate.subjectX500Principal.name)
        .put("issuer", certificate.issuerX500Principal.name)
        .put("serialNumber", certificate.serialNumber.toString(16).uppercase(Locale.ROOT))
        .put("signatureAlgorithm", certificate.sigAlgName)
        .put("publicKeyAlgorithm", certificate.publicKey.algorithm)
        .put("validFrom", certificate.notBefore.time)
        .put("validTo", certificate.notAfter.time)
        .put("sha256", fingerprint(certificate, "SHA-256"))
        .put("sha1", fingerprint(certificate, "SHA-1"))

    private fun fingerprint(certificate: X509Certificate, algorithm: String): String =
        MessageDigest.getInstance(algorithm).digest(certificate.encoded)
            .joinToString(":") { "%02X".format(it) }

    private fun isText(bytes: ByteArray): Boolean {
        if (bytes.isEmpty() || bytes.any { it == 0.toByte() }) return false
        val printable = bytes.count { byte ->
            val value = byte.toInt() and 0xff
            value in 0x09..0x0d || value in 0x20..0x7e || value >= 0x80
        }
        return printable * 5 >= bytes.size * 4
    }

    private fun skipFully(input: InputStream, offset: Long) {
        var skipped = 0L
        while (skipped < offset) {
            val count = input.skip(offset - skipped)
            if (count > 0) {
                skipped += count
            } else if (input.read() == -1) {
                break
            } else {
                skipped++
            }
        }
    }

    private fun readUpTo(input: InputStream, size: Int): ByteArray {
        val output = ByteArray(size)
        var offset = 0
        while (offset < size) {
            val count = input.read(output, offset, size - offset)
            if (count <= 0) break
            offset += count
        }
        return if (offset == size) output else output.copyOf(offset)
    }
}
