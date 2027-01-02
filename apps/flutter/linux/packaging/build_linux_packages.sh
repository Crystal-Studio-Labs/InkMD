#!/usr/bin/env bash
# Builds InkMD Linux distribution packages:
#   1) InkMD-<ver>-Linux-x64-Setup.run  (self-extracting GUI Setup Wizard)
#   2) InkMD-<ver>-Linux-x64.AppImage   (portable single-file AppImage)
#   3) InkMD-<ver>-Linux-x64.deb        (Debian / Ubuntu .deb package)
#   4) InkMD-<ver>-Linux-x64.tar.gz     (portable bundle + install.sh)
#
# Usage:
#   ./build_linux_packages.sh [version_tag] [output_dir] [--require-all]

set -euo pipefail

VERSION_TAG="${1:-v1.0.4}"
OUTPUT_DIR="${2:-/tmp}"
REQUIRE_ALL=0
if [[ "${3:-}" == "--require-all" ]]; then
  REQUIRE_ALL=1
fi

SEMVER="${VERSION_TAG#v}"
APP_ID="com.crystal.studio.labs.inkmd"

PACKAGING_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FLUTTER_DIR="$(cd "${PACKAGING_DIR}/../.." && pwd)"
BUNDLE_DIR="${FLUTTER_DIR}/build/linux/x64/release/bundle"
ICON_FILE="${FLUTTER_DIR}/assets/images/inkmd_logo.png"
DESKTOP_FILE="${PACKAGING_DIR}/${APP_ID}.desktop"
MIME_FILE="${PACKAGING_DIR}/${APP_ID}.xml"
METAINFO_FILE="${PACKAGING_DIR}/${APP_ID}.metainfo.xml"
INSTALLER_SCRIPT="${PACKAGING_DIR}/install.sh"

escape_sed_replacement() {
  printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g'
}

if [[ ! -x "${BUNDLE_DIR}/inkmd" ]]; then
  echo "Error: Flutter Linux release bundle not found at ${BUNDLE_DIR}/inkmd" >&2
  echo "Run 'flutter build linux --release' inside ${FLUTTER_DIR} first." >&2
  exit 1
fi

if [[ ! -f "${ICON_FILE}" ]]; then
  echo "Error: App icon missing at ${ICON_FILE}" >&2
  exit 1
fi

mkdir -p "${OUTPUT_DIR}"
WORK_DIR="$(mktemp -d -t inkmd-linux-pkg-XXXXXX)"
trap 'rm -rf "${WORK_DIR}"' EXIT

ESCAPED_SEMVER="$(escape_sed_replacement "${SEMVER}")"
TODAY_ISO="$(date -u +%Y-%m-%d)"

echo "==> Packaging InkMD ${VERSION_TAG} into ${OUTPUT_DIR}"

# ---------------------------------------------------------------------------
# 1. Portable .tar.gz + bundled install.sh
# ---------------------------------------------------------------------------
TAR_STAGE="${WORK_DIR}/tar-stage"
mkdir -p "${TAR_STAGE}/bundle"
cp -a "${BUNDLE_DIR}/." "${TAR_STAGE}/bundle/"
cp -f "${INSTALLER_SCRIPT}" "${TAR_STAGE}/install.sh"
sed -i "s|^VERSION=\".*\"|VERSION=\"${ESCAPED_SEMVER}\"|" "${TAR_STAGE}/install.sh"
chmod 755 "${TAR_STAGE}/install.sh"
cp -f "${DESKTOP_FILE}" "${TAR_STAGE}/${APP_ID}.desktop"
cp -f "${MIME_FILE}" "${TAR_STAGE}/${APP_ID}.xml"
cp -f "${ICON_FILE}" "${TAR_STAGE}/inkmd_logo.png"
cat > "${TAR_STAGE}/README.txt" <<EOF
InkMD ${VERSION_TAG} — Crystal Studio Labs
https://ink-md.vercel.app/

Option 1 — Interactive Setup Wizard (installs desktop shortcut + .md association):
  ./install.sh

Option 2 — Portable Run (no installation):
  ./bundle/inkmd
EOF

TAR_OUT="${OUTPUT_DIR}/InkMD-${VERSION_TAG}-Linux-x64.tar.gz"
tar -czf "${TAR_OUT}" -C "${TAR_STAGE}" .
echo "Created ${TAR_OUT}"

