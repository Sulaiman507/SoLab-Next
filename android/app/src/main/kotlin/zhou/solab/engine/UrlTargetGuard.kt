package zhou.solab.engine

import java.net.InetAddress
import java.net.URL

/**
 * 下载目标守卫（SSRF 防护）。
 *
 * `so_analyze` 的 `open_url` 会把远端文件抓到设备上再解析。这类由设备发起的
 * 请求如果不校验目标，就能被指向只在网络内部可达的地址：127.0.0.1（本机上
 * 其他服务）、10.x/192.168.x/172.16-31（局域网设备）、169.254.169.254（云元
 * 数据）、以及 ::1 / fc00::/7 等 IPv6 内网段。
 *
 * 守卫分两层：
 * 1. **主机名层**（无需 DNS）：本机名、元数据服务名、内网后缀直接拒；
 * 2. **地址层**：解析出的每个地址都必须是公网地址——既防 DNS 把公网域名解析
 *    到内网，也防 `::ffff:127.0.0.1` 这类 IPv4-mapped IPv6 绕过。
 *
 * 重定向必须逐跳复用本守卫：302 跳到内网是这类接口最常见的绕过手法。
 */
// M-12 残余风险（DNS rebinding TOCTOU，未关闭，如实记录）：
// 本守卫用 InetAddress.getAllByName 解析并判定，之后 HttpURLConnection
// 连接时**再次独立解析**同一主机名。攻击者控制的域名可用 TTL=0 让两次
// 解析给出不同答案：校验时全是公网地址，连接时变成内网地址，请求仍会
// 打到内网服务。本守卫**不**声称防住这种重绑定。
// 为什么不做 IP 固定（pinning）：把连接钉到已校验 IP 需要自备
// SSLSocketFactory（按 IP 建连 + 手工 SNI + 按主机名验证书），并绕过
// 系统代理、Happy Eyeballs 与连接复用；Android/Conscrypt 下无设备实测
// 极易把正常 HTTPS 下载打坏。连接后复查 DNS 也关不掉窗口：请求已经
// 发出，复查只能决定是否消费响应，挡不住 SSRF 请求本身。故当前取舍是
// 文档化残余风险，而非假装已修复。缓解边界要说清：asset_download 的
// 强制 SHA-256 只能限制内容替换（下到的东西换不掉），限制不了请求打到
// 内网这一 SSRF 本身；open_url 连 SHA 都没有。IP 字面量 URL 无此窗口
// （无 DNS 可重绑定）。若将来 asset_download 开始接受不可信来源的 URL，
// 应重新评估 IP 固定并在真机上验证 HTTPS 全链路。
internal object UrlTargetGuard {
    private val blockedHosts = setOf(
        "localhost",
        "localhost.localdomain",
        "ip6-localhost",
        "ip6-loopback",
        "metadata",
        "metadata.google.internal",
        "instance-data",
    )
    private val blockedSuffixes = listOf(".localhost", ".local", ".internal", ".home.arpa")

    // M-13：https 重定向到 http 是降级——传输加密与服务端身份校验在
    // 这一跳之后全部消失，中间人可读可改后续内容（asset_download 有
    // SHA 兜底内容替换，但下载本身已暴露且可被劫持/阻断；open_url 无
    // SHA，内容可直接替换）。逐跳跟随重定向的调用方必须在跟随前过
    // 本判定，且要在目标 DNS 校验之前（降级目标连解析都不该发生）。
    // 初始 URL 本身是 http 不在此列：那是调用方显式选择，由各工具
    // 自己的约束决定（asset_download 靠强制 SHA）。
    // 返回 null 表示放行；否则返回拒绝原因。
    fun redirectDowngradeReason(from: URL, to: URL): String? {
        // java.net.URL 已把 protocol 归一为小写，大写 HTTPS 绕不过。
        if (from.protocol == "https" && to.protocol == "http") {
            return "禁止 https 重定向降级到 http：$from -> $to"
        }
        return null
    }

    /** 返回 null 表示放行；否则返回拒绝原因（中文，直接进工具错误消息）。 */
    fun rejectReason(url: URL): String? = rejectReason(url.host)

    fun rejectReason(rawHost: String?): String? {
        var host = rawHost?.trim()?.removeSuffix(".")?.lowercase().orEmpty()
        // IPv6 字面量在 URL.host 里带方括号（`[::1]`），先剥掉再判定/解析。
        if (host.startsWith("[") && host.endsWith("]")) host = host.substring(1, host.length - 1)
        if (host.isEmpty()) return "URL 缺少主机名"
        if (host in blockedHosts || blockedSuffixes.any { host.endsWith(it) }) {
            return "禁止访问本机/内网主机：$host"
        }
        val addresses = runCatching { InetAddress.getAllByName(host) }.getOrNull()
        if (addresses.isNullOrEmpty()) return "无法解析主机：$host"
        addresses.firstOrNull { !isPublicAddress(it) }?.let {
            return "禁止访问非公网地址：${it.hostAddress}（本机/环回/私有/保留网段）"
        }
        return null
    }

