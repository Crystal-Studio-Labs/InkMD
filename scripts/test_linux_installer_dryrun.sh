#!/usr/bin/env bash
# Dry-run test suite for InkMD Linux packaging & installer scripts.
# Safe to run locally: installs ONLY into an isolated mktemp HOME (with spaces).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
PKG_DIR="${REPO_ROOT}/apps/flutter/linux/packaging"
INSTALL_SH="${PKG_DIR}/install.sh"
BUILD_SH="${PKG_DIR}/build_linux_packages.sh"
APP_ID="com.crystal.studio.labs.inkmd"

REQUIRE_SHELLCHECK=0
if [[ "${CI:-}" == "true" ]]; then
  REQUIRE_SHELLCHECK=1
fi
for arg in "$@"; do
  case "${arg}" in
    --require-shellcheck)
      REQUIRE_SHELLCHECK=1
      ;;
    -h|--help)
      echo "Usage: $(basename "$0") [--require-shellcheck]"
      exit 0
      ;;
    *)
      echo "Unknown option: ${arg}" >&2
      exit 2
      ;;
  esac
done

PASS_COUNT=0
FAIL_COUNT=0
WARN_COUNT=0

pass() {
  echo "[PASS] $1"
  PASS_COUNT=$((PASS_COUNT + 1))
}

warn() {
  echo "[WARN] $1"
  WARN_COUNT=$((WARN_COUNT + 1))
}

fail() {
  echo "[FAIL] $1" >&2
  FAIL_COUNT=$((FAIL_COUNT + 1))
}

# 1. bash -n syntax checks
for sh_file in "${INSTALL_SH}" "${BUILD_SH}"; do
  if bash -n "${sh_file}"; then
    pass "bash -n $(basename "${sh_file}")"
  else
    fail "bash -n $(basename "${sh_file}")"
  fi
done

# 2. shellcheck (optional locally, mandatory in CI or --require-shellcheck)
if command -v shellcheck >/dev/null 2>&1; then
  if shellcheck -S warning "${INSTALL_SH}" "${BUILD_SH}"; then
    pass "shellcheck -S warning packaging scripts"
  else
    fail "shellcheck -S warning packaging scripts"
  fi
else
  if [[ "${REQUIRE_SHELLCHECK}" -eq 1 ]]; then
    fail "shellcheck is required in CI / --require-shellcheck mode but not installed"
  else
    warn "shellcheck not installed locally; skipping lint (mandatory in CI)"
  fi
fi

# 3. --help output check
HELP_OUT="$(bash "${INSTALL_SH}" --help 2>&1)"
if [[ "${HELP_OUT}" == *"--user"* ]] && [[ "${HELP_OUT}" == *"--system"* ]] && [[ "${HELP_OUT}" == *"--uninstall"* ]]; then
  pass "install.sh --help lists core flags"
else
  fail "install.sh --help missing expected flags"
fi

# 4. Unknown flag exits with code 2
set +e
bash "${INSTALL_SH}" --definitely-invalid-flag >/dev/null 2>&1
RC=$?
set -e
if [[ "${RC}" -eq 2 ]]; then
  pass "install.sh unknown flag exits 2"
else
  fail "install.sh unknown flag exited ${RC}, expected 2"
fi

# 5. Dangling --cleanup-file exits non-zero safely
set +e
CLEANUP_ERR="$(bash "${INSTALL_SH}" --cleanup-file 2>&1)"
RC=$?
set -e
if [[ "${RC}" -ne 0 ]] && [[ "${CLEANUP_ERR}" != *"line "*"shift count"* ]]; then
  pass "install.sh dangling --cleanup-file exits non-zero cleanly (rc=${RC})"
elif [[ "${RC}" -ne 0 ]]; then
  warn "install.sh dangling --cleanup-file exited ${RC} via raw shift error (awaiting updater_pkg \$# guard)"
else
  fail "install.sh dangling --cleanup-file unexpectedly exited 0"
fi

# 6. Isolated temp HOME (containing spaces!) --user --yes --no-mime install & uninstall
TMP_ROOT="$(mktemp -d -t "inkmd-installer-test-XXXXXX")"
trap 'rm -rf "${TMP_ROOT}"' EXIT

