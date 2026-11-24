import 'package:dio/dio.dart' show CancelToken;
import 'package:http/http.dart' as http;

import '../../providers/settings_provider.dart';
import 'dio_http_client.dart';

/// Bounded stall timeout for model HTTP requests.
///
/// This is an *inactivity* bound, not a total-time bound:
/// [DioHttpClient] applies it as Dio's `receiveTimeout`, which the IO
/// adapter only uses for the wait for response headers, and as a
/// `Stream.timeout` on the response body, whose timer resets on every
/// chunk and suspends while the consumer is paused. A long generation
/// that keeps streaming tokens is therefore unaffected; only a stream
/// that goes silent for this long is cut off. The same value also bounds
/// connection establishment (`connectTimeout`) and request-body upload
/// (`sendTimeout`), which were previously unbounded as well.
///
/// 120 seconds leaves headroom for slow first tokens (reasoning models
/// can take tens of seconds before the first token) while still cutting
/// a dead stream off far sooner than "hangs forever until force-stop".
const Duration kProviderHttpTimeout = Duration(seconds: 120);

/// HTTP client for requests to [config]'s endpoint, routed through the
/// provider's proxy when one is configured.
///
/// [timeout] overrides [kProviderHttpTimeout]; it exists as a test seam
/// so tests can observe the stall behaviour without waiting 120 seconds.
http.Client providerHttpClient(
  ProviderConfig config, {
  CancelToken? cancelToken,
  Duration? timeout,
}) {
  final effectiveTimeout = timeout ?? kProviderHttpTimeout;
  final host = (config.proxyHost ?? '').trim();
  final port = (config.proxyPort ?? '').trim();
  if (config.proxyEnabled == true && host.isNotEmpty && port.isNotEmpty) {
    final user = (config.proxyUsername ?? '').trim();
    final pass = (config.proxyPassword ?? '').trim();
    return DioHttpClient(
      proxy: NetworkProxyConfig(
        enabled: true,
        type: ProviderConfig.resolveProxyType(config.proxyType),
        host: host,
        port: int.tryParse(port) ?? 8080,
        username: user.isEmpty ? null : user,
        password: pass.isEmpty ? null : pass,
      ),
      cancelToken: cancelToken,
      timeout: effectiveTimeout,
    );
  }
  return DioHttpClient(cancelToken: cancelToken, timeout: effectiveTimeout);
}
