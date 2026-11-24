import 'package:flutter_test/flutter_test.dart';
import 'package:solab/core/services/local_tools/local_tool_names.dart';
import 'package:solab/core/services/local_tools/local_tool_registry.dart';
import 'package:solab/features/solab_apk/analyzer/analyzer_tools.dart';
import 'package:solab/features/solab_apk/services/apk_task_router.dart';

/// 轨道-工具覆盖守卫（run_task_command 事故的通用化拦截）。
///
/// 背景：tier2 工具曾有两条声明来源——① route_task 返回的 preferredTools；
/// ② ToolRouter.tier2ByTrack。2026-11-24 审计 M4 删掉了 ToolExpansion 与
/// tier2ByTrack（死代码）：如今只有一条活路——LocalToolsService
/// .buildToolDefinitions 按 localToolIds 声明，轨道推荐是模型发现工具的
/// 索引。本守卫保证：① 每个 tier2 工具至少被一条轨道推荐（否则端内 Agent
/// 永远收不到它的声明）；② 轨道推荐里没有 registry 之外的幽灵名。
void main() {
  /// 拼接触发全部轨道的关键词（与 apk_task_router 的关键词组一一对应；
  /// 新增轨道时在此补触发词，守卫会因覆盖缺口自动红）。
  const allTrackGoal =
      '广告 会员 抓包 加密 加固 组件 权限 精简 签名 逆向 字段定位 反编译 '
      '混淆 flutter libapp blutter .so so文件 native elf 动态库 '
      '文件管理 文件操作 解压 压缩 zip 工作目录';

  final route = ApkTaskRouter.route(allTrackGoal);
  final tracks = (route['tracks'] as List).cast<Map<String, dynamic>>();
  final recommendedTools = <String>{
    for (final track in tracks)
      ...(track['preferredTools'] as List).cast<String>(),
  };

  test('触发词覆盖全部轨道（防关键词漂移导致守卫失明）', () {
    // 轨道数量下限：当前 12 条（含文件操作兜底轨道）。新增轨道会抬高
    // 实际数量，但若关键词改动导致触发数跌破此下限，说明守卫已失明。
    expect(tracks.length, greaterThanOrEqualTo(12), reason: '触发词覆盖的轨道数');
  });

  test('每个 tier2 工具至少被一条轨道推荐', () {
    final tier2 = LocalToolRegistry.specs
        .where((spec) => spec.tiers.contains(LocalToolTier.tier2))
        .map((spec) => spec.name)
        .toSet();
    // 2026-11-24 审计 M4：三件任务生命周期工具（verify_apk /
    // collect_delivery / workspace_cleanup）此前只靠已删除的 tier2ByTrack
    // 第二来源覆盖——它们由任务运行时协议驱动（推进/交付/清理），声明经
    // localToolIds 直接下发，不需要轨道发现；轨道推荐里硬塞它们是假推荐。
    const runtimeLifecycleTools = <String>{
      'verify_apk',
      'collect_delivery',
      'workspace_cleanup',
    };
    final uncovered =
        tier2.difference(recommendedTools).difference(runtimeLifecycleTools);
    expect(
      uncovered,
      isEmpty,
      reason:
          'tier2 工具未被任何轨道推荐——端内 Agent 将永远收不到它的声明'
          '（run_task_command 事故模式）',
    );
  });

  test('轨道推荐无 registry 之外的幽灵名', () {
    final registered = LocalToolRegistry.specs.map((spec) => spec.name).toSet()
      // analyzer.* 不走 LocalToolRegistry，是合法内生名，不算幽灵。
      ..addAll(const <String>[
        AnalyzerToolNames.open,
        AnalyzerToolNames.globalSearch,
        AnalyzerToolNames.fieldUsage,
        AnalyzerToolNames.businessState,
      ]);
    final ghosts = recommendedTools.difference(registered);
    expect(
      ghosts,
      isEmpty,
      reason: '轨道 preferredTools 含未注册工具名（拼写漂移/改名残留）',
    );
  });

  test('run_task_command 在字段定位主轨道的推荐里（回归锁）', () {
    final memberTrack = tracks.firstWhere(
      (track) => track['name'] == 'Premium & detection',
    );
    final reverseTrack = tracks.firstWhere(
      (track) => track['name'] == 'Reverse engineering & obfuscation locating',
    );
    expect(
      (memberTrack['preferredTools'] as List).cast<String>(),
      contains(LocalToolNames.runTaskCommand),
      reason: 'Premium & detection track lost run_task_command (FIELD_STATE_LOCATE entry)',
    );
    expect(
      (reverseTrack['preferredTools'] as List).cast<String>(),
      contains(LocalToolNames.runTaskCommand),
      reason: 'Reverse engineering & obfuscation locating track lost run_task_command (FIELD_STATE_LOCATE entry)',
    );
  });
}
