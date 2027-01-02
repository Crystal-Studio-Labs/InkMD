#!/usr/bin/env bash
# InkMD Linux Setup Wizard & Uninstaller
# Copyright (c) 2026 Crystal Studio Labs

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_ID="com.crystal.studio.labs.inkmd"
APP_NAME="InkMD"
VERSION="1.0.4"

MODE=""
UNINSTALL=0
NON_INTERACTIVE=0
ASSOCIATE_MD=1
MIME_FLAG_SET=0
RELAUNCH=0
CLEANUP_FILE=""
WAIT_PID=""

usage() {
  cat <<EOF
InkMD Linux Setup Wizard (${VERSION})

Usage:
  $(basename "$0") [options]

Options:
  --user               Install for current user (~/.local/share/inkmd)
  --system             Install system-wide (/opt/inkmd, requires root/pkexec/sudo)
  --uninstall          Remove an existing InkMD installation
  --no-mime            Skip setting InkMD as default .md/.markdown handler
  --yes                Run without interactive prompts
  --relaunch           Relaunch InkMD after installation completes
  --cleanup-file PATH  Delete temporary installer file after completion
  --wait-pid PID       Wait for running InkMD PID to exit before swapping files
  -h, --help           Show this help message
EOF
}

escape_sed_replacement() {
  printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --user)
      MODE="user"
      shift
      ;;
    --system)
      MODE="system"
      shift
      ;;
    --uninstall)
      UNINSTALL=1
      shift
      ;;
    --no-mime)
      ASSOCIATE_MD=0
      MIME_FLAG_SET=1
      shift
      ;;
    --yes|--non-interactive)
      NON_INTERACTIVE=1
      shift
      ;;
    --relaunch)
      RELAUNCH=1
      shift
      ;;
    --cleanup-file)
      if [[ $# -lt 2 ]] || [[ -z "${2:-}" ]]; then
        echo "Error: --cleanup-file requires a file path." >&2
        exit 2
      fi
      CLEANUP_FILE="$2"
      shift 2
      ;;
    --wait-pid)
      if [[ $# -lt 2 ]] || [[ ! "${2:-}" =~ ^[0-9]+$ ]]; then
        echo "Error: --wait-pid requires a numeric PID." >&2
        exit 2
      fi
      WAIT_PID="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

HAS_GUI=0
if [[ "${NON_INTERACTIVE}" -eq 0 ]] && [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && command -v zenity >/dev/null 2>&1; then
  HAS_GUI=1
fi

msg_info() {
  if [[ "${HAS_GUI}" -eq 1 ]]; then
    zenity --info --title="${APP_NAME} Setup" --width=400 --text="$1" >/dev/null 2>&1 || true
  else
    echo "$1"
  fi
}

msg_error() {
  if [[ "${HAS_GUI}" -eq 1 ]]; then
    zenity --error --title="${APP_NAME} Setup Error" --width=420 --text="$1" >/dev/null 2>&1 || true
  fi
  echo "Error: $1" >&2
}

is_dpkg_managed_install() {
  command -v dpkg >/dev/null 2>&1 && dpkg -S /opt/inkmd/inkmd >/dev/null 2>&1
}

wait_for_target_pid() {
  if [[ -z "${WAIT_PID}" ]]; then
    return 0
  fi
  local attempts=0
  while kill -0 "${WAIT_PID}" >/dev/null 2>&1 && [[ "${attempts}" -lt 150 ]]; do
    sleep 0.1
    attempts=$((attempts + 1))
  done
}

should_set_mime_default() {
  # Never silently hijack user MIME defaults during non-interactive auto-updates.
  [[ "${ASSOCIATE_MD}" -eq 1 ]] && [[ "${NON_INTERACTIVE}" -eq 0 ]] && command -v xdg-mime >/dev/null 2>&1
}

show_completion_and_launch() {
  local installed_dir="$1"
  if [[ -n "${CLEANUP_FILE}" ]] && [[ -f "${CLEANUP_FILE}" ]]; then
    rm -f "${CLEANUP_FILE}" || true
  fi
  if [[ "${RELAUNCH}" -eq 1 ]] && [[ "${NON_INTERACTIVE}" -eq 1 ]]; then
    nohup "${installed_dir}/inkmd" </dev/null >/dev/null 2>&1 &
    return
  fi
  if [[ "${HAS_GUI}" -eq 1 ]]; then
    if zenity --question \
      --title="InkMD Installation Complete" \
      --width=420 \
      --ok-label="Launch InkMD" \
      --cancel-label="Finish" \
      --text="InkMD is installed at:\n${installed_dir}\n\nLaunch InkMD now?" 2>/dev/null; then
      nohup "${installed_dir}/inkmd" </dev/null >/dev/null 2>&1 &
    fi
  else
    echo "InkMD installed successfully at ${installed_dir}"
    echo "Run 'inkmd' (or '${installed_dir}/inkmd') to start InkMD."
    echo "Run 'inkmd-uninstall' to remove InkMD."
  fi
}

if [[ "${UNINSTALL}" -eq 0 ]] && [[ -z "${MODE}" ]]; then
  if [[ "${HAS_GUI}" -eq 1 ]]; then
    CHOICE=$(zenity --list \
      --radiolist \
      --title="InkMD Setup Wizard — Crystal Studio Labs" \
      --text="Choose how you want to install InkMD on Linux:" \
      --width=540 --height=280 \
      --column="Select" --column="Action" --column="Details" \
      TRUE "user" "Install for Current User (~/.local, no password needed)" \
      FALSE "system" "Install System-Wide (/opt/inkmd, all users)" \
      FALSE "uninstall" "Uninstall existing InkMD installation" 2>/dev/null) || exit 0

    case "${CHOICE}" in
      user) MODE="user" ;;
      system) MODE="system" ;;
      uninstall) UNINSTALL=1 ;;
      *) exit 0 ;;
    esac

    if [[ "${UNINSTALL}" -eq 0 ]] && [[ "${MIME_FLAG_SET}" -eq 0 ]]; then
      if zenity --question \
        --title="File Associations — InkMD Setup" \
        --width=440 \
        --ok-label="Yes, Associate" \
        --cancel-label="Skip" \
        --text="Register .md and .markdown files with InkMD so double-clicking opens them in InkMD?" 2>/dev/null; then
        ASSOCIATE_MD=1
      else
        ASSOCIATE_MD=0
      fi
    fi
  elif [[ "${NON_INTERACTIVE}" -eq 1 ]]; then
    MODE="user"
  else
    echo "=== InkMD Setup Wizard (Crystal Studio Labs) ==="
    echo "1) Install for Current User (~/.local/share/inkmd) [Recommended]"
    echo "2) Install System-Wide (/opt/inkmd)"
    echo "3) Uninstall InkMD"
    read -r -p "Select option [1]: " REPLY_OPT
    case "${REPLY_OPT:-1}" in
      1) MODE="user" ;;
      2) MODE="system" ;;
      3) UNINSTALL=1 ;;
      *) MODE="user" ;;
    esac
  fi
