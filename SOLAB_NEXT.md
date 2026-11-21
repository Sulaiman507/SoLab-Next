# SoLab Next

Fork starting point, created 2026-11-21 from the SoLab 2.5.0+207 open-source
snapshot (author: 永闲居士, MT Manager forum; AGPL-3.0).

## What was changed from the snapshot

1. **Path repair** — the snapshot ZIP was made on Windows: every path used
   backslashes, so on Linux it extracted as 4,172 flat files with `\` in
   their names. All paths were converted to real directories here.
2. **Fixed 12 broken imports** in 5 files (the snapshot as published did not
   compile): `../../../core/...` / `../../../../core/...` with one `../` too
   many, pointing at a nonexistent root `core/` — fixed to reach `lib/core/`:
   - `lib/features/dev_assistant/builtin_dev_assistant.dart` (2)
   - `lib/features/home/services/subagent_tool_handler.dart` (2)
   - `lib/features/home/services/todo_tool_handler.dart` (1)
   - `lib/features/runtime/models/tool_result.dart` (1)
   - `lib/features/workflow/services/workflow_generation.dart` (6)
   Verified afterwards: import graph from `lib/main.dart` reaches 965 files
   with 0 broken imports (the only remaining "missing" import is the l10n
   file, generated at build time by `flutter gen-l10n`).
3. **Renamed to SoLab Next** (display name only): pubspec description,
   README title, and `android:label`. The Dart package name (`solab`) and
   Android applicationId (`zhou.solab`) are UNCHANGED, so it still installs
   as the same app as the original SoLab — change `applicationId` if you
   want both installed side by side.

## Known issues carried over (see audit)

- DPatch payload (`pandora_loader.dex` + `libpandora.so`) and
  `apk-data-multiplexing.jar` have NO redistribution license. The author's
  own NOTICE says: get permission or remove them before any public release.
- Build needs Flutter >= 3.44.1 + JDK 21; the build script is PowerShell
  (`tools/build_android_arm64.ps1`); PRoot libs are fetched at build time
  from the Termux pool with SHA-256 verification.

Original untouched snapshot kept at `~/workspace/solab-audit/`.
