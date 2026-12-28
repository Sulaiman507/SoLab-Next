import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../database/business_preferences.dart';
import '../database/business_repository.dart';
import '../models/backup.dart';
import '../services/chat/chat_service.dart';
import '../services/backup/backup_cancel_token.dart';
import '../services/backup/backup_task_progress.dart';
import '../services/backup/data_sync.dart';

class BackupProvider extends ChangeNotifier {
  final DataSync _dataSync;
  WebDavConfig _cfg;
  final WebDavConfig Function()? _configResolver;
  bool _busy = false;
  String? _message;

  BackupProvider({
    required ChatService chatService,
    required BusinessRepository businessRepository,
    required BusinessPreferences businessPreferences,
    WebDavConfig? initialConfig,
    WebDavConfig Function()? configResolver,
  }) : _dataSync = DataSync(
         chatService: chatService,
         businessRepository: businessRepository,
         businessPreferences: businessPreferences,
       ),
       // ignore: prefer_initializing_formals
       _configResolver = configResolver,
       _cfg = initialConfig ?? const WebDavConfig();

  // A-m9: read live settings config on demand; the creation-time
  // snapshot went stale if first read before SettingsProvider loaded.
  WebDavConfig get config => _configResolver?.call() ?? _cfg;
  bool get busy => _busy;
  String? get message => _message;
  int get skippedConversations =>
      _dataSync.lastMergeReport?.skippedConversations ?? 0;

  void updateConfig(WebDavConfig cfg) {
    _cfg = cfg;
    notifyListeners();
  }

  Future<void> test() async {
    _busy = true;
    _message = null;
    notifyListeners();
    try {
      await _dataSync.testWebdav(config);
      _message = 'OK';
    } catch (e) {
      _message = e.toString();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> backup({
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) async {
    _busy = true;
    _message = null;
    notifyListeners();
    try {
      await _dataSync.backupToWebDav(
        config,
        onProgress: onProgress,
        cancelToken: cancelToken,
      );
      _message = 'Backup uploaded';
      return true;
    } catch (e) {
      if (e is BackupCancelledException) rethrow;
      _message = e.toString();
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> restoreFromItem(
    BackupFileItem item, {
    RestoreMode mode = RestoreMode.overwrite,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
    bool allowUnverifiedForwardCompatible = false,
    ForwardCompatibilityPrompt? onForwardCompatibility,
  }) async {
    _busy = true;
    _message = null;
    notifyListeners();
    try {
      await _dataSync.restoreFromWebDav(
        config,
        item,
        mode: mode,
        onProgress: onProgress,
        cancelToken: cancelToken,
        allowUnverifiedForwardCompatible: allowUnverifiedForwardCompatible,
        onForwardCompatibility: onForwardCompatibility,
      );
      _message = 'Restored';
    } catch (e) {
      _message = e.toString();
      rethrow;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<List<BackupFileItem>> listRemote({
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) async {
    return _dataSync.listBackupFiles(
      config,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
  }

  Future<List<BackupFileItem>> deleteAndReload(BackupFileItem item) async {
    await _dataSync.deleteWebDavBackupFile(config, item);
    return _dataSync.listBackupFiles(config);
  }

  Future<File> exportToFile({
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
  }) => _dataSync.exportToFile(
    config,
    onProgress: onProgress,
    cancelToken: cancelToken,
  );

  Future<void> restoreFromLocalFile(
    File file, {
    RestoreMode mode = RestoreMode.overwrite,
    BackupProgressSink? onProgress,
    BackupCancelToken? cancelToken,
    bool allowUnverifiedForwardCompatible = false,
    ForwardCompatibilityPrompt? onForwardCompatibility,
  }) => _dataSync.restoreFromLocalFile(
    file,
    config,
    mode: mode,
    onProgress: onProgress,
    cancelToken: cancelToken,
    allowUnverifiedForwardCompatible: allowUnverifiedForwardCompatible,
    onForwardCompatibility: onForwardCompatibility,
  );
}
