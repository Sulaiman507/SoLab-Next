import 'dart:convert';

class LogRedactor {
  LogRedactor._();

  static const int _maxJsonBodyChars = 256 * 1024;

  static const Set<String> _exactSensitiveHeaders = {
    'authorization',
    'proxy-authorization',
    'x-api-key',
    'api-key',
    'x-goog-api-key',
    'x-subscription-token',
    'x-auth-token',
    'x-goog-iam-authorization-token',
    'cookie',
    'set-cookie',
  };

  static const List<String> _sensitiveNameNeedles = [
    'key',
    'token',
    'secret',
    'auth',
    'credential',
    'password',
    'signature',
    'session',
  ];

  static const Set<String> _bodyIgnoredNames = {
    // T1.4：仅保留确无敏感性的字段名（author 作者）。
    // token/key 已移除——它们此前被精确名白名单豁免、恰好最敏感不脱敏。
    // B2：session 也不再豁免——会话标识本身就是凭据。
    'author',
    'authors',
  };

  static const List<String> _bodyStrongNeedles = [
    'secret',
    'password',
    'credential',
    'signature',
    'session',
  ];

  // Keys are compared lowercased, so camelCase spellings (accessToken,
  // apiKey, secretAccessKey, sessionToken) are covered by their lowercase
  // forms below (B2).
  static const Set<String> _sensitiveQueryKeys = {
    'key',
    'api_key',
    'apikey',
    'access_token',
    'accesstoken',
    'auth_token',
    'token',
    'sig',
    'signature',
    'password',
    'secretaccesskey',
    'sessiontoken',
    'x-amz-signature',
    'x-amz-credential',
    'x-amz-security-token',
  };

  static final RegExp _schemeRe = RegExp(
    r'^(Bearer|Basic|Token)(\s+)(.*)$',
    caseSensitive: false,
  );
  // Only the current constant-shape mask is trusted as final. The old
  // first3+last4 mask leaked secret characters (B2), so values in that
  // shape are re-masked instead of passed through.
  static final RegExp _alreadyMaskedRe = RegExp(r'^\*\*\*\(len=\d+\)$');
  static final RegExp _userInfoRe = RegExp(r'(://)([^/@\s?#&]+)@');
  static final RegExp _urlQueryRe = RegExp(
    r'([?&](?:x-amz-signature|x-amz-credential|x-amz-security-token|access_token|accesstoken|auth_token|api_key|apikey|secretaccesskey|sessiontoken|password|signature|token|key|sig)=)([^&\s]*)',
    caseSensitive: false,
  );
  // String field values may contain escaped quotes; a naive [^"]* stops at
  // the first \" and leaves the rest of the secret in the log (B2).
  static final RegExp _bodyStringFieldRe = RegExp(
    r'("([^"]+)"\s*:\s*")((?:\\.|[^"\\])*)(")',
  );
  // Numeric/boolean secret values in the regex fallback path (oversized or
  // non-JSON bodies) must not pass through either (B2).
  // Array-of-strings secret values ("apiKeys": ["...", "..."]) in the regex
  // fallback path: mask every quoted element (B2).
  static final RegExp _bodyArrayFieldRe = RegExp(
    r'("([^"]+)"\s*:\s*\[)([^\]]*)(\])',
  );
  static final RegExp _quotedStringRe = RegExp(r'"((?:\\.|[^"\\])*)"');
  static final RegExp _bodyScalarFieldRe = RegExp(
    r'("([^"]+)"\s*:\s*)(-?\d[\d.eE+-]*|true|false)(?=[,}\]\s])',
  );
  static final RegExp _knownPrefixRe = RegExp(
    r'(?<![A-Za-z0-9_\-])(?:sk-ant-|sk-|AIza|xai-|gsk_|hf_|AKIA|ASIA|ghp_|gho_|ghu_|ghs_|ghr_|github_pat_|glpat-|xox[baprs]-)[A-Za-z0-9_\-]+',
  );
  // Authorization scheme + token appearing in free text (exception
  // messages, echoed headers), not only in a header value (B2).
  static final RegExp _schemeInTextRe = RegExp(
    r'\b(Bearer|Basic|Token)(\s+)([A-Za-z0-9\-._~+/=]{8,})',
    caseSensitive: false,
  );
  static final RegExp _camelCaseRe = RegExp(r'(?<=[a-z0-9])(?=[A-Z])');
  static final RegExp _nameSepRe = RegExp(r'[-_.\s]+');

  static Map<String, String> redactHeaders(Map<String, String> headers) {
    return headers.map((name, value) {
      if (_isSensitiveName(name)) {
        return MapEntry(name, maskSecret(value));
      }
      return MapEntry(name, value);
    });
  }

  static String redactUrl(String url) {
    final stripped = _redactUserInfo(url);
    final uri = Uri.tryParse(stripped);
    if (uri == null) return _redactUrlByRegex(stripped);
    if (!uri.hasQuery) return stripped;
    final hasSensitive = uri.queryParametersAll.keys.any(
      (key) => _sensitiveQueryKeys.contains(key.toLowerCase()),
    );
    if (!hasSensitive) return stripped;
    return _redactUrlByRegex(stripped);
  }

  static String redactBody(String body) {
    if (body.length < _maxJsonBodyChars) {
      try {
        final decoded = jsonDecode(body);
        final walker = _JsonWalker();
        final redacted = walker.walk(decoded);
        final encoded = walker.changed ? jsonEncode(redacted) : body;
        return _redactKnownPrefixes(encoded);
      } catch (_) {}
    }
    return _redactKnownPrefixes(_redactBodyKeys(body));
  }

