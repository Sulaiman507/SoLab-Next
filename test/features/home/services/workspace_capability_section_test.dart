import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/home/services/local_tools_service.dart';

/// 工具地图里的「工作区/沙盒能力」目录：模型靠它知道有什么、该用哪个、
/// 缺依赖去哪装（用户 2026-10-02：模型不知道沙盒里能干什么）。
void main() {
  test('工作区工具目录包含读写/精确编辑/检索/命令执行', () {
    final section = workspaceCapabilitySection();
    final tools = (section['tools'] as List)
        .cast<Map>()
        .map((tool) => tool['name'].toString())
        .toSet();

    expect(
      tools,
      containsAll(<String>[
        'shell',
        'read_file',
        'write_file',
        'edit_file',
        'grep',
        'glob',
        'list_dir',
      ]),
    );
    // 每个工具都给一句摘要，模型据此判断该不该用。
    for (final tool in (section['tools'] as List).cast<Map>()) {
      expect(
        (tool['description'] as String?)?.trim() ?? '',
        isNotEmpty,
        reason: '${tool['name']} 缺少摘要',
      );
    }
  });

  test('择优指导：改已有文件用 edit_file，明确反对整篇重写', () {
    final prefer = (workspaceCapabilitySection()['prefer'] as Map).cast<String, String>();
    expect(prefer['modifyExistingFile'], contains('edit_file'));
    expect(prefer['modifyExistingFile'], contains('write_file'));
    expect(prefer['createOrRewriteFile'], 'write_file');
    expect(prefer['findByContent'], 'grep');
    expect(prefer['findByPath'], 'glob');
    expect(prefer['runCommand'], contains('shell'));
    expect(prefer['readLargeFile'], contains('offset'));
  });

  test('依赖目录 + 自检方法 + 安装指引都在', () {
    final section = workspaceCapabilitySection();
    final presetIds = (section['presets'] as List)
        .cast<Map>()
        .map((preset) => preset['id'].toString())
        .toSet();
    expect(
      presetIds,
      containsAll(<String>['python', 'node', 'git', 'json', 'search', 'binutils']),
    );
    expect(
      section['checkInstalled'].toString(),
      contains('command -v'),
      reason: '模型必须自己验，不许猜「装了没有」',
    );
    expect(section['installHint'].toString(), contains('Environment presets'));
    expect(section['note'].toString(), contains('environment_not_ready'));
  });
}
