#!/usr/bin/env bash
# Kotlin static analysis via the standalone detekt CLI (no Android SDK/Gradle
# needed). Applicability-gated: with no Kotlin sources it reports NOT_APPLICABLE
# and exits 0. Engine resolution: DETEKT_JAR env > detekt on PATH > not measured.
# A baseline file (.github/ci/detekt-baseline.xml) suppresses known legacy
# findings so only NEW issues fail the gate. Bash 3.2 (macOS) compatible.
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
USE_CONFIG=false
if [[ -n "${DETEKT_CONFIG:-}" && -f "$DETEKT_CONFIG" ]]; then
  USE_CONFIG=true
fi

# --- baseline: DETEKT_BASELINE env > bundled .github/ci/detekt-baseline.xml ---
BASELINE=""
if [[ -n "${DETEKT_BASELINE:-}" && -f "$DETEKT_BASELINE" ]]; then
  BASELINE="$DETEKT_BASELINE"
elif [[ -f ".github/ci/detekt-baseline.xml" ]]; then
  BASELINE=".github/ci/detekt-baseline.xml"
fi

# Build a single INPUT list from all Kotlin dirs. detekt accepts comma-separated
# paths. One invocation is more reliable for baseline matching than per-dir runs.
KOTLIN_ROOT="."
if [[ -d "sample-app" ]]; then
  KOTLIN_ROOT="sample-app"
fi

# NOTE: detekt 1.23.x CLI has NO --no-progress flag. Do not add it back.
run_engine() {
  # detekt 1.23 CLI options used here: --input, --config, --baseline, --base-path
  if [[ "$ENGINE" == "jar" ]]; then
    local args=()
    args+=(java -jar "$DETEKT_JAR" --input "$KOTLIN_ROOT")
    [[ "$USE_CONFIG" == true ]] && args+=(--config "$DETEKT_CONFIG")
    [[ -n "$BASELINE" ]] && args+=(--baseline "$BASELINE")
    "${args[@]}"
  else
    local args=()
    args+=(detekt --input "$KOTLIN_ROOT")
    [[ "$USE_CONFIG" == true ]] && args+=(--config "$DETEKT_CONFIG")
    [[ -n "$BASELINE" ]] && args+=(--baseline "$BASELINE")
    "${args[@]}"
  fi
}

run_engine
rc=$?

if [[ "$rc" -eq 0 ]]; then
  echo "OK: detekt clean over $kt_count Kotlin file(s) (baseline applied: ${BASELINE:-none})."
else
  echo "::error::detekt reported issues (exit $rc)"
fi
exit "$rc"
