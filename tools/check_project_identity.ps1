$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

function Assert-Contains([string]$path, [string]$pattern) {
    $content = Get-Content -Raw -LiteralPath (Join-Path $repoRoot $path)
    if ($content -notmatch $pattern) {
        throw "SoLab identity check failed: $path does not match $pattern"
    }
}

Assert-Contains 'pubspec.yaml' '(?m)^name:\s*solab\s*$'
Assert-Contains 'android/app/build.gradle.kts' 'namespace\s*=\s*"zhou\.solab"'
Assert-Contains 'android/app/build.gradle.kts' 'applicationId\s*=\s*"zhou\.solab\.next"'
Assert-Contains 'android/app/src/main/AndroidManifest.xml' 'android:label="SoLab Next"'
# 深链 scheme 刻意保留 Kelivo 的 psyche.kelivo（改名会断掉已有外链），只断言它未被意外改动。
Assert-Contains 'android/app/src/main/AndroidManifest.xml' 'android:scheme="psyche\.kelivo"'
Assert-Contains 'lib/core/services/local_tools/local_tool_names.dart' "get_solab_tool_map"
Assert-Contains 'lib/features/solab_apk/services/apk_toolchain_service.dart' "solab/workspace"

# ripgrep 不在 ubuntu-latest 预装中，改用内置 Select-String
#（与 rg -n 同义：路径:行号:内容）。
$legacyImports = Get-ChildItem -Recurse -File -Filter *.dart (Join-Path $repoRoot 'lib') |
    Select-String -Pattern 'package:Kelivo/' -SimpleMatch |
    ForEach-Object { "$($_.Path):$($_.LineNumber):$($_.Line)" }
if ($legacyImports) {
    throw "Legacy Dart package imports returned:`n$($legacyImports -join "`n")"
}

Write-Output 'SoLab project identity is consistent.'
