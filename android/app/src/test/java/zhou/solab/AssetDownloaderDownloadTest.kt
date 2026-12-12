package zhou.solab

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import zhou.solab.tools.AssetDownloader

/**
 * 审计 F5：asset_download 必须提供非空 SHA-256，否则直接拒绝
 *（SHA256_REQUIRED）——空值时旧实现跳过完整性校验，未认证内容会落进
 * runtimes 自动发现的 assets 目录。
 *
 * SHA 检查在任何网络/文件操作之前，所以本测试不触网、不写盘。
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], manifest = Config.NONE)
class AssetDownloaderDownloadTest {
    @Test
    fun blankSha256IsRejectedBeforeAnyDownload() {
        val context = RuntimeEnvironment.getApplication()
        val error = AssetDownloader.download(
            context,
            "https://93.184.216.34/x.bin",
            "test.bin",
            "",
        )
        assertNotNull(error)
        assertEquals(
            "SHA256_REQUIRED",
            error!!.getJSONObject("error").optString("code"),
        )
    }

    @Test
    fun whitespaceOnlySha256IsRejected() {
        val context = RuntimeEnvironment.getApplication()
        val error = AssetDownloader.download(
            context,
            "https://93.184.216.34/x.bin",
            "test.bin",
            "   ",
        )
        assertNotNull(error)
        assertEquals(
            "SHA256_REQUIRED",
            error!!.getJSONObject("error").optString("code"),
        )
    }
}
