package zhou.solab.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Perf M6：Rizin JNI 体积闸门的边界单测。只覆盖纯函数判定
 * [exceedsRizinSizeGuard]；整条工具链（EngineRuntime + JNI）无法在
 * 本地单测容器里实例化，编译与行为验证留待最终云构建。
 */
class RizinSizeGuardTest {
    @Test
    fun guardLimitIsEightMiB() {
        assertEquals(8 * 1024 * 1024, MAX_RZ_ANALYZE_BYTES)
    }

    @Test
    fun sizeAtLimitPasses() {
        assertFalse(exceedsRizinSizeGuard(MAX_RZ_ANALYZE_BYTES))
    }

    @Test
    fun sizeOneByteOverLimitIsRefused() {
        assertTrue(exceedsRizinSizeGuard(MAX_RZ_ANALYZE_BYTES + 1))
    }

    @Test
    fun smallSoPasses() {
        // libpairipcore.so 约 608 KiB：闸门下仍可正常分析。
        assertFalse(exceedsRizinSizeGuard(608 * 1024))
    }

    @Test
    fun largeFlutterSoIsRefused() {
        // libapp.so / libflutter.so 30–100 MiB：闸门下拒绝，不再进 JNI。
        assertTrue(exceedsRizinSizeGuard(50 * 1024 * 1024))
    }
}
