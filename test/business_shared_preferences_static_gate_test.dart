import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'business SharedPreferences access stays inside the frozen allowlist',
    () async {
      const allowed = <String>{
        'lib/core/database/app_database.dart',
        'lib/core/database/business_migration_engine.dart',
        'lib/core/database/business_settings_router.dart',
        'lib/core/providers/settings_provider.dart',
        'lib/core/providers/workspace_provider.dart',
        'lib/core/services/api/api_session_scope.dart',
        'lib/core/services/api/model_catalog_auto_refresh.dart',
        'lib/core/services/model_catalog/model_catalog_service.dart',
        'lib/core/services/workspace/isolated_pending_memories.dart',
        'lib/desktop/window_size_manager.dart',
        'lib/features/home/services/session_mode.dart',
        'lib/features/home/services/subagent_registry.dart',
        'lib/features/home/services/subagent_team.dart',
        'lib/features/home/services/todo_store.dart',
        'lib/features/migration/hive_to_sqlite_migration_service.dart',
        'lib/features/runtime/task_session.dart',
        'lib/features/solab_apk/services/apk_analysis_service.dart',
        'lib/features/solab_apk/services/apk_memory_migration_service.dart',
        'lib/features/solab_apk/services/apk_mutation_preview_service.dart',
        'lib/features/solab_apk/services/apk_patch_memory_service.dart',
        'lib/features/solab_apk/services/apk_patch_note_service.dart',
        'lib/features/solab_apk/services/apk_rule_service.dart',
        'lib/features/solab_apk/services/apk_workspace_binding_service.dart',
        'lib/features/solab_apk/services/apk_workspace_service.dart',
        'lib/features/workflow/services/workflow_store.dart',
        'lib/main.dart',
      };
      final references = <String>[];
      await for (final entity in Directory('lib').list(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = await entity.readAsString();
        if (!source.contains('package:shared_preferences/') &&
            !RegExp(r'\bSharedPreferences\b').hasMatch(source)) {
          continue;
        }
        references.add(entity.path.replaceAll('\\', '/'));
      }
      references.sort();

      expect(references, orderedEquals(allowed.toList()..sort()));
    },
  );

  test(
    'discarded chat preference keys only exist in the routing filter',
    () async {
      final references = <String>[];
      await for (final entity in Directory('lib').list(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final source = await entity.readAsString();
        if (!source.contains('pinned_chat_ids') &&
            !source.contains('chat_titles_map')) {
          continue;
        }
        references.add(entity.path.replaceAll('\\', '/'));
      }
      references.sort();

      expect(references, <String>[
        'lib/core/database/business_settings_router.dart',
      ]);
    },
  );
}
