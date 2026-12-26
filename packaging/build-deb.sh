#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=./lib-bundle.sh
source "${SCRIPT_DIR}/lib-bundle.sh"

DESKTOP_SRC="${SCRIPT_DIR}/fanoos.desktop"
ICON_SRC="${SCRIPT_DIR}/fanoos.png"

REQUESTED_BUNDLE_DIR=""
OVERRIDE_VERSION=""
HOMEPAGE="https://github.com/AlirezaDelkhahi/fanoos"
OUTPUT_DIR="${REPO_ROOT}/dist"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --bundle-dir)
      if [[ $# -lt 2 ]]; then
        echo "Error: --bundle-dir requires a directory argument." >&2
        exit 2
      fi
      REQUESTED_BUNDLE_DIR="$2"
      shift 2
      ;;
    --version)
      if [[ $# -lt 2 ]]; then
        echo "Error: --version requires a version string." >&2
        exit 2
      fi
      OVERRIDE_VERSION="$2"
      shift 2
      ;;
    --homepage)
      if [[ $# -lt 2 ]]; then
        echo "Error: --homepage requires a URL argument." >&2
        exit 2
      fi
      HOMEPAGE="$2"
      shift 2
      ;;
    --output-dir)
      if [[ $# -lt 2 ]]; then
        echo "Error: --output-dir requires a directory argument." >&2
        exit 2
      fi
      OUTPUT_DIR="$2"
      shift 2
      ;;
    *)
      echo "Error: Unknown argument '$1'." >&2
      exit 2
      ;;
  esac
done

if ! command -v dpkg-deb >/dev/null 2>&1; then
  echo "Error: 'dpkg-deb' was not found in PATH." >&2
  exit 1
fi

BUNDLE_DIR="$(delfan_resolve_bundle_dir "${REPO_ROOT}" "${REQUESTED_BUNDLE_DIR}")"
VERSION="$(delfan_read_version "${REPO_ROOT}" "${OVERRIDE_VERSION}")"
OUTPUT_DEB="${OUTPUT_DIR}/fanoos_${VERSION}_amd64.deb"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/fanoos-deb.XXXXXX")"
PKGROOT="${WORK_DIR}/pkgroot"
cleanup() {
  rm -rf "${WORK_DIR}"
}
trap cleanup EXIT

OPT_DIR="${PKGROOT}/opt/fanoos"
mkdir -p \
  "${OPT_DIR}/usr/bin" \
  "${OPT_DIR}/usr/lib" \
  "${PKGROOT}/usr/bin" \
  "${PKGROOT}/usr/share/applications" \
  "${PKGROOT}/usr/share/icons/hicolor/512x512/apps" \
  "${OUTPUT_DIR}"

cp -a "${BUNDLE_DIR}/fanoos" "${OPT_DIR}/usr/bin/fanoos"
cp -a "${BUNDLE_DIR}/lib" "${OPT_DIR}/usr/bin/lib"
cp -a "${BUNDLE_DIR}/data" "${OPT_DIR}/usr/bin/data"
chmod 0755 "${OPT_DIR}/usr/bin/fanoos"

delfan_bundle_runtime_libs "${OPT_DIR}/usr/bin" "${OPT_DIR}/usr/lib"
delfan_write_launcher "${OPT_DIR}/fanoos"
ln -s /opt/fanoos/fanoos "${PKGROOT}/usr/bin/fanoos"

delfan_install_desktop_file \
  "${DESKTOP_SRC}" \
  "${PKGROOT}/usr/share/applications/com.fanoos.app.desktop" \
  "fanoos"

cp "${ICON_SRC}" "${PKGROOT}/usr/share/icons/hicolor/512x512/apps/fanoos.png"
cp "${ICON_SRC}" "${PKGROOT}/usr/share/icons/hicolor/512x512/apps/com.fanoos.app.png"
chmod -R u+rwX,go+rX,go-w "${PKGROOT}"
chmod 0755 "${OPT_DIR}/fanoos" "${OPT_DIR}/usr/bin/fanoos"
chmod 0644 \
  "${PKGROOT}/usr/share/icons/hicolor/512x512/apps/fanoos.png" \
  "${PKGROOT}/usr/share/icons/hicolor/512x512/apps/com.fanoos.app.png"

INSTALLED_SIZE="$(du -sk "${PKGROOT}" | awk '{print $1}')"

mkdir -p "${PKGROOT}/DEBIAN"
cat > "${PKGROOT}/DEBIAN/control" <<EOF
Package: fanoos
Version: ${VERSION}
Architecture: amd64
Section: video
Priority: optional
Installed-Size: ${INSTALLED_SIZE}
Replaces: delfan-linux
Conflicts: delfan-linux
Depends: libgtk-3-0t64 | libgtk-3-0, libgl1, libegl1, libepoxy0, libx11-6, libxext6, libxfixes3, libxrandr2, libxcb1, libxcb-shape0, libxcb-shm0, libxcb-xfixes0, libwayland-client0, libwayland-egl1, libxkbcommon0, libasound2t64 | libasound2, libpulse0, libdrm2, libgbm1, libvulkan1, libva2, libva-drm2, libva-x11-2, libva-wayland2, libvdpau1, libstdc++6
Recommends: vlc | mpv
Maintainer: Alireza Delkhahi <noreply@github.com>
Homepage: ${HOMEPAGE}
Description: Fanoos streaming desktop client
 Native Linux desktop client for Fanoos powered by Flutter and libmpv,
 with embedded and external player support and subtitle switching.
EOF
chmod 0644 "${PKGROOT}/DEBIAN/control"

cat > "${PKGROOT}/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
fi
EOF
chmod 0755 "${PKGROOT}/DEBIAN/postinst"

cat > "${PKGROOT}/DEBIAN/postrm" <<'EOF'
#!/bin/sh
set -e
if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
fi
EOF
chmod 0755 "${PKGROOT}/DEBIAN/postrm"

rm -f "${OUTPUT_DEB}"
if dpkg-deb --help 2>&1 | grep -q -- '--root-owner-group'; then
  dpkg-deb --root-owner-group --build "${PKGROOT}" "${OUTPUT_DEB}"
else
  dpkg-deb --build "${PKGROOT}" "${OUTPUT_DEB}"
fi
chmod 0644 "${OUTPUT_DEB}"

echo "Built .deb package: ${OUTPUT_DEB}"
