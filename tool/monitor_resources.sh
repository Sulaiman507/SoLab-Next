#!/usr/bin/env bash
# Resource monitor for the Android build job (SoLab Next, added 2026-11-27).
#
# Why: the release build was killed 3x at ~900s into assembleRelease with a
# runner shutdown signal (exit 143) and NO OOM trace in the job logs. The
# mitigations (Gradle heap 4G, workers.max=1, arm64-only, swap kept) cap
# Gradle only — Dart AOT and the Kotlin daemon are separate processes, so
# the total can still exceed the runner's 7GB RAM. This samples memory,
# disk and the top processes every 10s so the next failure can be
# attributed to OOM (or ruled out) from evidence instead of guessing.
#
# Usage: bash tool/monitor_resources.sh [log_file] [interval_seconds]
# Started before the build step, stopped after it; the log is uploaded
# as an artifact with `if: always()` so it survives a failed build.
set -u

LOG="${1:-/tmp/resource-monitor.log}"
INTERVAL="${2:-10}"

{
  echo "=== resource monitor started $(date -u +%FT%TZ) ==="
  echo "cpu: $(nproc)"
  df -h / /tmp
} >> "$LOG" 2>&1

while true; do
  {
    echo "--- $(date -u +%FT%TZ) ---"
    free -m
    echo "-- top RSS --"
    ps -eo pid,ppid,comm,%mem,rss --sort=-rss | head -12
    echo "-- disk --"
    df -h / /tmp
    echo "-- dmesg oom --"
    sudo dmesg 2>/dev/null | grep -iE "oom|killed process|out of memory" | tail -5 || true
  } >> "$LOG" 2>&1
  sleep "$INTERVAL"
done
