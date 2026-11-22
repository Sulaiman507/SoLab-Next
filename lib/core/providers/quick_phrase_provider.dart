import 'package:flutter/foundation.dart';
import '../database/business_preferences.dart';
import '../models/quick_phrase.dart';
import '../services/quick_phrase_store.dart';

class QuickPhraseProvider with ChangeNotifier {
  QuickPhraseProvider({required this.preferences})
    : _store = QuickPhraseStore(preferences);

  /// SoLab APK 快捷短语种子预置的版本 key（<1 时执行一次，执行后置为 1）。
  /// 与其它两个 provider 使用同一前缀、不同后缀，避免先初始化的
  /// provider 把共用版本 key 置 1 后导致其余种子永不写入。
  static const String _apkModSeedVersionKey =
      'apk_mod_knowledge_seed_version_quick_phrase';
  static const String _apkModAssistantId = 'builtin-apk-mod';

  final BusinessPreferences preferences;
  final QuickPhraseStore _store;
  List<QuickPhrase> _phrases = [];
  bool _initialized = false;
  Future<void>? _initializationFuture;

  List<QuickPhrase> get phrases => List.unmodifiable(_phrases);

  List<QuickPhrase> get globalPhrases =>
      _phrases.where((p) => p.isGlobal).toList();

  List<QuickPhrase> getForAssistant(String assistantId) => _phrases
      .where((p) => !p.isGlobal && p.assistantId == assistantId)
      .toList();

