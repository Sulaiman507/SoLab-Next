package zhou.solab

import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import zhou.solab.tools.AssetDownloader

/**
 * 审计 F5：AssetDownloader.validateUrl 必须委托给 UrlTargetGuard（单一事实
 * 来源）。旧实现只解析单个地址且不拆 IPv4-mapped/6to4/NAT64、不拦
 * CGNAT/TEST-NET/192.0.0.0/24/198.18/15、不拦 .local / .internal 后缀。
 *
 * 全部用字面量 IP/后缀/协议断言，不依赖 DNS。
 */
class AssetDownloaderValidateUrlTest {
    @Test
    fun rejectsV4MappedLoopback() {
        assertNotNull(
            AssetDownloader.validateUrl("http://[::ffff:127.0.0.1]/x"),
        )
    }

    @Test
    fun rejectsCgnatAndTestNets() {
        assertNotNull(AssetDownloader.validateUrl("http://100.64.0.1/x"))
        assertNotNull(AssetDownloader.validateUrl("http://192.0.2.1/x"))
        assertNotNull(AssetDownloader.validateUrl("http://198.51.100.1/x"))
        assertNotNull(AssetDownloader.validateUrl("http://203.0.113.1/x"))
        assertNotNull(AssetDownloader.validateUrl("http://192.0.0.1/x"))
        assertNotNull(AssetDownloader.validateUrl("http://198.18.0.1/x"))
    }

    @Test
    fun rejectsLoopbackPrivateAndLinkLocal() {
        assertNotNull(AssetDownloader.validateUrl("http://127.0.0.1/x"))
        assertNotNull(AssetDownloader.validateUrl("http://192.168.1.1/x"))
        assertNotNull(AssetDownloader.validateUrl("http://10.0.0.1/x"))
        assertNotNull(AssetDownloader.validateUrl("http://169.254.169.254/x"))
        assertNotNull(AssetDownloader.validateUrl("http://[::1]/x"))
    }

    @Test
    fun rejectsBlockedSuffixes() {
        assertNotNull(AssetDownloader.validateUrl("http://example.local/x"))
        assertNotNull(AssetDownloader.validateUrl("http://example.internal/x"))
        assertNotNull(AssetDownloader.validateUrl("http://localhost/x"))
    }

    @Test
    fun rejectsNonHttpSchemes() {
        assertNotNull(AssetDownloader.validateUrl("ftp://93.184.216.34/x"))
        assertNotNull(AssetDownloader.validateUrl("file:///etc/passwd"))
    }

    @Test
    fun acceptsPublicLiteralIp() {
        assertNull(AssetDownloader.validateUrl("https://93.184.216.34/x"))
        assertNull(AssetDownloader.validateUrl("http://8.8.8.8/x"))
    }
}