# ---------------------------------------------------------------------------
# 2. Single-file Self-Extracting GUI Setup Wizard (.run)
# ---------------------------------------------------------------------------
RUN_OUT="${OUTPUT_DIR}/InkMD-${VERSION_TAG}-Linux-x64-Setup.run"
cat > "${RUN_OUT}" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail

TMP_EXTRACT="$(mktemp -d -t inkmd-setup-XXXXXX)"
cleanup() {
  rm -rf "${TMP_EXTRACT}"
}
trap cleanup EXIT

ARCHIVE_LINE="$(awk '/^__INKMD_ARCHIVE_BELOW__$/ {print NR + 1; exit 0;}' "$0")"
if [[ -z "${ARCHIVE_LINE}" ]]; then
  echo "Corrupt InkMD installer archive." >&2
  exit 1
fi

tail -n +"${ARCHIVE_LINE}" "$0" | tar -xz -C "${TMP_EXTRACT}"
chmod 755 "${TMP_EXTRACT}/install.sh" 2>/dev/null || true
if [[ -x "${TMP_EXTRACT}/install.sh" ]]; then
  "${TMP_EXTRACT}/install.sh" "$@"
else
  bash "${TMP_EXTRACT}/install.sh" "$@"
fi
exit 0
__INKMD_ARCHIVE_BELOW__
STUB
cat "${TAR_OUT}" >> "${RUN_OUT}"
chmod 755 "${RUN_OUT}"
echo "Created ${RUN_OUT}"

# ---------------------------------------------------------------------------
# 3. Debian / Ubuntu .deb package
# ---------------------------------------------------------------------------
if command -v dpkg-deb >/dev/null 2>&1; then
  DEB_STAGE="${WORK_DIR}/deb-stage"
  mkdir -p \
    "${DEB_STAGE}/DEBIAN" \
    "${DEB_STAGE}/opt/inkmd" \
    "${DEB_STAGE}/usr/bin" \
    "${DEB_STAGE}/usr/share/applications" \
    "${DEB_STAGE}/usr/share/icons/hicolor/512x512/apps" \
    "${DEB_STAGE}/usr/share/metainfo" \
    "${DEB_STAGE}/usr/share/mime/packages"

  cp -a "${BUNDLE_DIR}/." "${DEB_STAGE}/opt/inkmd/"
  chmod 755 "${DEB_STAGE}/opt/inkmd/inkmd"
  ln -s "/opt/inkmd/inkmd" "${DEB_STAGE}/usr/bin/inkmd"

  sed 's|^Exec=inkmd %F$|Exec=/opt/inkmd/inkmd %F|' \
    "${DESKTOP_FILE}" > "${DEB_STAGE}/usr/share/applications/${APP_ID}.desktop"
  chmod 644 "${DEB_STAGE}/usr/share/applications/${APP_ID}.desktop"
  cp -f "${ICON_FILE}" "${DEB_STAGE}/usr/share/icons/hicolor/512x512/apps/${APP_ID}.png"
  cp -f "${MIME_FILE}" "${DEB_STAGE}/usr/share/mime/packages/${APP_ID}.xml"
  if [[ -f "${METAINFO_FILE}" ]]; then
    sed "s|<release version=\"[^\"]*\" date=\"[^\"]*\" />|<release version=\"${ESCAPED_SEMVER}\" date=\"${TODAY_ISO}\" />|" \
      "${METAINFO_FILE}" > "${DEB_STAGE}/usr/share/metainfo/${APP_ID}.metainfo.xml"
    chmod 644 "${DEB_STAGE}/usr/share/metainfo/${APP_ID}.metainfo.xml"
  fi

  INSTALLED_SIZE="$(du -sk "${DEB_STAGE}" | awk '{print $1}')"

  cat > "${DEB_STAGE}/DEBIAN/control" <<EOF
Package: inkmd
Version: ${SEMVER}
Section: editors
Priority: optional
Architecture: amd64
Installed-Size: ${INSTALLED_SIZE}
Maintainer: Crystal Studio Labs <https://github.com/Crystal-Studio-Labs/InkMD>
Homepage: https://ink-md.vercel.app/
Depends: libgtk-3-0t64 | libgtk-3-0, libblkid1, liblzma5
Provides: markdown-editor
Replaces: inkmd-app, inkmd-desktop
Conflicts: inkmd-app, inkmd-desktop
Description: InkMD — Modern Markdown Editor & Workspace
 Distraction-free live Markdown editor, LaTeX math renderer, Mermaid diagrams,
 and Google Drive workspace developed by Crystal Studio Labs.