  Future<void> initialize() {
    if (_initialized) return Future<void>.value();
    return _initializationFuture ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      await loadAll();
      await ensureApkModSeed();
      _initialized = true;
    } finally {
      _initializationFuture = null;
    }
  }

  Future<void> loadAll() async {
    try {
      _phrases = await _store.getAll();
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to load quick phrases: $e');
      _phrases = [];
      notifyListeners();
    }
  }

  Future<void> add(QuickPhrase phrase) async {
    await _store.add(phrase);
    await loadAll();
  }

  Future<void> update(QuickPhrase phrase) async {
    await _store.update(phrase);
    await loadAll();
  }

  Future<void> delete(String id) async {
    await _store.delete(id);
    await loadAll();
  }

  Future<void> clear() async {
    await _store.clear();
    _phrases = [];
    notifyListeners();
  }

  void _reorderInMemory({
    required int oldIndex,
    required int newIndex,
    String? assistantId,
  }) {
    final bool isGlobal = assistantId == null;

    // Determine indices in the subset (global or specific assistant)
    final List<int> subsetIndices = [];
    for (int i = 0; i < _phrases.length; i++) {
      final p = _phrases[i];
      final matches = isGlobal
          ? p.isGlobal
          : (!p.isGlobal && p.assistantId == assistantId);
      if (matches) subsetIndices.add(i);
    }

    if (subsetIndices.isEmpty) return;
    if (oldIndex < 0 || oldIndex >= subsetIndices.length) return;
    if (newIndex < 0 || newIndex >= subsetIndices.length) return;

    // Extract the subset in current order
    final List<QuickPhrase> subset = subsetIndices
        .map((i) => _phrases[i])
        .toList(growable: true);

    final item = subset.removeAt(oldIndex);
    subset.insert(newIndex, item);

    // Merge reordered subset back into original list
    final List<QuickPhrase> merged = [];
    int take = 0;
    for (int i = 0; i < _phrases.length; i++) {
      final p = _phrases[i];
      final matches = isGlobal
          ? p.isGlobal
          : (!p.isGlobal && p.assistantId == assistantId);
      if (matches) {
        merged.add(subset[take++]);
      } else {
        merged.add(p);
      }
    }
    _phrases = merged;
  }

  Future<void> reorder({
    required int oldIndex,
    required int newIndex,
    String? assistantId,
  }) async {
    _reorderInMemory(
      oldIndex: oldIndex,
      newIndex: newIndex,
      assistantId: assistantId,
    );
    notifyListeners();
    await _store.save(_phrases);
  }

  // Backward/alternate API name for clarity
  Future<void> reorderPhrases({
    required int oldIndex,
    required int newIndex,
    String? assistantId,
  }) async {
    // Immediate UI update, then persist
    _reorderInMemory(
      oldIndex: oldIndex,
      newIndex: newIndex,
      assistantId: assistantId,
    );
    notifyListeners();
    await _store.save(_phrases);
  }

  /// 预置 SoLab APK 助手的 6 条种子快捷短语（助手级，绑定 builtin-apk-mod）。
  ///
  /// 模式参考 [AssistantProvider.ensureDefaults]：仅在版本 key < 2 时执行
  /// 一次；用户已有同名标题则跳过创建，绝不覆盖用户已有数据。
  /// v2（2026-11-22）：v1 的种子是中文硬编码；把仍是中文原文的种子按 id
  /// 替换为阿拉伯语，用户自己改过的短语不动。
  static const _v1ChineseTitles = <String>{
    '分析当前 APK',
    '生成修改计划',
    '列出精简候选',
    '验证输出 APK',
    '列出命中规则',
    '只保留 arm64-v8a',
  };

  Future<void> ensureApkModSeed() async {
    try {
      if ((preferences.getInt(_apkModSeedVersionKey) ?? 0) >= 2) return;
      final seeds = _apkModSeedPhrases();
      final byId = <String, QuickPhrase>{
        for (final p in _phrases) p.id: p,
      };
      for (final seed in seeds) {
        final existing = byId[seed.id];
        if (existing == null) {
          await _store.add(seed);
        } else if (_v1ChineseTitles.contains(existing.title.trim())) {
          await _store.update(seed);
        }
        // else: user customized this phrase; leave it alone.
      }
      await preferences.setInt(_apkModSeedVersionKey, 2);
      await loadAll();
    } catch (e) {
      debugPrint('Failed to seed SoLab APK quick phrases: $e');
    }
  }

  List<QuickPhrase> _apkModSeedPhrases() {
    return const <QuickPhrase>[
      QuickPhrase(
        id: 'apk_mod_phrase_analyze_current_apk',
        title: 'تحليل APK الحالي',
        content: 'حلّل APK المحدد حالياً: أخرج اسم الحزمة، والإصدار، والتوقيع، والأذونات، والمكونات، وحزم SDK الإعلانية، وحالة الحماية.',
        isGlobal: false,
        assistantId: _apkModAssistantId,
      ),
      QuickPhrase(
        id: 'apk_mod_phrase_generate_mod_plan',
        title: 'إنشاء خطة تعديل',
        content: 'بناءً على التقرير الحالي أنشئ خطة تعديل: اذكر الأهداف، والأدلة، والعناصر المعدَّلة، والمخاطر، وطريقة التحقق، وانتظر تأكيدي.',
        isGlobal: false,
        assistantId: _apkModAssistantId,
      ),
      QuickPhrase(
        id: 'apk_mod_phrase_list_slim_candidates',
        title: 'عرض مرشحات التقليص',
        content: 'بناءً على تحليل المراجع اعرض الملفات المرشحة للتقليص، مع ذكر دليل كل مرشح، وما لست متأكداً منه ضعه بانتظار التأكيد.',
        isGlobal: false,
        assistantId: _apkModAssistantId,
      ),
      QuickPhrase(
        id: 'apk_mod_phrase_verify_output_apk',
        title: 'التحقق من APK الناتج',
        content: 'نفّذ التحقق على APK الناتج: التوقيع، وسلامة إعادة التغليف، والمكونات الأساسية، وفحص الوظائف، ثم أبلغ بنتيجة التحقق.',
        isGlobal: false,
        assistantId: _apkModAssistantId,
      ),
      QuickPhrase(
        id: 'apk_mod_phrase_list_hit_rules',
        title: 'عرض القواعد المطابقة',
        content: 'اعرض كل القواعد التي طابقها APK الحالي مع أدلتها (DEX، والأذونات، والمكونات، وحزم SDK الإعلانية).',
        isGlobal: false,
        assistantId: _apkModAssistantId,
      ),
      QuickPhrase(
        id: 'apk_mod_phrase_keep_arm64',
        title: 'الاحتفاظ بـ arm64-v8a فقط',
        content: 'صفِّ المكتبات الأصلية واحتفظ بمعمارية arm64-v8a فقط، واحذف مجلدات المعماريات الأخرى، واشرح أثر ذلك على توافق الأجهزة.',
        isGlobal: false,
        assistantId: _apkModAssistantId,
      ),
    ];
  }
}
