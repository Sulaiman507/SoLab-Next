import 'dart:convert';

/// **开发助手专属内置技能**：只在开发助手（`builtin-dev-agent`）下可见。
///
/// 与具体技术栈绑定（Android/Flutter/Web 前后端/排错/依赖构建）；
/// 与栈无关的通用方法论在 [SolabGeneralSkills]（对所有助手生效）。
/// 两者都由 `SolabBuiltinSkills` 合成，随包发布、只读，按 `get_solab_skill` 读取。
class SolabDevSkills {
  const SolabDevSkills._();

  static const activationHints = <String, String>{
    'dev_android_native':
        'Android native: Kotlin/Java, Gradle/AGP, Manifest, permissions, packaging and signing',
    'dev_flutter_dart':
        'Flutter/Dart implementation and typical errors (constraints, rebuild, lifecycle)',
    'dev_web_frontend':
        'Web frontend: performance budgets, accessibility, state and component boundaries',
    'dev_web_backend_api':
        'Backend APIs: contracts, error taxonomy, pagination, idempotency and retries',
    'dev_debug_perf':
        'Debugging and performance: how to localise, observability, before/after comparison',
    'dev_deps_build':
        'Dependency and build triage: lockfiles, native assets, plugin registration order',
  };

  static const activationRules = <String, List<String>>{
    'dev_android_native': [
      'Before changing an API, check minSdk/targetSdk and the AGP/Gradle versions; APIs above minSdk need a version branch or a compat library.',
      'Permissions and components must change in sync with the Manifest; any component with an intent-filter must declare android:exported explicitly.',
      'For crashes that only appear in release (reflection/JNI/serialization), suspect R8/ProGuard stripping first — do not hunt for them in debug builds.',
      'For packaging/install failures, classify first: toolchain environment, cache, plugin registration order, native ABI/alignment — business code last.',
    ],
    'dev_flutter_dart': [
      'For overflow/constraint errors, check whether a constraint is unbounded first (bound it with Expanded/Flexible/SizedBox); do not hide it with clip.',
      'Never create a Future/Stream inside build; async callbacks need a mounted guard and must be cancelled in dispose.',
      'Before lifting state to a shared layer, confirm who really needs to read it across pages; keep one source of truth per data flow.',
      'Measure jank before changing anything: look at rebuild scope and repaint boundaries, prefer const and local select over blindly adding caches.',
    ],
    'dev_web_frontend': [
      'Judge performance by metrics: LCP (preload critical images/fonts), CLS (reserve sizes), INP (split long tasks, batch DOM reads/writes).',
      'One responsibility per component; separate data fetching from presentation; reuse existing tokens, never introduce one-off magic numbers.',
      'Cover the loading/empty/error/overlong states; interactions must be keyboard reachable, meet contrast, and respect reduced-motion.',
      'Bundle: split by route, remove duplicate dependencies, check the bundle report, ship with source maps.',
    ],
    'dev_web_backend_api': [
      'Define the contract first (fields, types, error codes, pagination, idempotency, timeouts), then implement; callers code against the contract.',
      'Return structured error information with an error taxonomy (validation/unauthenticated/unauthorized/not-found/conflict/rate-limited/server) and a retryable flag.',
      'Never use an empty array or 200 to mean "unknown/failure"; it disguises a production problem as "no data".',
      'Retryable writes need an idempotency key; clients retry only idempotent operations, with jittered backoff.',
    ],
    'dev_debug_perf': [
      'Reproduce first and capture observability data (logs, timings, frame/memory curves) before forming a hypothesis; "optimisation" without data is not accepted.',
      'Change one variable at a time and re-measure; the conclusion must state the root cause, not just "it works now".',
      'Performance claims need a before/after comparison (metric, method, sample) and a note on whether correctness is affected.',
    ],
    'dev_deps_build': [
      'Read the lockfile and version constraints first, then make the minimal resolution change; avoid latest-style upgrades.',
      'Classify build failures: toolchain/environment, cache, plugin registration order, native assets, code — exclude them one class at a time instead of changing things at random.',
      'After changing a native dependency, clear the cache, rebuild, and verify the generated artifacts (registry/asset manifest); never hand-edit generated files.',
      'Record the exact commands that reproduce and fix the failure, so next time they can be followed directly.',
    ],
  };

  static const skillNames = <String>[
    'dev_android_native',
    'dev_flutter_dart',
    'dev_web_frontend',
    'dev_web_backend_api',
    'dev_debug_perf',
    'dev_deps_build',
  ];