    /** 公网可达判定：排除环回、私有、链路本地、组播与保留网段。 */
    fun isPublicAddress(address: InetAddress): Boolean {
        if (address.isAnyLocalAddress ||
            address.isLoopbackAddress ||
            address.isLinkLocalAddress ||
            address.isSiteLocalAddress ||
            address.isMulticastAddress
        ) {
            return false
        }
        return when (address.address.size) {
            4 -> isPublicIpv4(address.address)
            16 -> isPublicIpv6(address.address)
            else -> false
        }
    }

    private fun isPublicIpv4(bytes: ByteArray): Boolean {
        val a = bytes[0].toInt() and 0xff
        val b = bytes[1].toInt() and 0xff
        val c = bytes[2].toInt() and 0xff
        // F14: embedded-IPv4 paths (mapped/6to4/NAT64/Teredo) reach this
        // check without InetAddress site-local/loopback pre-checks on the
        // embedded address, so private/loopback ranges are named here too.
        return !(a == 0 || // 0.0.0.0/8 本网络
            a == 10 || // 10.0.0.0/8 private
            a == 127 || // 127.0.0.0/8 loopback
            (a == 172 && b in 16..31) || // 172.16.0.0/12 private
            (a == 192 && b == 168) || // 192.168.0.0/16 private
            (a == 169 && b == 254) || // 169.254.0.0/16 link-local/metadata
            (a == 100 && b in 64..127) || // 100.64/10 CGNAT
            (a == 192 && b == 0 && c == 0) || // 192.0.0/24 保留
            (a == 192 && b == 0 && c == 2) || // TEST-NET-1
            (a == 192 && b == 88 && c == 99) || // 6to4 relay anycast
            (a == 198 && (b == 18 || b == 19)) || // 198.18/15 基准测试
            (a == 198 && b == 51 && c == 100) || // TEST-NET-2
            (a == 203 && b == 0 && c == 113) || // TEST-NET-3
            a >= 240) // 240/4 保留（含 255.255.255.255）
    }

    private fun isPublicIpv6(bytes: ByteArray): Boolean {
        val first = bytes[0].toInt() and 0xff
        if (first and 0xfe == 0xfc) return false // fc00::/7 唯一本地地址
        val second = bytes[1].toInt() and 0xff
        if (first == 0xfe && (second and 0xc0) == 0x80) return false // fe80::/10
        // IPv4-mapped ::ffff:a.b.c.d 交回 v4 判定，否则可借它绕过内网检查。
        val v4Mapped = bytes[10] == 0xff.toByte() && bytes[11] == 0xff.toByte() &&
            (0 until 10).all { bytes[it] == 0.toByte() }
        if (v4Mapped) return isPublicIpv4(bytes.copyOfRange(12, 16))
        // B17：6to4（2002::/16，内嵌 IPv4 在字节 2..5）与 NAT64（64:ff9b::/96，内嵌
        // IPv4 在末 4 字节）同样把 IPv4 装进 IPv6，必须交回 v4 判定，否则
        // 2002:7f00:1:: / 64:ff9b::7f00:1 之类能绕过内网检查。
        if (first == 0x20 && second == 0x02) return isPublicIpv4(bytes.copyOfRange(2, 6))
        val nat64 = first == 0x00 && second == 0x64 && bytes[2] == 0xff.toByte() &&
            bytes[3] == 0x9b.toByte() && (4 until 12).all { bytes[it] == 0.toByte() }
        if (nat64) return isPublicIpv4(bytes.copyOfRange(12, 16))
        // F14: local-use NAT64 64:ff9b:1::/48 embeds the IPv4 in the last
        // 32 bits, same as the well-known prefix above.
        val nat64LocalUse = first == 0x00 && second == 0x64 &&
            bytes[2] == 0xff.toByte() && bytes[3] == 0x9b.toByte() &&
            bytes[4] == 0x00.toByte() && bytes[5] == 0x01.toByte()
        if (nat64LocalUse) return isPublicIpv4(bytes.copyOfRange(12, 16))
        // F14: Teredo 2001::/32 embeds the client IPv4 XOR-obfuscated in
        // the last 32 bits; judge the embedded address.
        if (first == 0x20 && second == 0x01 &&
            bytes[2] == 0x00.toByte() && bytes[3] == 0x00.toByte()
        ) {
            return isPublicIpv4(
                byteArrayOf(
                    (bytes[12].toInt() xor 0xff).toByte(),
                    (bytes[13].toInt() xor 0xff).toByte(),
                    (bytes[14].toInt() xor 0xff).toByte(),
                    (bytes[15].toInt() xor 0xff).toByte(),
                ),
            )
        }
        // IPv4 兼容地址 ::a.b.c.d（已弃用）：前 12 字节全 0，一律不当公网。
        if ((0 until 12).all { bytes[it] == 0.toByte() }) return false
        return true
    }
}
