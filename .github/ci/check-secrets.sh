#!/usr/bin/env bash
# Detect hardcoded secrets with gitleaks.
# Engine resolution order: GITLEAKS_BIN env > gitleaks on PATH > docker image.
# Exit codes: 0 = clean (or engine unavailable, reported as NOT_MEASURED),
#             1 = secrets found, >1 = scan error. Gate blocks on any nonzero.
set -uo pipefail

ENGINE=""
if [[ -n "${GITLEAKS_BIN:-}" && -x "${GITLEAKS_BIN}" ]]; then
  ENGINE="binary"
elif command -v gitleaks >/dev/null 2>&1; then
  ENGINE="binary"
elif command -v docker >/dev/null 2>&1; then
  ENGINE="docker"
fi

if [[ -z "$ENGINE" ]]; then
  echo "NOT_MEASURED: no gitleaks engine available (binary or docker)."
  exit 0
fi

if [[ "$ENGINE" == "binary" ]]; then
  BIN="${GITLEAKS_BIN:-gitleaks}"
  "$BIN" detect --no-banner --redact --source . --exit-code 1
  rc=$?
else
  docker run --rm -v "$PWD":/repo -w /repo zricethezav/gitleaks:latest \
    detect --no-banner --redact --source /repo --exit-code 1
  rc=$?
fi

if [[ "$rc" -eq 0 ]]; then
  echo "OK: no secrets detected."
elif [[ "$rc" -eq 1 ]]; then
  echo "::error::hardcoded secrets detected by gitleaks"
else
  # Engine/infra failure (docker daemon down, image pull failed, gitleaks crash).
  # Fail closed (do not fake a pass) but report the correct cause.
  echo "::error::gitleaks engine failed (exit $rc); scan NOT completed - check docker/engine availability"
fi
exit "$rc"