EOF

  cat > "${DEB_STAGE}/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q /usr/share/applications || true
command -v update-mime-database >/dev/null 2>&1 && update-mime-database /usr/share/mime >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -f /usr/share/icons/hicolor >/dev/null 2>&1 || true
exit 0
EOF

  cat > "${DEB_STAGE}/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database -q /usr/share/applications || true
command -v update-mime-database >/dev/null 2>&1 && update-mime-database /usr/share/mime >/dev/null 2>&1 || true
command -v gtk-update-icon-cache >/dev/null 2>&1 && gtk-update-icon-cache -q -f /usr/share/icons/hicolor >/dev/null 2>&1 || true
exit 0
EOF

  chmod 755 "${DEB_STAGE}/DEBIAN/postinst" "${DEB_STAGE}/DEBIAN/postrm"

  DEB_OUT="${OUTPUT_DIR}/InkMD-${VERSION_TAG}-Linux-x64.deb"
  dpkg-deb --root-owner-group --build "${DEB_STAGE}" "${DEB_OUT}"
  echo "Created ${DEB_OUT}"
elif [[ "${REQUIRE_ALL}" -eq 1 ]]; then
  echo "Error: dpkg-deb not found (required for .deb package)." >&2
  exit 1
else
  echo "Skipping .deb (dpkg-deb not installed locally)."
fi

# ---------------------------------------------------------------------------
# 4. Portable AppImage
# ---------------------------------------------------------------------------
if command -v appimagetool >/dev/null 2>&1; then
  APPDIR="${WORK_DIR}/InkMD.AppDir"
  mkdir -p \
    "${APPDIR}/usr/bin" \
    "${APPDIR}/usr/share/applications" \
    "${APPDIR}/usr/share/icons/hicolor/512x512/apps" \
    "${APPDIR}/usr/share/metainfo" \
    "${APPDIR}/usr/share/mime/packages"

  cp -a "${BUNDLE_DIR}/." "${APPDIR}/usr/bin/"
  chmod 755 "${APPDIR}/usr/bin/inkmd"

  cat > "${APPDIR}/AppRun" <<'EOF'
#!/usr/bin/env bash
HERE="$(dirname "$(readlink -f "${0}")")"
exec "${HERE}/usr/bin/inkmd" "$@"
EOF
  chmod 755 "${APPDIR}/AppRun"

  cp -f "${DESKTOP_FILE}" "${APPDIR}/${APP_ID}.desktop"
  cp -f "${DESKTOP_FILE}" "${APPDIR}/usr/share/applications/${APP_ID}.desktop"
  cp -f "${ICON_FILE}" "${APPDIR}/${APP_ID}.png"
  cp -f "${ICON_FILE}" "${APPDIR}/.DirIcon"
  cp -f "${ICON_FILE}" "${APPDIR}/usr/share/icons/hicolor/512x512/apps/${APP_ID}.png"
  cp -f "${MIME_FILE}" "${APPDIR}/usr/share/mime/packages/${APP_ID}.xml"
  if [[ -f "${METAINFO_FILE}" ]]; then
    sed "s|<release version=\"[^\"]*\" date=\"[^\"]*\" />|<release version=\"${ESCAPED_SEMVER}\" date=\"${TODAY_ISO}\" />|" \
      "${METAINFO_FILE}" > "${APPDIR}/usr/share/metainfo/${APP_ID}.metainfo.xml"
  fi

  APPIMAGE_OUT="${OUTPUT_DIR}/InkMD-${VERSION_TAG}-Linux-x64.AppImage"
  ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 appimagetool --no-appstream "${APPDIR}" "${APPIMAGE_OUT}"
  chmod 755 "${APPIMAGE_OUT}"
  echo "Created ${APPIMAGE_OUT}"
elif [[ "${REQUIRE_ALL}" -eq 1 ]]; then
  echo "Error: appimagetool not found (required for .AppImage package)." >&2
  exit 1
else
  echo "Skipping .AppImage (appimagetool not installed locally)."
fi
