import 'package:flutter_test/flutter_test.dart';

import 'package:solab/core/models/world_book.dart';
import 'package:solab/core/models/world_book_keyword_aliases.dart';
import 'package:solab/core/providers/world_book_provider.dart';

import '../../support/business_test_harness.dart';

bool _hasHan(String value) =>
    value.runes.any((rune) => rune >= 0x4E00 && rune <= 0x9FFF);

/// UI M2：中文关键词只作隐藏检索词，界面显示阿拉伯语/品牌别名。
void main() {
  test('别名表：值唯一、无汉字，且覆盖种子书全部中文关键词', () async {
    final values = chineseKeywordDisplayAliases.values.toList(growable: false);
    expect(values.toSet().length, values.length, reason: '别名值必须唯一（反查依赖）');
    expect(
      values.every((value) => !_hasHan(value)),
      isTrue,
      reason: '显示别名里不能再有汉字',
    );

    final preferences = createBusinessTestPreferences();
    final provider = WorldBookProvider(preferences: preferences);
    await provider.initialize();
    final seedKeywords = <String>{
      for (final book in provider.books)
        for (final entry in book.entries)
          ...entry.keywords,
    };
    final hanKeywords = seedKeywords.where(_hasHan).toList(growable: false);
    expect(hanKeywords, isNotEmpty, reason: '种子里确实有中文关键词才测得到');
    for (final keyword in hanKeywords) {
      expect(
        chineseKeywordDisplayAliases.containsKey(keyword),
        isTrue,
        reason: '中文关键词 $keyword 缺显示别名',
      );
    }
  });

  test('显示关键词不含汉字，原始关键词保留中文（检索行为不变）', () async {
    final preferences = createBusinessTestPreferences();
    final provider = WorldBookProvider(preferences: preferences);
    await provider.initialize();
    for (final book in provider.books) {
      expect(_hasHan(book.name), isFalse, reason: '书名 ${book.name} 含汉字');
      for (final entry in book.entries) {
        expect(
          entry.displayKeywords.every((k) => !_hasHan(k)),
          isTrue,
          reason: '条目 ${entry.id} 的显示关键词含汉字：${entry.displayKeywords}',
        );
      }
    }
    // 原始关键词原样保留（含中文），只是不显示。
    final apkBook = provider.getById('apk_mod_knowledge_book')!;
    final adEntry = apkBook.entries.firstWhere(
      (entry) => entry.id == 'apk_mod_entry_ad_sdk',
    );
    expect(adEntry.keywords, contains('去广告'));
    expect(adEntry.displayKeywords, contains('إزالة الإعلانات'));
  });

  test('别名往返：显示串能还原为原始关键词', () {
    expect(displayKeywordFor('去广告'), 'إزالة الإعلانات');
    expect(displayKeywordFor('穿山甲'), 'Pangle');
    expect(displayKeywordFor('闪退'), 'تعطل مفاجئ');
    expect(keywordForDisplay('إزالة الإعلانات'), '去广告');
    expect(keywordForDisplay('Pangle'), '穿山甲');
    // 无别名的词原样显示、反查为空。
    expect(displayKeywordFor('Flutter'), 'Flutter');
    expect(keywordForDisplay('Flutter'), isNull);
  });

  test('检索：阿拉伯语别名与中文原文都能命中同一条目', () async {
    final preferences = createBusinessTestPreferences();
    final provider = WorldBookProvider(preferences: preferences);
    await provider.initialize();

    final byAlias = provider.retrieveActiveEntries(
      assistantId: 'builtin-apk-mod',
      topics: const <String>['إزالة الإعلانات'],
    );
    expect(
      byAlias.map((e) => e['entryId']),
      contains('apk_mod_entry_ad_sdk'),
      reason: '阿拉伯语别名应命中广告条目',
    );

    final byChinese = provider.retrieveActiveEntries(
      assistantId: 'builtin-apk-mod',
      topics: const <String>['去广告'],
    );
    expect(
      byChinese.map((e) => e['entryId']),
      contains('apk_mod_entry_ad_sdk'),
      reason: '中文原文仍是隐藏检索词，应继续命中',
    );
  });

  test('WorldBookEntry.matchTerms 含原始词与别名', () {
    const entry = WorldBookEntry(
      id: 'x',
      keywords: <String>['去广告', 'AdMob'],
    );
    expect(entry.matchTerms, contains('去广告'));
    expect(entry.matchTerms, contains('إزالة الإعلانات'));
    expect(entry.matchTerms, contains('AdMob'));
    expect(entry.displayKeywords, <String>['إزالة الإعلانات', 'AdMob']);
  });
}
