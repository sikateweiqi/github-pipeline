#!/usr/bin/env bash
# Kotlin static analysis via the standalone detekt CLI (no Android SDK/Gradle
# needed). Applicability-gated: with no Kotlin sources it reports NOT_APPLICABLE
# and exits 0. Engine resolution: DETEKT_JAR env > detekt on PATH > not measured.
# Uses POSIX-substituted constructs so it runs on Bash 3.2 (macOS) too.
set -uo pipefail

# Collect Kotlin source paths (avoid mapfile: not available on macOS Bash 3.2).
kt_list="$(find . -type f -name '*.kt' \
  -not -path './.git/*' -not -path '*/build/*' -not -path '*/.gradle/*' \
  -print 2>/dev/null)"

if [[ -z "$kt_list" ]]; then
  echo "NOT_APPLICABLE: no Kotlin sources; detekt skipped."
  exit 0
fi
kt_count="$(printf '%s\n' "$kt_list" | wc -l | tr -d ' ')"

# --- resolve engine ---
ENGINE=""
if [[ -n "${DETEKT_JAR:-}" && -f "$DETEKT_JAR" ]]; then
  ENGINE="jar"
elif command -v detekt >/dev/null 2>&1; then
  ENGINE="cli"
fi

if [[ -z "$ENGINE" ]]; then
  echo "NOT_MEASURED: detekt CLI unavailable (set DETEKT_JAR or install detekt)."
  echo "  $kt_count Kotlin source file(s) detected but not analyzed."
  exit 0
fi

# --- config: DETEKT_CONFIG if provided; otherwise detekt built-in default ---
# Avoid empty-array expansion under `set -u` on Bash 3.2 (macOS).
USE_CONFIG=false
if [[ -n "${DETEKT_CONFIG:-}" && -f "$DETEKT_CONFIG" ]]; then
  USE_CONFIG=true
fi

run_engine() {
  local d="$1"
  if [[ "$ENGINE" == "jar" ]]; then
    if [[ "$USE_CONFIG" == true ]]; then
      java -jar "$DETEKT_JAR" --input "$d" --config "$DETEKT_CONFIG" --no-progress
    else
      java -jar "$DETEKT_JAR" --input "$d" --no-progress
    fi
  else
    if [[ "$USE_CONFIG" == true ]]; then
      detekt --input "$d" --config "$DETEKT_CONFIG"
    else
      detekt --input "$d"
    fi
  fi
}

# De-duplicate parent directories, iterate line by line (Bash 3.2 safe).
scan_dirs="$(printf '%s\n' "$kt_list" | while IFS= read -r f; do dirname "$f"; done | sort -u)"

rc_total=0
while IFS= read -r d; do
  [[ -z "$d" ]] && continue
  run_engine "$d"
  rc=$?
  [[ $rc -ne 0 ]] && rc_total=$rc
done <<< "$scan_dirs"

if [[ "$rc_total" -eq 0 ]]; then
  echo "OK: detekt clean over $kt_count Kotlin file(s)."
else
  echo "::error::detekt reported issues (exit $rc_total)"
fi
exit "$rc_total"
