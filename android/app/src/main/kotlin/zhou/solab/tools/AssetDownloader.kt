package zhou.solab.tools

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * 按需下载可选资源，落 externalFilesDir/assets/ 供运行时使用。
 *
 * 安全约束（Mimosa）：
 *  - 仅允许 http/https 协议；
 *  - 发请求前校验 host：交给 UrlTargetGuard（单一事实来源）——拒绝
 *    localhost / 环回 / 链路本地 / 站点私有 / 保留地址，解析出的每个
 *    地址都必须是公网地址（含 IPv4-mapped/6to4/NAT64 拆包判定）。
 *  - 下载必须提供非空 SHA-256 并校验通过（期望值不匹配即删除并报错），
 *    原子落盘；空 SHA 直接拒绝，不再跳过校验。
 */
// M-13/M-12（阶段 5 批次 4）：重定向 https->http 降级直接拒绝
// （UrlTargetGuard.redirectDowngradeReason，在目标 DNS 校验之前判定）。
// DNS rebinding TOCTOU 仍是残余风险，见 UrlTargetGuard 头部说明：
// 强制 SHA-256 限制的是内容替换，不是 SSRF 请求本身——不要把
// “有 SHA”读成“重绑定无害”。
object AssetDownloader {

    private const val MAX_DOWNLOAD_BYTES = 128L * 1024 * 1024

    /** 下载资源目录（externalFilesDir/assets）。 */
    fun assetDir(context: Context): File =
        File(context.getExternalFilesDir(null) ?: context.filesDir, "assets").apply { mkdirs() }

    /**
     * 只接受纯文件名。`File(dir, name)` 会按 `..` 逐级上跳，此前调用方可让
     * 下载物（或探测的目标）落到 assets 目录之外任意可写位置。
     */
    private fun safeName(raw: String): String? {
        val name = raw.trim()
        if (name.isEmpty() || name == "." || name == "..") return null
        if (name != File(name).name) return null
        return name
    }

    /** 已下载的库/资源文件（不存在或名字非法返回 null）。 */
    fun assetFile(context: Context, name: String): File? {
        val safe = safeName(name) ?: return null
        val f = File(assetDir(context), safe)
        return if (f.isFile && f.length() > 0) f else null
    }

    fun status(context: Context, names: List<String>): JSONObject {
        val items = JSONArray()
        names.forEach { name ->
            val f = assetFile(context, name)
            items.put(JSONObject()
                .put("name", name)
                .put("downloaded", f != null)
                .put("size", f?.length() ?: 0L)
                .put("path", f?.absolutePath ?: JSONObject.NULL))
        }
        return ok(JSONObject().put("tool", "asset_download").put("action", "status").put("items", items))
    }

