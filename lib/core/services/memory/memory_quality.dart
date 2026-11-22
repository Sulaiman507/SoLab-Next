import 'dart:convert';

/// 记忆质量硬校验（非 LLM 依赖）：所有写入路径的统一闸门。
///
/// 解决"无用信息记录"问题：仅靠 Gatekeeper/SmartAdd 的 prompt 软约束
/// 拦不住噪音，这里用确定性规则拒绝：
///  - 长度越界（过短无信息量、过长 token 炸弹）
///  - 工具调用/中间状态噪音（workspaceId/dryRun/预览令牌等）
///  - 一次性操作指令模式（时间点/单次任务措辞）
///  - 非文本垃圾（控制字符、纯标点）
///
/// 2026-10-03（用户实测报告 2-11）：噪音判定**过去按词面**——正常项目结论只要
/// 提到 `dryRun` / `nextCursor` 这类参数名就被拒，写两次才落库。现在改成按
/// **痕迹形态**判定（键值片段、工具信封、字段名多次共现 + 结构化标点），并在错误
/// 里回报命中的原文片段，调用方知道该改哪里。
class MemoryQuality {
  MemoryQuality._();

  static const int minLength = 4;
  static const int maxLength = 2000;

  /// 痕迹字段名（单独出现**不算**噪音）。
  static final RegExp _traceTokens = RegExp(
    r'workspaceId|editSessionId|previewToken|targetVersion|dryRun|nextCursor|hasMore|confirm',
    caseSensitive: false,
  );

  /// 键/赋值形态：`"dryRun": true`、`nextCursor=xxx`、`hasMore:false`…
  /// 这是工具调用痕迹的真正长相；散文里提到参数名不会命中。
  static final RegExp _traceValuePattern = RegExp(
    r'["\u2018\u2019\u201c\u201d]?(workspaceId|editSessionId|previewToken|targetVersion|dryRun|nextCursor|hasMore)["\u2018\u2019\u201c\u201d]?\s*[:=]\s*\S',
    caseSensitive: false,
  );

  /// 工具信封外壳：JSON 键 + 典型值（`"ok": true` 这类）。
  static final RegExp _traceEnvelopePattern = RegExp(
    r'["\u201c]?(ok|error|nextActions|resultCaps|truncated|searchPerformed)["\u201d]?\s*:\s*["\[{tTfF0-9\-]',
    caseSensitive: false,
  );

  /// 中文痕迹口吻（本身就是痕迹口吻，保留硬拦）。
  static final RegExp _tracePhrasePattern = RegExp(r'调用工具|工具执行|工具结果');

  /// 时间戳前缀。
  static final RegExp _timestampPrefixPattern = RegExp(
    r'^\[?\d{4}-\d{2}-\d{2}[ T]?\d{2}:\d{2}',
  );

  /// 痕迹字段名共现阈值：单次提到是描述，多次 + 结构化标点才是痕迹。
  static const int _traceTokenMinHits = 3;

  /// 对外暴露的模式清单（保持向后兼容的命名）。
  static List<RegExp> get noisePatterns => <RegExp>[
    _traceValuePattern,
    _traceEnvelopePattern,
    _tracePhrasePattern,
    _timestampPrefixPattern,
  ];

  /// 返回 null 表示通过；否则为拒绝原因（面向用户/日志的文案）。
  static String? validate(String content) {
    final text = content.trim();
    if (text.isEmpty) return 'Memory content must not be empty';
    if (text.length < minLength) return 'Memory content too short (< $minLength characters), no information';
    if (text.length > maxLength) return 'Memory content too long (> $maxLength characters); split or shorten it';
    // 控制字符 / 纯标点垃圾
    final printable = text.runes.where((r) => r >= 0x20 && r != 0x7f).length;
    if (printable < text.runes.length * 3 ~/ 4) return 'Memory content contains many control characters; looks like garbage';
    if (!RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(text)) {
      return 'Memory content has no readable text (only symbols/punctuation)';
    }

    // ① 强形态：文本带 JSON 花括号（工具信封长相）时，键/赋值或信封字段一律判噪音。
    //    为什么必须带上这一层：报告 2-11 的误伤就是「散文里写 dryRun=true 预览」——
    //    单个键值片段在技术结论里很常见，只有整段是结构化痕迹才该拒。
    final looksJsonish = text.contains('{') && text.contains('}');
    final hits = _traceTokens.allMatches(text).length;
    final equalsCount = '='.allMatches(text).length;
    if (looksJsonish) {
      for (final pattern in <RegExp>[_traceValuePattern, _traceEnvelopePattern]) {
        final hit = pattern.firstMatch(text);
        if (hit != null) {
          return 'Matched a noise pattern "${_clip(hit.group(0))}": this is a tool-call trace / intermediate state;'
              'not written to memory. To keep the conclusion, rewrite it as a full sentence (do not paste parameter key-value fragments).';
        }
      }
    }

    // ② 弱形态：痕迹字段名多次共现 + 结构化标点（≥3 次命中且至少 3 个等号），
    //    散装参数串也拦得住。
    if (hits >= _traceTokenMinHits && equalsCount >= 3) {
      return 'Matched a noise pattern (trace field names appeared $hits times with $equalsCount assignment fragments):'
          'Looks like a tool-call trace; not written to memory.';
    }

    // ③ 痕迹口吻与时间戳前缀。
    final phrase = _tracePhrasePattern.firstMatch(text);
    if (phrase != null) {
      return 'Matched a noise pattern "${_clip(phrase.group(0))}" (tool-call traces are not written to memory)';
    }
    final stamp = _timestampPrefixPattern.firstMatch(text);
    if (stamp != null) {
      return 'Matched a noise pattern "${_clip(stamp.group(0))}" (a timestamp prefix is one-off intermediate state)';
    }
    return null;
  }

  /// 尝试解码 JSON 内容（payload 序列化场景），失败返回原文。
  static String fromJsonPayload(String payload) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map && decoded['content'] is String) {
        return decoded['content'] as String;
      }
      return payload;
    } catch (_) {
      return payload;
    }
  }

  /// 命中原文只回报一小段，避免错误体本身变成大文本。
  static String _clip(String? value) {
    final oneLine = (value ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return oneLine.length <= 40 ? oneLine : '${oneLine.substring(0, 40)}…';
  }
}
