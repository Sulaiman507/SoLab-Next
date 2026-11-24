/// 本地 TLS 模拟网关：让测试继续用 `https://<真实域名>/…` 发请求。
///
/// 背景：M3 安全修复后，`resolveProviderBaseUrl` 只接受 `https` 或回环
/// `http` 的 provider baseUrl；原来 `http://<远端域名>` + 明文代理的写法
/// 会在发请求前被拒绝。直接把 fixture 改成 `https` 也不行：Dart 的
/// `HttpClient` 遇到 `https` 会先向代理发 CONNECT 再做 TLS 握手，而明文
/// `HttpServer` 接不住 CONNECT。
///
/// 本文件不碰任何生产代码，只改测试的传输层：
///
/// * 服务端是 `HttpServer.bindSecure`，证书为内嵌的自签名测试证书
///  （SAN 覆盖四个远端域名 + localhost + 127.0.0.1，仅测试用）；
/// * 客户端用 `HttpOverrides` 把 `findProxy` 设为 `DIRECT`，再用
///   `connectionFactory` 把所有连接改道到本地 TLS 端口做 TLS 握手，
///   并用 `badCertificateCallback` / `onBadCertificate` 接受自签名证书。
///   请求的 URI（含远端 host 与 path）原样保留，所以依赖 host 做特性
///   判定（`isVercelProvider` / `isDashScopeProvider` /
///   `isOpenRouterProvider` / 会话头作用域）的逻辑不受影响。
/// * Dio 的 `IOHttpClientAdapter` 内部创建的是 `HttpClient()`，会走当前
///   zone 的 `HttpOverrides`，所以这套做法对 Dio 传输同样生效。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 自签名测试证书（openssl 生成，SAN：ai-gateway.vercel.sh、
/// dashscope.aliyuncs.com、openrouter.ai、opencode.ai、localhost、
/// 127.0.0.1；有效期 10 年）。只用于本地测试，绝不用于生产。
const _testCertificatePem = '''
-----BEGIN CERTIFICATE-----
MIIDcTCCAlmgAwIBAgIUeSLcnhBj402UTX0PtH5u61h6nFEwDQYJKoZIhvcNAQEL
BQAwFDESMBAGA1UEAwwJbG9jYWxob3N0MB4XDTI2MTEyNDIxNDY1MloXDTM2MTEy
MTIxNDY1MlowFDESMBAGA1UEAwwJbG9jYWxob3N0MIIBIjANBgkqhkiG9w0BAQEF
AAOCAQ8AMIIBCgKCAQEAnbsytWMK7TD74zeMVphOFUCRLu2J4VKGkt4KWPVyNqlC
U82uT9blLhGqZrIqoBE3tlowk/EVHU0HflS06lSVpJT/x5i9c2NgBb4CcC0Ywsm0
TDtXPugIgCqf1i6jxduzSz7i393WZg/IXjBRvj2VHyrCTzdUi9BbrGBwty2ONb/m
CtXM/GgHDl98r/hBAkyh2zCeLpOWE2yWSVnJh1/d4czE4vSCZaaYrma7yngtQBFh
M/tuu0PsvQkMKE0edoi1iswp3YZbIQBp1HiKbIxJubv4dH+xgtaIpKI5oiJDO6xj
unK2855IEZ5J5p1UXT69fuorCtfK/LfrgW0x11KvaQIDAQABo4G6MIG3MB0GA1Ud
DgQWBBQGslJjFXVgXbOeWNCjchOWX85hVjAfBgNVHSMEGDAWgBQGslJjFXVgXbOe
WNCjchOWX85hVjAPBgNVHRMBAf8EBTADAQH/MGQGA1UdEQRdMFuCFGFpLWdhdGV3
YXkudmVyY2VsLnNoghZkYXNoc2NvcGUuYWxpeXVuY3MuY29tgg1vcGVucm91dGVy
LmFpggtvcGVuY29kZS5haYIJbG9jYWxob3N0hwR/AAABMA0GCSqGSIb3DQEBCwUA
A4IBAQBYOWQ6Xr/baPjUhQBUJWhGleAPNG7malC+KIjwPMcOh4d/ZIMacUp+JihB
pUj1u5p1E7yLoFjznnKfaI98R1A0i03lT8lni4KihdTZORwYvRs7Z+omAH4gUFpl
RmO3NwtJhdx5TAlUOvv02C+Sx18ml0bvGYKE2OzhBuwDqcJuVJ0kFt+U/YczAWIX
+hKUrDOfw4BWwh/InWIkPSmulOY/M/jcwuxYTHheHf8JSIWfug8x7iNRdL9ePOor
0qzsB5nMWCIlhRBxi0usc4P2LefHXCq10E0SBrFLWIcGcEOKIxD8fFAtYmc1jyQN
SkValM3g3hFJpVOOO+PERNWhQ5EH
-----END CERTIFICATE-----
''';