    /** 下载并校验。返回错误信封（成功返回 null）。 */
    fun download(context: Context, url: String, name: String, sha256: String): JSONObject? {
        val validateErr = validateUrl(url)
        if (validateErr != null) return err("INVALID_URL", validateErr, "url", url)

        // 审计 F5：sha256 为空时旧实现直接跳过完整性校验——经 http 下到的
        // 任意内容都会落进 runtimes 自动发现的 assets 目录，等于是未认证
        // 的供应链写入。Frida gadget 等第一方流程本来就传 SHA；模型侧
        // asset_download 必须同时提供 SHA，否则拒绝。
        if (sha256.isBlank()) {
            return err(
                "SHA256_REQUIRED",
                "asset_download 必须提供 sha256（空值会跳过完整性校验）",
                "url",
                url,
                "name" to name,
            )
        }

        val safe = safeName(name)
            ?: return err(
                "INVALID_ARGUMENT",
                "name 必须是纯文件名（不含路径分隔符或 ..）",
                "name",
                name,
            )
        val target = File(assetDir(context), safe)
        val tmp = File(assetDir(context), "$safe.tmp-${System.nanoTime()}")
        return try {
            // 安全审查（2026-12-05）：不再自动跟随重定向。validateUrl 只校验了
            // 原始 URL，instanceFollowRedirects=true 会让一个合法的公网 URL
            // 302 到环回/私网地址（SSRF）。改为手动跟随：每跳重新过 validateUrl，
            // 上限 5 跳。
            var currentUrl = url
            var conn: HttpURLConnection
            var redirects = 0
            while (true) {
                val hop = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 15_000
                    readTimeout = 120_000
                    instanceFollowRedirects = false
                    requestMethod = "GET"
                }
                val hopStatus = hop.responseCode
                if (hopStatus in 300..399) {
                    val loc = hop.getHeaderField("Location")
                    hop.disconnect()
                    if (loc.isNullOrBlank()) {
                        return err(
                            "DOWNLOAD_FAILED",
                            "HTTP $hopStatus 重定向缺少 Location 头",
                            "url",
                            currentUrl,
                            "httpStatus" to hopStatus,
                        )
                    }
                    if (++redirects > 5) {
                        return err(
                            "DOWNLOAD_FAILED",
                            "重定向超过 5 跳，已中止",
                            "url",
                            url,
                            "lastUrl" to currentUrl,
                        )
                    }
                    val next = runCatching { URL(URL(currentUrl), loc).toString() }
                        .getOrNull()
                        ?: return err(
                            "INVALID_URL",
                            "重定向目标无法解析",
                            "url",
                            currentUrl,
                            "location" to loc,
                        )
                    // M-13：先判降级再做 DNS 校验——降级目标连解析都不该
                    // 发生（解析本身就是对攻击者域名的请求）。
                    val downgradeErr = zhou.solab.engine.UrlTargetGuard
                        .redirectDowngradeReason(URL(currentUrl), URL(next))
                    if (downgradeErr != null) {
                        return err(
                            "HTTPS_DOWNGRADE_BLOCKED",
                            downgradeErr,
                            "url",
                            next,
                            "redirectFrom" to currentUrl,
                            "hint" to "服务器把 https 重定向到了 http，已拒绝跟随。" +
                                "请改用 https 直链；确需 http 时由调用方显式以 http URL 发起（SHA 校验仍强制）。",
                        )
                    }
                    val revalidateErr = validateUrl(next)
                    if (revalidateErr != null) {
                        return err(
                            "INVALID_URL",
                            "重定向目标未通过安全校验: $revalidateErr",
                            "url",
                            next,
                            "redirectFrom" to currentUrl,
                        )
                    }
                    currentUrl = next
                    continue
                }
                conn = hop
                break
            }
            // v6 D8 / F-29：失败要带**可诊断证据**——此前 HTTP 状态只在文案里、
            // Content-Length 与响应首字节完全没有，导致把「下到截断页/超时页」
            // 误判成 ABI 不匹配。状态码/长度进结构化 diagnostics。
            val status = conn.responseCode
            if (status !in 200..299) {
                // m-52: disconnect on the non-2xx early return.
                val failed = err(
                    "DOWNLOAD_FAILED",
                    "HTTP $status",
                    "url",
                    url,
                    "httpStatus" to status,
                    "contentLength" to conn.contentLengthLong,
                    "contentType" to (conn.contentType ?: ""),
                    "finalUrl" to currentUrl,
                )
                runCatching { conn.errorStream?.close() }
                conn.disconnect()
                return failed
            }
            if (conn.contentLengthLong > MAX_DOWNLOAD_BYTES) {
                conn.disconnect()
                return err(
                    "DOWNLOAD_TOO_LARGE",
                    "资源超过 ${MAX_DOWNLOAD_BYTES / 1024 / 1024}MiB 上限",
                    "url",
                    url,
                    "httpStatus" to status,
                    "contentLength" to conn.contentLengthLong,
                )
            }
            val digest = MessageDigest.getInstance("SHA-256")
            conn.inputStream.use { input ->
                tmp.outputStream().use { out ->
                    val buf = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val n = input.read(buf)
                        if (n < 0) break
                        total += n
                        if (total > MAX_DOWNLOAD_BYTES) throw IllegalStateException("下载超过大小上限")
                        digest.update(buf, 0, n)
                        out.write(buf, 0, n)
                    }
                }
            }
            conn.disconnect()
            val actual = digest.digest().joinToString("") { "%02x".format(it) }
            if (sha256.isNotBlank() && !actual.equals(sha256, ignoreCase = true)) {
                val head = runCatching {
                    tmp.inputStream().use { it.readNBytes(4) }.joinToString(" ") { b -> "%02x".format(b) }
                }.getOrDefault("")
                tmp.delete()
                return err(
                    "SHA256_MISMATCH",
                    "SHA-256 校验失败：期望 $sha256，实际 $actual",
                    "url",
                    url,
                    "expectedSha256" to sha256,
                    "actualSha256" to actual,
                    "actualSize" to (conn.contentLengthLong.takeIf { it >= 0 } ?: -1L),
                    "first4Hex" to head,
                    "hint" to "首个 4 字节若是 3c 21 44 4f（<!DO）或 7b 22（JSON）等文本开头，" +
                        "说明下到的是错误页而不是二进制载荷（比对 ABI 之前先看这几位）。",
                )
            }
            // m-53: atomic replace without deleting the previous good
            // copy first; a crash mid-finalize keeps the old asset.
            try {
                java.nio.file.Files.move(
                    tmp.toPath(), target.toPath(),
                    java.nio.file.StandardCopyOption.ATOMIC_MOVE,
                    java.nio.file.StandardCopyOption.REPLACE_EXISTING,
                )
            } catch (_: java.nio.file.AtomicMoveNotSupportedException) {
                java.nio.file.Files.move(
                    tmp.toPath(), target.toPath(),
                    java.nio.file.StandardCopyOption.REPLACE_EXISTING,
                )
            }
            null
        } catch (e: Exception) {
            val partialSize = runCatching { tmp.length() }.getOrDefault(0L)
            val head = runCatching {
                tmp.inputStream().use { it.readNBytes(4) }.joinToString(" ") { b -> "%02x".format(b) }
            }.getOrDefault("")
            tmp.delete()
            err(
                "DOWNLOAD_FAILED",
                "下载失败: ${e.message ?: e.javaClass.simpleName}",
                "url",
                url,
                "exceptionType" to e.javaClass.simpleName,
                "partialBytes" to partialSize,
                "first4Hex" to head,
            )
        }
    }

    /**
     * URL 安全校验（Mimosa 约束）：
     * 仅 http/https；其余全部交给 UrlTargetGuard（单一事实来源）——
     * 审计 F5：旧实现只解析单个地址（InetAddress.getByName），且不拆
     * IPv4-mapped/6to4/NAT64、不拦 CGNAT/TEST-NET/192.0.0.0/24/
     * 198.18/15、不拦 .local / .internal 后缀；公私混合解析只要首个是公网
     * 就放行，连接却可能用上私有地址。
     */
    fun validateUrl(raw: String): String? {
        val url = runCatching { URL(raw.trim()) }.getOrNull()
            ?: return "URL 格式错误"
        if (url.protocol !in setOf("http", "https")) return "仅支持 http/https 协议"
        return zhou.solab.engine.UrlTargetGuard.rejectReason(url)
    }
}
