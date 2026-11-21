import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:solab/utils/avatar_cache.dart';

/// AvatarCache 的内存 memo 曾经是一条只增不减的静态 Map（只随 URL 增长），
/// 头像/头部图换得多了就是常驻进程的泄漏。本测试用本机 loopback HTTP 服务器
/// 造真实下载，验证：
///  1) memo 规模有上限，超出后最久未用的记录被逐出；
///  2) 逐出只针对内存，磁盘缓存不动——再次请求会从磁盘命中，不会重新下载
///     （这也是"逐出不能变成功能退化"的证明）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late HttpServer server;
  late HttpOverrides? previousOverrides;
  final hits = <String, int>{};

  setUp(() async {
    // flutter_test 会把所有 HttpClient 换成"一律 400"的假实现（防止测试联网）。
    // 本测试要的是真实的 loopback 下载路径，所以临时恢复默认 HttpOverrides。
    previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    root = await Directory.systemTemp.createTemp('avatar_cache_bounds');
    hits.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async {
        switch (call.method) {
          case 'getApplicationDocumentsDirectory':
          case 'getApplicationSupportDirectory':
          case 'getApplicationCacheDirectory':
            return root.path;
        }
        return null;
      },
    );
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) {
      final key = req.uri.path;
      hits[key] = (hits[key] ?? 0) + 1;
      req.response
        ..statusCode = 200
        ..add(<int>[0x89, 0x50, 0x4e, 0x47])
        ..close();
    });
  });

  tearDown(() async {
    AvatarCache.clearMemory();
    HttpOverrides.global = previousOverrides;
    await server.close(force: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  String urlFor(int i) => 'http://127.0.0.1:${server.port}/a$i.png';

  test('memo 有上限：超出后最久未用的被逐出，磁盘缓存仍在', () async {
    final total = AvatarCache.maxMemoEntries + 20;
    for (var i = 0; i < total; i++) {
      expect(
        await AvatarCache.getPath(urlFor(i)),
        isNotNull,
        reason: '第 $i 个头像应能下载并落盘',
      );
    }
    expect(
      AvatarCache.memoEntryCount,
      AvatarCache.maxMemoEntries,
      reason: '内存 memo 不得随 URL 数量无限增长',
    );
    expect(
      AvatarCache.peek(urlFor(total - 1)),
      isNotNull,
      reason: '最近使用的记录必须留在 memo 里',
    );
    expect(
      AvatarCache.peek(urlFor(0)),
      isNull,
      reason: '最久未用的记录应被逐出（peek 只认 memo）',
    );

    // 逐出内存不等于删缓存：再次请求必须从磁盘命中，不重新下载。
    final again = await AvatarCache.getPath(urlFor(0));
    expect(again, isNotNull);
    expect(
      hits['/a0.png'],
      1,
      reason: '磁盘上已经有 av_*.png，逐出后不应再打网络',
    );
  });

  test('重复命中同一 URL 不增长 memo，且发现文件被删后重新解析', () async {
    final u = urlFor(7);
    final first = await AvatarCache.getPath(u);
    expect(first, isNotNull);
    expect(await AvatarCache.getPath(u), first);
    expect(AvatarCache.memoEntryCount, 1);
    expect(AvatarCache.peek(u), first);

    await File(first!).delete();
    expect(AvatarCache.peek(u), isNull, reason: 'peek 只返回仍然存在的文件');
    final re = await AvatarCache.getPath(u);
    expect(re, first, reason: '文件被删后应重新下载到同一路径');
    expect(hits['/a7.png'], 2);
  });

  test('下载失败会记住失败结果但不会撑爆 memo', () async {
    final dead = 'http://127.0.0.1:1/nope.png';
    expect(await AvatarCache.getPath(dead), isNull);
    expect(AvatarCache.memoEntryCount, lessThanOrEqualTo(1));
  });
}