  static String read(String skill) {
    final payload = switch (skill) {
      'dev_android_native' => {
        'name': 'Android Native (Kotlin / Gradle / Packaging)',
        'checks': [
          'minSdk/targetSdk + AGP/Gradle plugin versions before choosing APIs.',
          'Manifest: android:exported explicit on every component with an intent-filter; permission + component changed together.',
          'Release-only crashes: assume R8/ProGuard stripped reflection/JNI/serialization entry points until proven otherwise.',
          'Native libs: correct ABI (arm64-v8a), 16 KB page alignment on Android 15+ (LOAD segment align 0x4000, NDK r27+).',
          'Signing: v2/v3 for targetSdk 30+; debug-signed builds cannot upgrade a release install (signature mismatch).',
        ],
        'failureTriage': [
          'INSTALL_FAILED_NO_MATCHING_ABIS -> abiFilters/splits vs device ABI.',
          'ClassNotFoundException only in release -> missing -keep rules.',
          'Installs then crashes on launch -> native lib alignment / packaging (extractNativeLibs).',
        ],
        'output': ['Constraint check', 'Change', 'Build+verify evidence', 'Residual risk'],
      },
      'dev_flutter_dart' => {
        'name': 'Flutter / Dart Implementation',
        'symptomTable': [
          'RenderFlex overflowed -> unbounded constraints: Expanded/Flexible or an explicit bound.',
          'ListView/GridView inside Column -> explicit height, or shrinkWrap+NeverScrollableScrollPhysics only for short lists.',
          'FutureBuilder refetching every rebuild -> create the Future in State, not in build().',
          'setState() called after dispose -> if (!mounted) return + cancel subscriptions in dispose().',
          'Whole-page rebuild storms -> context.select / Selector; const constructors; split widgets.',
          'Jank -> measure rebuild scope and repaint boundaries before adding caches.',
        ],
        'rules': [
          'One source of truth per data flow; derive instead of duplicating.',
          'Async boundaries wire success, error and cancellation explicitly.',
          'Test with system font scale >= 1.3x - fixed-height rows break first.',
        ],
        'output': ['State plan', 'Change', 'Edge cases', 'Verification'],
      },
      'dev_web_frontend' => {
        'name': 'Web Frontend',
        'budgets': [
          'LCP: preload hero image/critical font, fetchpriority="high", never lazy-load above-the-fold media.',
          'CLS: reserve space (width/height or aspect-ratio), font-display: swap with metric-matched fallback.',
          'INP: split tasks > 50 ms, batch DOM reads then writes, debounce scroll/resize.',
          'Bundle: route-level split, tree-shake, dedupe; ship source maps.',
        ],
        'a11y': [
          'Contrast >= 4.5:1; visible focus-visible styles; one H1; labels on all inputs.',
          'All actions keyboard reachable; respect prefers-reduced-motion.',
        ],
        'structure': [
          'Data fetching separate from presentation; components single-purpose.',
          'Reuse design tokens; cover loading/empty/error/long-content states.',
        ],
        'output': ['Component plan', 'Change', 'States covered', 'Budget check'],
      },
      'dev_web_backend_api' => {
        'name': 'Backend API Contract',
        'errorEnvelope': '{code, message, retryable, details}',
        'statusMapping': [
          '400 validation, 401 unauthenticated, 403 unauthorized, 404 not found,',
          '409 conflict/stale version, 422 semantically invalid, 429 rate limited (+Retry-After), 5xx server.',
        ],
        'rules': [
          'Never return empty success to mean unknown/failure.',
          'Retryable writes need an idempotency key; clients retry only idempotent operations with jittered backoff.',
          'Prefer cursor pagination over offset for mutable datasets.',
          'Watch N+1 queries on list endpoints; log request ids, never secrets.',
        ],
        'output': ['Contract', 'Implementation', 'Error matrix', 'Test evidence'],
      },
      'dev_debug_perf' => {
        'name': 'Debugging and Performance',
        'steps': [
          'Reproduce deterministically; capture logs/timings/memory before hypothesising.',
          'Form one hypothesis, change one variable, re-measure.',
          'Explain the root cause and why the fix addresses it.',
          'For performance: state metric, method, sample size, and before/after numbers; confirm correctness unchanged.',
        ],
        'antiPatterns': [
          'Adding caches or sleeps to hide a symptom.',
          'Optimising without a measurement, or measuring on a debug build.',
          'Closing a bug without a regression case.',
        ],
        'output': ['Repro', 'Root cause', 'Fix', 'Measurement'],
      },
      'dev_deps_build' => {
        'name': 'Dependencies and Build Triage',
        'triageOrder': [
          'Toolchain/env (JDK, SDK, Flutter/Node version) ->',
          'cache/state (clean build, lockfile drift) ->',
          'plugin/registrant generation order ->',
          'native assets (ABI, alignment, packaging) ->',
          'application code.',
        ],
        'rules': [
          'Read the lockfile/constraints before changing versions; make the minimal resolution change.',
          'Never hand-edit generated registrants or asset manifests - fix the generator and rebuild.',
          'Record the exact commands that reproduce and fix the failure.',
        ],
        'output': ['Cause class', 'Change', 'Commands', 'Verification'],
      },
      _ => <String, dynamic>{},
    };
    return jsonEncode(payload);
  }
}
