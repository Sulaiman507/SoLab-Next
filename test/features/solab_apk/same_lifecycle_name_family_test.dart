import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:solab/features/solab_apk/services/apk_workspace_binding_service.dart';

/// v9-N2 守护（v13 复测）：原包↔成品来回探不该被判成「换目标」——台账没有
/// 血缘记录时，按同目录文件名族兜底（日记_1.0.0.apk ↔ 日记_1.0.0_v8实测_成品.apk）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('sameLifecycle 文件名族兜底', () {
    test('同目录、前缀+分隔符派生：同一条链', () async {
      expect(
        await ApkWorkspaceBindingService.sameLifecycle(
          '/storage/emulated/0/Ai/日记_1.0.0.apk',
          '/storage/emulated/0/Ai/日记_1.0.0_v8实测_成品.apk',
        ),
        isTrue,
      );
      expect(
        await ApkWorkspaceBindingService.sameLifecycle(
          '/w/base-signed.apk',
          '/w/base.apk',
        ),
        isTrue,
      );
    });

    test('同目录但名字各成一族：不同链', () async {
      expect(
        await ApkWorkspaceBindingService.sameLifecycle(
          '/w/app.apk',
          '/w/app2.apk',
        ),
        isFalse,
        reason: '前缀后必须跟分隔符，app/app2 不能判同族',
      );
      expect(
        await ApkWorkspaceBindingService.sameLifecycle(
          '/w/a.apk',
          '/w/a_成品.apk',
        ),
        isFalse,
        reason: '短名 <4 不判（避免过短前缀扫一片）',
      );
    });

    test('不同目录不判同族（兜底只在同一工作目录内生效）', () async {
      expect(
        await ApkWorkspaceBindingService.sameLifecycle(
          '/w1/日记_1.0.0.apk',
          '/w2/日记_1.0.0_成品.apk',
        ),
        isFalse,
      );
    });
  });
}
