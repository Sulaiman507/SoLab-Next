package zhou.solab.tools

import java.util.concurrent.CancellationException

/**
 * 全局任务取消令牌：AI 对话停止 / 显式 cancelTask 时置位，
 * 长任务（DEX 分析、SO 分析、jadx 等）在检查点抛 CancellationException，
 * 由通道层转为 TASK_CANCELLED 结构化错误。
 *
 * Perf M5（2026-11-25）：旧实现是单个 @Volatile cancelled 标志，且
 * runAsync 在每次工具调用入口都调 reset()——用户点停止后，任何并发工具
 * （MCP 客户端、另一条子代理路径）一启动就把标志清掉，正在跑的长任务在
 * 下一个 check() 处继续执行，强制停止失效。现改为代际（generation）设计：
 *
 * - cancel() 只标记当前代际为已取消；check() 只对同一代际的调用抛异常。
 * - reset() 推进到新代际（旧代际的取消标记随之失效），但只允许在真正的
 *   顶层边界调用：Dart 侧新一轮 agent 对话开始时调通道方法 "beginTask"，
 *   或本代际的全部调用排空时自动推进（见 endInvocation）。
 * - 每个工具调用在入口调 beginInvocation()、在 finally 里调
 *   endInvocation()（runAsync / executeHeavy）；排空瞬间若有未处理的取消，
 *   自动推进代际——停止被“确认”后，后来的工具不再天生被取消。
 *
 * 正确性：
 * (1) 点停止后取消当前代际：已在跑的工具在下一个 check() 抛异常；停止后
 *     才启动的并发工具同属被取消的代际，同样在 check() 处打断，不会把
 *     标志洗掉（因为 reset 已不在每次调用入口）。
 * (2) 停止确认后不误伤：代际只在“排空”或显式 beginTask 时推进；新一轮
 *     的工具属于新代际，check() 不抛。
 * 已知局限：令牌仍是进程级全局的——多会话并发共享同一代际（旧实现亦然），
 * 按会话隔离需要 Dart 侧传入会话 id，目前没有这条管线；不在本次修复范围。
 * 另：停止时若恰好没有任何工具在跑，下一个工具会吃到一次 TASK_CANCELLED
 * （它属于被取消的代际），随后代际推进、重试即成功——自愈，不挂死。
 */
object TaskCancel {
    @Volatile
    private var generation = 0

    /** 被取消的代际；-1 表示当前没有待处理的取消。 */
    @Volatile
    private var cancelledGeneration = -1

    /** 当前代际内正在执行的工具调用数（runAsync / executeHeavy 登记）。 */
    @Volatile
    private var activeInvocations = 0

    /**
     * 推进到新代际：旧代际的取消标记失效。
     * 只在真正的顶层边界调用——Dart 侧新一轮 agent 对话开始（通道方法
     * "beginTask"）——绝不在每次工具调用入口调用。调用方须保证上一轮已
     * 结束（无在途工具），否则在途工具会随代际推进而逃过取消（排空自动
     * 推进已覆盖并发停止的常见情形）。
     */
    @Synchronized
    fun reset() {
        generation++
    }

    /** 取消当前代际：标记后，该代际内所有调用在下一个 check() 处打断。 */
    @Synchronized
    fun cancel() {
        cancelledGeneration = generation
    }

    val isCancelled: Boolean get() = cancelledGeneration == generation

    /** 检查点：当前代际已取消则抛 CancellationException。 */
    fun check() {
        if (cancelledGeneration == generation) throw CancellationException("task cancelled")
    }

    /** 工具调用入口登记（runAsync / executeHeavy 在执行器线程内调用）。 */
    @Synchronized
    fun beginInvocation() {
        activeInvocations++
    }

    /**
     * 工具调用出口登记（必须在 finally 里调用，与 beginInvocation 配对）。
     * 排空瞬间若本代际有未处理的取消，自动推进代际——被停止的那一轮已彻底
     * 结束，后来的工具不再天生被取消。
     */
    @Synchronized
    fun endInvocation() {
        if (activeInvocations > 0) activeInvocations--
        if (activeInvocations == 0 && cancelledGeneration == generation) {
            generation++
        }
    }
}