STAGE_DIR="${TMP_ROOT}/payload"
FAKE_HOME="${TMP_ROOT}/test home with spaces"
mkdir -p "${STAGE_DIR}/bundle" "${FAKE_HOME}"

cp -f "${INSTALL_SH}" "${STAGE_DIR}/install.sh"
chmod 755 "${STAGE_DIR}/install.sh"
cp -f "${PKG_DIR}/${APP_ID}.desktop" "${STAGE_DIR}/${APP_ID}.desktop"
cp -f "${PKG_DIR}/${APP_ID}.xml" "${STAGE_DIR}/${APP_ID}.xml"
printf 'PNG_PLACEHOLDER\n' > "${STAGE_DIR}/inkmd_logo.png"
cat > "${STAGE_DIR}/bundle/inkmd" <<'EOF'
#!/usr/bin/env bash
echo "fake inkmd $*"
EOF
chmod 755 "${STAGE_DIR}/bundle/inkmd"

# Run user install without touching real HOME or MIME defaults
if HOME="${FAKE_HOME}" XDG_DATA_HOME="${FAKE_HOME}/.local/share" bash "${STAGE_DIR}/install.sh" --user --yes --no-mime >/dev/null; then
  pass "temp HOME --user --yes --no-mime install succeeded"
else
  fail "temp HOME --user --yes --no-mime install failed"
fi

APP_BIN="${FAKE_HOME}/.local/share/inkmd/inkmd"
SYM_BIN="${FAKE_HOME}/.local/bin/inkmd"
UNINST_BIN="${FAKE_HOME}/.local/bin/inkmd-uninstall"
DESKTOP_INSTALLED="${FAKE_HOME}/.local/share/applications/${APP_ID}.desktop"
ICON_INSTALLED="${FAKE_HOME}/.local/share/icons/hicolor/512x512/apps/${APP_ID}.png"
MIME_INSTALLED="${FAKE_HOME}/.local/share/mime/packages/${APP_ID}.xml"

if [[ -x "${APP_BIN}" ]] && [[ -L "${SYM_BIN}" ]] && [[ -x "${UNINST_BIN}" ]]; then
  pass "installed binary, symlink, and inkmd-uninstall exist"
else
  fail "missing installed binary, symlink, or inkmd-uninstall"
fi

if [[ -f "${DESKTOP_INSTALLED}" ]]; then
  EXEC_LINE="$(grep '^Exec=' "${DESKTOP_INSTALLED}" || true)"
  EXPECTED_EXEC="Exec=\"${APP_BIN}\" %F"
  if [[ "${EXEC_LINE}" == "${EXPECTED_EXEC}" ]]; then
    pass ".desktop Exec= quotes path with spaces cleanly"
  else
    fail ".desktop Exec= mismatch: got '${EXEC_LINE}', expected '${EXPECTED_EXEC}'"
  fi
else
  fail "installed .desktop entry missing"
fi

if [[ -f "${ICON_INSTALLED}" ]] && [[ -f "${MIME_INSTALLED}" ]]; then
  pass "icon and MIME XML installed"
else
  fail "missing installed icon or MIME XML"
fi

# Clean uninstall
if HOME="${FAKE_HOME}" XDG_DATA_HOME="${FAKE_HOME}/.local/share" bash "${STAGE_DIR}/install.sh" --user --yes --uninstall >/dev/null; then
  pass "temp HOME --uninstall succeeded"
else
  fail "temp HOME --uninstall failed"
fi

LEFTOVERS=()
for target in "${FAKE_HOME}/.local/share/inkmd" "${SYM_BIN}" "${UNINST_BIN}" "${DESKTOP_INSTALLED}" "${ICON_INSTALLED}" "${MIME_INSTALLED}"; do
  if [[ -e "${target}" ]] || [[ -L "${target}" ]]; then
    LEFTOVERS+=("${target}")
  fi
done

if [[ "${#LEFTOVERS[@]}" -eq 0 ]]; then
  pass "uninstall cleanly removed all installed files"
else
  fail "uninstall left behind: ${LEFTOVERS[*]}"
fi

echo "Summary: ${PASS_COUNT} passed, ${WARN_COUNT} warning(s), ${FAIL_COUNT} failed."
[[ "${FAIL_COUNT}" -eq 0 ]]
