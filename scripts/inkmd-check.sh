#!/usr/bin/env bash
# InkMD Tester & Analyzer — lightweight, sequential, 8 GB RAM friendly.
#
# Usage:
#   scripts/inkmd-check.sh [--fast | --stress | --full] [--json]

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
WEB_DIR="${REPO_ROOT}/apps/web"
FLUTTER_DIR="${REPO_ROOT}/apps/flutter"

MODE="fast"
JSON_OUT=0

for arg in "$@"; do
  case "${arg}" in
    --fast) MODE="fast" ;;
    --stress) MODE="stress" ;;
    --full) MODE="full" ;;
    --json) JSON_OUT=1 ;;
    -h|--help)
      sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown option: ${arg}" >&2
      exit 2
      ;;
  esac
done

RESULTS_FILE="$(mktemp -t inkmd-check-results-XXXXXX.tsv)"
trap 'rm -f "${RESULTS_FILE}"' EXIT

OVERALL_RC=0

log() {
  if [[ "${JSON_OUT}" -eq 1 ]]; then
    echo "$*" >&2
  else
    echo "$*"
  fi
}

run_step() {
  local name="$1"
  local cwd="$2"
  shift 2
  local start_s end_s elapsed_s rc
  log "==> [${name}]"
  start_s=$(date +%s)
  if [[ "${JSON_OUT}" -eq 1 ]]; then
    (cd "${cwd}" && "$@") >&2
    rc=$?
  else
    (cd "${cwd}" && "$@")
    rc=$?
  fi
  end_s=$(date +%s)
  elapsed_s=$((end_s - start_s))
  local status="pass"
  if [[ "${rc}" -ne 0 ]]; then
    status="fail"
    OVERALL_RC=1
  fi
  printf '%s\t%s\t%d\t%d\n' "${name}" "${status}" "${rc}" "${elapsed_s}" >> "${RESULTS_FILE}"
  log "<-- [${name}] ${status} (exit ${rc}, ${elapsed_s}s)"
}

# 1. Static repo consistency
run_step "consistency" "${REPO_ROOT}" python3 scripts/check_consistency.py

# 2. Linux installer dry-run tests
run_step "linux_installer_dryrun" "${REPO_ROOT}" bash scripts/test_linux_installer_dryrun.sh

# 3. Web typecheck + unit tests (+ build in --full)
run_step "web_typecheck" "${WEB_DIR}" npm run typecheck
run_step "web_test" "${WEB_DIR}" npm test

if [[ "${MODE}" == "stress" ]] || [[ "${MODE}" == "full" ]]; then
  if [[ -f "${WEB_DIR}/tests/perfBudget.test.tsx" ]]; then
    run_step "web_perf_budget" "${WEB_DIR}" npx vitest run tests/perfBudget.test.tsx
  fi
  if [[ -f "${WEB_DIR}/tests/stressRender.test.tsx" ]]; then
    run_step "web_stress_render" "${WEB_DIR}" npx vitest run tests/stressRender.test.tsx
  fi
fi

if [[ "${MODE}" == "full" ]]; then
  run_step "web_build" "${WEB_DIR}" npm run build
fi

# 4. Flutter format, analyze & tests (sequentially, no background daemon leak)
run_step "flutter_format" "${FLUTTER_DIR}" dart format --output=none --set-exit-if-changed lib test
run_step "flutter_analyze" "${FLUTTER_DIR}" flutter analyze --no-fatal-infos
run_step "flutter_test" "${FLUTTER_DIR}" env NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost flutter test --no-pub

if [[ "${MODE}" == "stress" ]] || [[ "${MODE}" == "full" ]]; then
  if [[ -f "${FLUTTER_DIR}/test/perf_budget_test.dart" ]]; then
    run_step "flutter_perf_budget" "${FLUTTER_DIR}" env NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost flutter test --no-pub test/perf_budget_test.dart
  fi
fi

if [[ "${JSON_OUT}" -eq 1 ]]; then
  python3 - "${RESULTS_FILE}" "${MODE}" "${OVERALL_RC}" <<'PY'
import json, sys
rows = []
with open(sys.argv[1], "r", encoding="utf-8") as fh:
    for line in fh:
        name, status, rc, elapsed = line.rstrip("\n").split("\t")
        rows.append({
            "name": name,
            "status": status,
            "exitCode": int(rc),
            "durationSec": int(elapsed),
        })
mode = sys.argv[2]
overall_rc = int(sys.argv[3])
print(json.dumps({
    "mode": mode,
    "ok": overall_rc == 0,
    "passed": sum(1 for r in rows if r["status"] == "pass"),
    "failed": sum(1 for r in rows if r["status"] == "fail"),
    "steps": rows,
}, indent=2))
PY
else
  log ""
  log "=== InkMD Check Summary (mode=${MODE}) ==="
  awk -F'\t' '{printf "  %-24s %-5s (exit %s, %ss)\n", $1, toupper($2), $3, $4}' "${RESULTS_FILE}"
fi

exit "${OVERALL_RC}"