  static String redactText(String text) {
    return _redactKnownPrefixes(
      _redactSchemeInText(_redactUrlByRegex(_redactUserInfo(text))),
    );
  }

  static String maskSecret(String value) {
    final scheme = _schemeRe.firstMatch(value);
    if (scheme != null) {
      return '${scheme.group(1)}${scheme.group(2)}${_maskRaw(scheme.group(3)!)}';
    }
    return _maskRaw(value);
  }

  static String _maskRaw(String value) {
    if (_alreadyMaskedRe.hasMatch(value)) return value;
    // B2: constant-shape mask. The old first3+last4 form disclosed 7 of 16
    // characters of a short secret; no secret character is kept now.
    return '***(len=${value.length})';
  }

  static bool _isSensitiveName(String name) {
    final lower = name.toLowerCase();
    if (_exactSensitiveHeaders.contains(lower)) return true;
    for (final needle in _sensitiveNameNeedles) {
      if (lower.contains(needle)) return true;
    }
    return false;
  }

  static bool _isSensitiveBodyName(String name) {
    final lower = name.toLowerCase();
    if (_exactSensitiveHeaders.contains(lower)) return true;
    if (_bodyIgnoredNames.contains(lower)) return false;
    if (lower == 'apikey') return true;
    for (final needle in _bodyStrongNeedles) {
      if (lower.contains(needle)) return true;
    }
    for (final part in _splitNameParts(name)) {
      if (part.isEmpty) continue;
      final word = part.toLowerCase();
      if (word == 'key' || word == 'token') return true;
      if (_exactSensitiveHeaders.contains(word)) return true;
    }
    return false;
  }

  static Iterable<String> _splitNameParts(String name) {
    return name.split(_camelCaseRe).expand((part) => part.split(_nameSepRe));
  }

  static String _redactUserInfo(String text) {
    return text.replaceAllMapped(_userInfoRe, (match) => match.group(1)!);
  }

  static String _redactUrlByRegex(String text) {
    return text.replaceAllMapped(_urlQueryRe, (match) {
      return '${match.group(1)}${maskSecret(match.group(2)!)}';
    });
  }

  static String _redactBodyKeys(String body) {
    final stringsMasked = body.replaceAllMapped(_bodyStringFieldRe, (match) {
      if (!_isSensitiveBodyName(match.group(2)!)) return match.group(0)!;
      return '${match.group(1)}${maskSecret(match.group(3)!)}${match.group(4)}';
    });
    final arraysMasked = stringsMasked.replaceAllMapped(_bodyArrayFieldRe, (
      match,
    ) {
      if (!_isSensitiveBodyName(match.group(2)!)) return match.group(0)!;
      final elements = match.group(3)!.replaceAllMapped(_quotedStringRe, (
        element,
      ) {
        return '"${maskSecret(element.group(1)!)}"';
      });
      return '${match.group(1)}$elements${match.group(4)}';
    });
    return arraysMasked.replaceAllMapped(_bodyScalarFieldRe, (match) {
      if (!_isSensitiveBodyName(match.group(2)!)) return match.group(0)!;
      return '${match.group(1)}"${maskSecret(match.group(3)!)}"';
    });
  }

  static String _redactSchemeInText(String text) {
    return text.replaceAllMapped(_schemeInTextRe, (match) {
      return '${match.group(1)}${match.group(2)}${_maskRaw(match.group(3)!)}';
    });
  }

  static String _redactKnownPrefixes(String text) {
    return text.replaceAllMapped(_knownPrefixRe, (match) {
      return maskSecret(match.group(0)!);
    });
  }
}

/// B9: streaming counterpart of [LogRedactor.redactBody]. Per-chunk
/// redaction let a secret split across chunk boundaries escape (neither
/// half matches a pattern). This buffers up to [flushThreshold] chars and
/// always holds back the last [holdBack] chars un-emitted, so a secret
/// straddling a flush boundary is redacted whole in the next emission.
/// Call [flush] at stream end (and on error/cancel) to emit the tail.
class StreamingBodyRedactor {
  StreamingBodyRedactor({
    this.flushThreshold = 256 * 1024,
    this.holdBack = 4096,
  });

  final int flushThreshold;
  final int holdBack;
  final StringBuffer _buffer = StringBuffer();

  /// Returns redacted text safe to log now ('' while buffering).
  String add(String chunk) {
    _buffer.write(chunk);
    if (_buffer.length <= flushThreshold) return '';
    final all = _buffer.toString();
    final emitEnd = all.length - holdBack;
    if (emitEnd <= 0) return '';
    _buffer
      ..clear()
      ..write(all.substring(emitEnd));
    return LogRedactor.redactBody(all.substring(0, emitEnd));
  }

  String flush() {
    if (_buffer.isEmpty) return '';
    final all = _buffer.toString();
    _buffer.clear();
    return LogRedactor.redactBody(all);
  }
}

class _JsonWalker {
  bool changed = false;

  Object? walk(Object? value, {String? key}) {
    if (key != null && LogRedactor._isSensitiveBodyName(key)) {
      if (value is String) {
        final masked = LogRedactor.maskSecret(value);
        if (masked != value) changed = true;
        return masked;
      }
      // A numeric/boolean secret (PIN-style apiKey) is still a secret (B2).
      if (value is num || value is bool) {
        changed = true;
        return LogRedactor.maskSecret(value.toString());
      }
    }
    if (value is Map) {
      return {
        for (final entry in value.entries)
          entry.key.toString(): walk(entry.value, key: entry.key.toString()),
      };
    }
    if (value is List) {
      return [for (final item in value) walk(item, key: key)];
    }
    return value;
  }
}