fi

if [[ "${UNINSTALL}" -eq 1 ]] && [[ -z "${MODE}" ]]; then
  if [[ -d "/opt/inkmd" ]] && [[ ! -d "${HOME}/.local/share/inkmd" ]]; then
    MODE="system"
  elif [[ -d "${HOME}/.local/share/inkmd" ]]; then
    MODE="user"
  elif [[ -d "/opt/inkmd" ]]; then
    MODE="system"
  else
    msg_info "InkMD does not appear to be installed via Setup Wizard."
    exit 0
  fi
fi

# Never overwrite or wipe a dpkg-managed /opt/inkmd installation.
if [[ "${MODE}" == "system" ]] && is_dpkg_managed_install; then
  if [[ "${UNINSTALL}" -eq 1 ]]; then
    msg_error "InkMD is managed by dpkg/apt. Uninstall with: sudo apt remove inkmd"
  else
    msg_error "InkMD is managed by dpkg/apt. Update via your package manager instead of the .run installer."
  fi
  exit 3
fi

# Elevate only for system-wide root copy/removal, keeping desktop launch unprivileged.
if [[ "${MODE}" == "system" ]] && [[ "$(id -u)" -ne 0 ]]; then
  ELEVATE_ARGS=("--system" "--yes")
  if [[ "${UNINSTALL}" -eq 1 ]]; then
    ELEVATE_ARGS+=("--uninstall")
  fi
  if [[ "${ASSOCIATE_MD}" -eq 0 ]] || [[ "${NON_INTERACTIVE}" -eq 1 ]]; then
    ELEVATE_ARGS+=("--no-mime")
  fi
  if [[ "${RELAUNCH}" -eq 1 ]]; then
    ELEVATE_ARGS+=("--relaunch")
  fi
  if [[ -n "${CLEANUP_FILE}" ]]; then
    ELEVATE_ARGS+=("--cleanup-file" "${CLEANUP_FILE}")
  fi
  if [[ -n "${WAIT_PID}" ]]; then
    ELEVATE_ARGS+=("--wait-pid" "${WAIT_PID}")
  fi

  if [[ "${HAS_GUI}" -eq 1 ]] && command -v pkexec >/dev/null 2>&1; then
    if ! pkexec "${SCRIPT_DIR}/install.sh" "${ELEVATE_ARGS[@]}"; then
      msg_error "System-wide operation was cancelled or failed."
      exit 1
    fi
    if [[ "${UNINSTALL}" -eq 1 ]]; then
      msg_info "InkMD has been uninstalled from /opt/inkmd."
      exit 0
    fi
    if should_set_mime_default; then
      xdg-mime default "${APP_ID}.desktop" text/markdown >/dev/null 2>&1 || true
      xdg-mime default "${APP_ID}.desktop" text/x-markdown >/dev/null 2>&1 || true
    fi
    show_completion_and_launch "/opt/inkmd"
    exit 0
  elif [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && command -v pkexec >/dev/null 2>&1; then
    if ! pkexec "${SCRIPT_DIR}/install.sh" "${ELEVATE_ARGS[@]}"; then
      msg_error "System-wide operation was cancelled or failed."
      exit 1
    fi
    exit 0
  elif command -v sudo >/dev/null 2>&1; then
    exec sudo "${SCRIPT_DIR}/install.sh" "${ELEVATE_ARGS[@]}"
  else
    msg_error "Root privileges are required for system-wide installation (install pkexec or sudo, or choose User install)."
    exit 1
  fi
fi

if [[ "${MODE}" == "system" ]]; then
  APP_DIR="/opt/inkmd"
  BIN_DIR="/usr/local/bin"
  APPS_DIR="/usr/share/applications"
  ICONS_DIR="/usr/share/icons/hicolor/512x512/apps"
  MIME_DIR="/usr/share/mime"
else
  APP_DIR="${HOME}/.local/share/inkmd"
  BIN_DIR="${HOME}/.local/bin"
  APPS_DIR="${HOME}/.local/share/applications"
  ICONS_DIR="${HOME}/.local/share/icons/hicolor/512x512/apps"
  MIME_DIR="${HOME}/.local/share/mime"
fi

refresh_desktop_caches() {
  if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database -q "${APPS_DIR}" || true
  fi
  if command -v update-mime-database >/dev/null 2>&1 && [[ -d "${MIME_DIR}" ]]; then
    update-mime-database "${MIME_DIR}" >/dev/null 2>&1 || true
  fi
  if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    local icon_root
    icon_root="$(dirname "$(dirname "$(dirname "${ICONS_DIR}")")")"
    gtk-update-icon-cache -q -f "${icon_root}" >/dev/null 2>&1 || true
  fi
}

perform_uninstall() {
  wait_for_target_pid
  rm -rf "${APP_DIR}"
  rm -f "${BIN_DIR}/inkmd" "${BIN_DIR}/inkmd-uninstall"
  rm -f "${APPS_DIR}/${APP_ID}.desktop"
  rm -f "${ICONS_DIR}/${APP_ID}.png"
  rm -f "${MIME_DIR}/packages/${APP_ID}.xml"
  refresh_desktop_caches
}

if [[ "${UNINSTALL}" -eq 1 ]]; then
  perform_uninstall
  msg_info "InkMD has been uninstalled from ${APP_DIR}."
  exit 0
fi

# Verify payload files exist
if [[ ! -x "${SCRIPT_DIR}/bundle/inkmd" ]]; then
  msg_error "Missing InkMD application bundle in ${SCRIPT_DIR}/bundle/inkmd."
  exit 1
fi

perform_install() {
  wait_for_target_pid

  local parent_dir stage_dir backup_dir escaped_app_dir
  parent_dir="$(dirname "${APP_DIR}")"
  stage_dir="${APP_DIR}.new.$$"
  backup_dir="${APP_DIR}.old.$$"

  mkdir -p "${parent_dir}" "${BIN_DIR}" "${APPS_DIR}" "${ICONS_DIR}" "${MIME_DIR}/packages"
  rm -rf "${stage_dir}" "${backup_dir}"
  mkdir -p "${stage_dir}"

  if ! cp -a "${SCRIPT_DIR}/bundle/." "${stage_dir}/"; then
    rm -rf "${stage_dir}"
    msg_error "Failed to stage InkMD files into ${stage_dir}."
    exit 1
  fi
  chmod 755 "${stage_dir}/inkmd"

  # Atomic directory swap so a failed copy never leaves the user with no app.
  if [[ -e "${APP_DIR}" ]]; then
    mv "${APP_DIR}" "${backup_dir}"
  fi
  if mv "${stage_dir}" "${APP_DIR}"; then
    rm -rf "${backup_dir}"
  else
    if [[ -e "${backup_dir}" ]]; then
      mv "${backup_dir}" "${APP_DIR}" || true
    fi
    rm -rf "${stage_dir}"
    msg_error "Failed to swap staged InkMD installation into ${APP_DIR}."
    exit 1
  fi

  ln -sf "${APP_DIR}/inkmd" "${BIN_DIR}/inkmd"

  cat > "${BIN_DIR}/inkmd-uninstall" <<EOF
#!/usr/bin/env bash
set -euo pipefail
rm -rf "${APP_DIR}" "${BIN_DIR}/inkmd" "${BIN_DIR}/inkmd-uninstall" "${APPS_DIR}/${APP_ID}.desktop" "${ICONS_DIR}/${APP_ID}.png" "${MIME_DIR}/packages/${APP_ID}.xml"
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q "${APPS_DIR}" || true
command -v update-mime-database >/dev/null 2>&1 && update-mime-database "${MIME_DIR}" >/dev/null 2>&1 || true
echo "InkMD uninstalled from ${APP_DIR}."
EOF
  chmod 755 "${BIN_DIR}/inkmd-uninstall"

  if [[ -f "${SCRIPT_DIR}/inkmd_logo.png" ]]; then
    cp -f "${SCRIPT_DIR}/inkmd_logo.png" "${ICONS_DIR}/${APP_ID}.png"
  fi

  if [[ -f "${SCRIPT_DIR}/${APP_ID}.desktop" ]]; then
    escaped_app_dir="$(escape_sed_replacement "${APP_DIR}")"
    sed "s|^Exec=inkmd %F$|Exec=\"${escaped_app_dir}/inkmd\" %F|" \
      "${SCRIPT_DIR}/${APP_ID}.desktop" > "${APPS_DIR}/${APP_ID}.desktop"
    chmod 644 "${APPS_DIR}/${APP_ID}.desktop"
  fi

  if [[ -f "${SCRIPT_DIR}/${APP_ID}.xml" ]]; then
    cp -f "${SCRIPT_DIR}/${APP_ID}.xml" "${MIME_DIR}/packages/${APP_ID}.xml"
  fi

  refresh_desktop_caches

  if should_set_mime_default && [[ "${MODE}" == "user" ]]; then
    xdg-mime default "${APP_ID}.desktop" text/markdown >/dev/null 2>&1 || true
    xdg-mime default "${APP_ID}.desktop" text/x-markdown >/dev/null 2>&1 || true
  fi
}

if [[ "${HAS_GUI}" -eq 1 ]]; then
  (
    echo "10"
    echo "# Installing InkMD into ${APP_DIR}..."
    perform_install
    echo "100"
    echo "# InkMD installed successfully."
  ) | zenity --progress \
    --title="Installing InkMD..." \
    --text="Installing InkMD..." \
    --percentage=0 \
    --auto-close \
    --no-cancel >/dev/null 2>&1 || true

  show_completion_and_launch "${APP_DIR}"
else
  perform_install
  show_completion_and_launch "${APP_DIR}"
fi