/// 与上面证书配对的私钥，仅测试用。
const _testPrivateKeyPem = '''
-----BEGIN PRIVATE KEY-----
MIIEvAIBADANBgkqhkiG9w0BAQEFAASCBKYwggSiAgEAAoIBAQCduzK1YwrtMPvj
N4xWmE4VQJEu7YnhUoaS3gpY9XI2qUJTza5P1uUuEapmsiqgETe2WjCT8RUdTQd+
VLTqVJWklP/HmL1zY2AFvgJwLRjCybRMO1c+6AiAKp/WLqPF27NLPuLf3dZmD8he
MFG+PZUfKsJPN1SL0FusYHC3LY41v+YK1cz8aAcOX3yv+EECTKHbMJ4uk5YTbJZJ
WcmHX93hzMTi9IJlppiuZrvKeC1AEWEz+267Q+y9CQwoTR52iLWKzCndhlshAGnU
eIpsjEm5u/h0f7GC1oikojmiIkM7rGO6crbznkgRnknmnVRdPr1+6isK18r8t+uB
bTHXUq9pAgMBAAECggEAMAD8flK9zRFG39CUj/g7b2FerisR9vbgSQt1l7xffb5G
lu22msrapgovU6Dusxd6Xq+VMDlDhU7ftHWAN/71KglEzRCxu8/nNegtosk+y22K
x1aaB2WjzKnsSkmYg0uJhiGF977ylM5B21SWVDE21Kz1RRmgTArmE5CoTT96k+Wv
5wl4BY1U4Ir9jN/zul42jwz0rIa3rtnqHbw3Vuw2SNycJwDu7Fwru22I1orUK3zr
Uky12ec85MGQ6PJINnLMwDInLuzwuoHHqkJuy7ueXrk0U43mCRwJ8xkrUfBK9vNj
T2FF8tOoNW4PHUy8MEX8cUzmpvcBGjA5fPd8SKlJXwKBgQDeE3GBLf+cH1TqpIeb
51Ulu7hut7XX7oWZgxjG8ydhJWNYq+4zyWagcsS62Uv2DtjE9e1Q+4N+t1bqQ/8o
TZr1i2Bo6gf3x89YwSNCFtaQOE+ty7GrxxL4Q1CiOolFJ9DDy1Jn/1IUDHwxhVS0
/pZtygd8+Qz2FlOlP1iFimYaPwKBgQC103mJiSvm1noSuTTQOgwhf4oA/tqo4C69
4zY4qEmX9uVOQ1hZY1GzMuHi6EG2Ie1XkOkxyHCXqLNWNP7dLhg5i4W2yOsjCHQB
W8xThLMmX7RfSc3HAkJSSgjYBV6/pSbXPI78klvpqnnv7rHochFwmvlB3a/M4c4v
t6sxJ0c8VwKBgA01ZtjiHYPxsSFLq+0v8zaNVcjwEFbJjxS0YXLj34G9sY0CnOZj
okEE0oKyjfwSof4FCpp4eze8O+UvKiwBgaf9JDzZPqQUNFb5FdnGdfiaANM7fFPV
QWGWz2L2zFdaqOYcX8hjvUQIAhMH9SPWyKe7Dnr2bTjt1wfLHr7CnpQNAoGAMrac
FG9M7mJtw+EiSN2X2pP/As4SYL2+a7n+uoi9lgQH6u8/qhbYh7muZSJQiaMm1qCV
WgxE0xf7hRTc7QXZPdubXOLnKmtGJ8bZ04WUjiRtY5JrMZGAvADoPJAq4BsJHUlH
vEx6FE83GWOi/WkrUhP3Z5aUXPmyD38T4W7KIJsCgYAucwUTMLwUjHLDk9yBhaVm
SK4dvatvzvh4rwCp5vKza7bRav29/nxGifyHyk1tELkxu1eYCKyHk0cgPpo75kD3
kn4YbvllwaS53dbSJWN65ww2Mk65dYf4QfykVmSuxINLEChXx5eLNK4LfijtaTnf
MTI+RuVgbiEiUm+K60L4+g==
-----END PRIVATE KEY-----
''';

SecurityContext _testServerContext() {
  return SecurityContext()
    ..useCertificateChainBytes(utf8.encode(_testCertificatePem))
    ..usePrivateKeyBytes(utf8.encode(_testPrivateKeyPem));
}

/// 绑定一个本地 TLS 模拟服务器：用法与原来的
/// `HttpServer.bind(InternetAddress.loopbackIPv4, 0)` 相同，
/// `server.port` 照常取，`server.listen` 照常接请求。
Future<HttpServer> bindTlsMockServer() {
  return HttpServer.bindSecure(
    InternetAddress.loopbackIPv4,
    0,
    _testServerContext(),
  );
}

/// 配合 [bindTlsMockServer] 的 `HttpOverrides`：把 zone 内所有
/// `HttpClient` 的连接改道到本地 TLS 模拟服务器。
///
/// 注意 `connectionFactory` 故意忽略 URI 的 host/port：测试的 URI
/// 仍是 `https://<远端域名>/…`（守卫与 host 判定都认它），但 socket
/// 实际连的是本地模拟服务器。
class TlsMockHttpOverrides extends HttpOverrides {
  TlsMockHttpOverrides(this.port);

  final int port;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    final client = super.createHttpClient(context);
    client.findProxy = (_) => 'DIRECT';
    client.badCertificateCallback = (_, _, _) => true;
    client.connectionFactory = (uri, proxyHost, proxyPort) async {
      final socket = await SecureSocket.connect(
        InternetAddress.loopbackIPv4,
        port,
        onBadCertificate: (_) => true,
      );
      return ConnectionTask.fromSocket(
        Future<Socket>.value(socket),
        () async => socket.close(),
      );
    };
    return client;
  }
}
