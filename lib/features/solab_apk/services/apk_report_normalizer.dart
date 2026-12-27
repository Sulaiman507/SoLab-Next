/// 存量 APK 报告的读取侧自洽化。
///
/// 报告 JSON 是**分析时刻**那版代码写的；按指纹/analysisVersion 判定「新鲜」
/// 后不会重算。分析器口径修了（例如签名 note 与布尔真值自相矛盾），老报告
/// 仍带着旧文案被读出来——v10 复测（2026-10-04）里 agent 就据此报「报告自己
/// 跟自己打架」。这里在读取侧按报告里**已有的数据**重述派生文案：不猜测、
/// 不改数值。布尔值 = apksig 验签真值；只有 v2/v3 确为 'unknown' 时才保留
/// unknown 文案；v1=false 但 META-INF 有 v1 文件时补 v1Conflict 说明两口径
/// 为何不同。
/// M-08 (Stage 5 batch 2): signing schemes measured by the native
/// side with ApkVerifier after apk_sign (verifiedUsingV1/V2/V3 in the
/// result), never asserted. An absent measurement yields ['unknown']
/// rather than the old hardcoded v1+v2+v3 claim. Note apksig
/// semantics: at minSdk >= 24 v1 is ignored by design, so a measured
/// list without v1 does not prove JAR signature files are absent,
/// only that v1 was not a scheme verification relied on.
List<String> measuredSigningSchemes(Map<String, dynamic> data) {
  final schemes = <String>[
    if (data['verifiedUsingV1'] == true) 'v1',
    if (data['verifiedUsingV2'] == true) 'v2',
    if (data['verifiedUsingV3'] == true) 'v3',
  ];
  return schemes.isEmpty ? const <String>['unknown'] : schemes;
}

/// Companion note for [measuredSigningSchemes], worded from the same
/// measured fields so the note can never contradict the list.
String measuredSigningSchemeNote(
  Map<String, dynamic> data, {
  required bool multiplexed,
}) {
  final schemes = measuredSigningSchemes(data);
  if (schemes.first == 'unknown') {
    return 'The native signer did not report measured signing schemes '
        '(verifiedUsingV1/V2/V3 absent), so signingSchemes is unknown; '
        'do not assume v1/v2/v3. Re-analyze the artifact or use a '
        'third-party check such as MT as the authority.';
  }
  final measured = schemes.join('+');
  final base =
      'Measured with ApkVerifier on the signed output: verified using '
      '$measured (signingVerified=${data['signingVerified'] == true}). '
      'A scheme missing from this list was not relied on by '
      'verification; at minSdk >= 24 apksig ignores v1 by design, so '
      'no v1 here does not prove JAR signature files are absent.';
  if (!multiplexed) return base;
  return 'Data-reuse package: v1 was signed first, then '
      'DataMultiplexing.optimize ran, then V2V3SchemeSigner added '
      'v2/v3. $base verifiedUsingV1=${data['verifiedUsingV1'] == true} '
      'on this output is the evidence for whether the v1 signature '
      'survived the multiplexing step.';
}

Map<String, Object?>? normalizeSigningSchemeView(Object? raw) {
  if (raw is! Map) return null;
  final map = Map<String, Object?>.from(raw);
  final v1 = map['v1'];
  final v2 = map['v2'];
  final v3 = map['v3'];
  final filesRaw = map['v1SignatureFiles'];
  final files = filesRaw is List
      ? <String>[
          for (final entry in filesRaw)
            if (entry.toString().trim().isNotEmpty) entry.toString().trim(),
        ]
      : const <String>[];
  final unknown = v2 == 'unknown' || v3 == 'unknown';
  if (!unknown && (v2 is bool || v3 is bool)) {
    map['note'] =
        'apksig verification is authoritative: v1/v2/v3 are all verification ground truth (v1=$v1, v2=$v2, v3=$v3); '
        'v1SignatureFiles is only a META-INF enumeration — a file being present does not mean that scheme passed verification.';
    if (v1 == false && files.isNotEmpty && map['v1Conflict'] == null) {
      map['v1Conflict'] =
          'META-INF contains v1 signature files (${files.join(', ')}) but apksig judges v1 as failed '
          '(common when the v1 digest does not cover all entries or files were added/modified afterwards). Trust apksig\'s v1=false; '
          'use MT verification for third-party cross-checks.';
    }
  } else if (unknown) {
    map['note'] = 'v2/v3 cannot be reliably judged locally; unknown was output. Use MT verification as the authority';
  }
  return map;
}
