import 'package:flutter_test/flutter_test.dart';

import 'package:solab/features/home/services/tool_router.dart';

void main() {
  group('ToolRouter', () {
    test('casual 判定：你好/谢谢 是闲聊；带任务词不是', () {
      expect(ToolRouter.isCasualText('你好'), isTrue);
      expect(ToolRouter.isCasualText('谢谢'), isTrue);
      expect(ToolRouter.isCasualText('在吗'), isTrue);
      expect(ToolRouter.isCasualText('好的'), isTrue);
      expect(ToolRouter.isCasualText('帮我分析这个apk'), isFalse);
      expect(ToolRouter.isCasualText('查一下文件'), isFalse);
      expect(ToolRouter.isCasualText('修改目标'), isFalse);
      // 过长消息不算闲聊
      expect(ToolRouter.isCasualText('你好，这是一段明显超过二十四字符限制的聊天消息哦'), isFalse);
    });

    test('schema 懒加载：非关键工具不带完整 parameters，关键工具保留', () {
      expect(ToolRouter.isSchemaCritical('ask_user_input_v0'), isTrue);
      expect(ToolRouter.isSchemaCritical('smali_read'), isTrue);
      expect(ToolRouter.isSchemaCritical('get_solab_tool_map'), isTrue);
      expect(ToolRouter.isSchemaCritical('so_patch_into_apk'), isTrue);
      expect(ToolRouter.isSchemaCritical('signature_bypass'), isTrue);
      expect(ToolRouter.isSchemaCritical('apk_rebuild'), isTrue);
      expect(ToolRouter.isSchemaCritical('get_time_info'), isFalse);
    });
  });

}
