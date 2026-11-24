/// 自定义 provider baseUrl 的安全校验（审计 M3 修复）。
///
/// 自定义 baseUrl 以前会被原样拼进请求 URL，并随 `Authorization: Bearer`
/// 一起发出；用户一旦填了 `http://…`，密钥就会以明文经过网络。
/// 本文件是唯一的校验入口：保存入口（新增 / 详情页）先校验再落盘，
/// 发请求的地方（`model_provider` / `openai_provider`）再兜底一次，
/// 已落盘的旧 `http` 地址也永远不会被用来发送凭据。
///
/// 规则：只接受 `https`，或 host 为 `localhost` / `127.0.0.1` 的 `http`
/// （本地自托管网关的真实场景）；其余一律拒绝。
/// 无论哪种情况，URL 中的 userinfo（`user:password@`）都会先去掉再使用。
library;

/// 可接受 `http` 的本地回环 host（不含端口比较，端口不限）。
bool isProviderBaseUrlLoopbackHost(String host) {
  final h = host.toLowerCase();
  return h == 'localhost' || h == '127.0.0.1';
}

/// 解析并校验 baseUrl：合法时返回去掉 userinfo 后的 [Uri]，否则返回 null。
///
/// 拒绝：空串、相对地址、无 host、非 http(s) scheme，
/// 以及非回环 host 的 `http`。
Uri? safeProviderBaseUri(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text);
  if (uri == null || !uri.isAbsolute || uri.host.isEmpty) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'https') return _withoutUserinfo(uri);
  if (scheme == 'http' && isProviderBaseUrlLoopbackHost(uri.host)) {
    return _withoutUserinfo(uri);
  }
  return null;
}

/// 与 [safeProviderBaseUri] 相同，但返回字符串形式；不安全时返回 null。
String? sanitizeProviderBaseUrl(String raw) {
  return safeProviderBaseUri(raw)?.toString();
}

/// 仅判断是否可接受，不去掉 userinfo：供保存入口校验用户输入。
bool isSafeProviderBaseUrl(String raw) => safeProviderBaseUri(raw) != null;

/// 返回可安全使用的 baseUrl（已去掉 userinfo）；不安全时抛 [StateError]。
///
/// 发请求的地方必须用这个返回值拼 URL，禁止再用原始字符串，
/// 这样已落盘的旧 `http` 地址也发不出去。错误信息用英文：
/// 它面向开发者 / 模型，不面向最终用户。
String resolveProviderBaseUrl(String raw) {
  final safe = sanitizeProviderBaseUrl(raw);
  if (safe == null) {
    throw StateError(
      'Refusing to use an insecure provider base URL: '
      'only https, or http on localhost, is allowed.',
    );
  }
  return safe;
}

/// 去掉 [uri] 中的 userinfo（`user:password@`），避免凭据随 URL 泄露或被记录。
Uri _withoutUserinfo(Uri uri) {
  if (uri.userInfo.isEmpty) return uri;
  return uri.replace(userInfo: '');
}
