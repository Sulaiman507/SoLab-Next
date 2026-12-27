import 'dart:async';

import 'package:flutter/services.dart';

import '../../features/solab_apk/services/apk_structural_service.dart'
    show ApkStructuralResult;

/// Perf M3（2026-11-25）：经本函数走的原生 APK 工具调用的超时分档。
///
/// 依据：与 MCP 侧已在生产跑的同一分档对齐（`mcp_http_server._toolTimeoutFor`：
/// 默认 45s / 文件读 15s / 重工具 5min / 设备 IO 5s）——同一批工具在 MCP
/// 面早已按这个分档跑，内建助手面此前却完全无界（`invokeMethod` 无 `.timeout()`，
/// 挂住的原生调用会无限吃掉调用方的预算）。
///
///  - [defaultTimeout] 45s：一般结构操作（dex 查询、签名、归档、zip 改写…）。
///  - [heavyTimeout] 15min：TCG 仿真下合法地跑数分钟的重工具
///    （jadx / apkRebuild / soAnalyze / DEX 补丁 / 整包重建）。C-4
///    （2026-12-27，选项 أ）：与 MCP 侧 Perf M7 的 15min 统一为同一
///    مصدر（本类）——旧的 5min 理由（短于子代理 600s 预算）已随
///    2026-12-04 循环无上限失效。
///  - [installTimeout] 6min：installApk 单独一档——原生侧要等用户在系统安装
///    确认页上点确认，最长 5 分钟才回 TIMEOUT；Dart 超时必须比它长，否则会
///    在用户正常确认的过程中误杀调用。6min = 原生 5min 界 + 1min 余量，只在
///    原生自己也挂住时才触发。
///  - [fileReadTimeout] 15s：fileOps 的纯读动作（read/list/info/copy/rename）。
abstract final class ApkToolTimeouts {
  const ApkToolTimeouts._();

  static const Duration defaultTimeout = Duration(seconds: 45);
  static const Duration heavyTimeout = Duration(minutes: 15);
  static const Duration installTimeout = Duration(minutes: 6);
  static const Duration fileReadTimeout = Duration(seconds: 15);

  /// 原生方法名 → 超时。`arguments` 只在 fileOps（按 action 再分档）与
  /// fridaGadget（install_gadget 要下载解压）时才看；其余方法只看方法名。
  static Duration forMethod(String method, Map<String, Object?> arguments) {
    switch (method) {
      case 'installApk':
        return installTimeout;
      case 'soAnalyze':
      case 'apkRebuild':
      case 'jadxDecompile':
      case 'patchDexMethods':
      case 'patchDexStrings':
      case 'buildApk':
      // M-04: full/module analysis parse the whole APK natively and can
      // legitimately run for minutes; they were unknown to this table
      // (45s fallback) and their call sites had no timeout at all.
      case 'analyzeApk':
      case 'analyzeModule':
        return heavyTimeout;
      case 'fridaGadget':
        return arguments['action'] == 'install_gadget'
            ? heavyTimeout
            : defaultTimeout;
      case 'fileOps':
        return const {'read', 'list', 'info', 'copy', 'rename'}
                .contains(arguments['action'])
            ? fileReadTimeout
            : defaultTimeout;
      default:
        return defaultTimeout;
    }
  }
}

/// 超时文案里的时间写法：不足 1s 显示毫秒（测试注入的短超时也得可读）。
String formatToolTimeout(Duration timeout) => timeout.inMilliseconds < 1000
    ? '${timeout.inMilliseconds}ms'
    : '${timeout.inSeconds}s';

/// 共享的 APK 原生通道调用（复用：ApkStructuralService 与
/// ApkToolchainService 曾各自实现一份完全相同的 _invoke）。
///
/// 统一解析三种返回形态：
///  - 成功 {ok:true, ...}
///  - 业务错误 {ok:false, error:{code,message,...}, message}（结构化）
///  - 旧格式 {ok:false, error:"code", message}
///  - PlatformException（原生侧抛出的硬错误）
///  - 超时 {ok:false, error:"tool_timeout", message}（Perf M3：
///    调用方无界等待是挂住整轮的根因；见 [ApkToolTimeouts]）
Future<ApkStructuralResult> invokeApkChannel(
  MethodChannel channel,
  String method,
  Map<String, Object?> arguments, {
  /// 超时覆盖：只用于测试注入短超时（生产调用不传，走
  /// [ApkToolTimeouts.forMethod] 的分档）。
  Duration? timeout,
}) async {
  final effectiveTimeout =
      timeout ?? ApkToolTimeouts.forMethod(method, arguments);
  try {
    final raw = await channel
        .invokeMethod<Object?>(method, arguments)
        .timeout(effectiveTimeout);
    final data = raw is Map
        ? Map<Object?, Object?>.from(raw)
        : <Object?, Object?>{};
    final rawError = data['error'];
    String? errorCode;
    String? errorMessage;
    if (rawError is Map) {
      errorCode = rawError['code']?.toString();
      errorMessage = rawError['message']?.toString();
    } else if (rawError != null) {
      errorCode = rawError.toString();
    }
    return ApkStructuralResult(
      ok: data['ok'] == true,
      error: errorCode,
      message: errorMessage ?? data['message']?.toString(),
      data: data,
    );
  } on TimeoutException {
    // 超时只放弃等待，不代表原生任务停了：显式打断它，否则挂起的 jadx /
    // apktool 还占着重内存互斥与堆，直到它自己跑完。打断走的正是
    // ApkToolchainService.cancelTask() 的原生入口（solab/workspace#cancelTask
    // → TaskCancel.cancel()），只是这里直接在同一 channel 上调，避免与
    // ApkToolchainService 循环 import。
    //
    // 注意两点：
    //  - TaskCancel 是全局标志位 + 检查点式取消：只在原生检查点生效
    //    （DEX 遍历、so_analyze 入口等）；正卡在无检查点的阻塞调用里
    //    （如等系统安装确认）的任务打断不了——此时超时回执仍先行返回，
    //    任务结束时它的结果被丢弃，不会再回流给模型。
    //  - 「停止生成」按钮（ChatActions.cancelStreaming）今天并不调
    //    cancelTask（它只断 HTTP + 置 isCancelled），所以这里不是复用
    //    按钮的调用，而是第一次从 Dart 侧真正用上这个已有的原生入口。
    if (method != 'cancelTask') await _cancelNativeTask(channel);
    return ApkStructuralResult(
      ok: false,
      error: 'tool_timeout',
      message:
          'Tool $method timed out after ${formatToolTimeout(effectiveTimeout)} '
          'with no response from the native side. The native task was asked '
          'to cancel; retry with a narrower scope (a single class/dex, a '
          'smaller input, or split the work) instead of repeating the same call.',
    );
  } on PlatformException catch (error) {
    return ApkStructuralResult(
      ok: false,
      error: error.code,
      message: error.message ?? 'Failed to call $method (${error.code})',
    );
  } catch (error) {
    return ApkStructuralResult(
      ok: false,
      error: 'exception',
      message: error.toString(),
    );
  }
}

/// 打断当前原生任务（best-effort）：自己的等待有界（5s），失败也不改变
/// 超时回执——原生任务仍以自己的超时收口。
Future<void> _cancelNativeTask(MethodChannel channel) async {
  try {
    await channel
        .invokeMethod<Object?>('cancelTask', <String, Object?>{})
        .timeout(const Duration(seconds: 5));
  } catch (_) {
    // 通道已死等原因打断失败：不抛，超时回执照常返回。
  }
}
