#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=./lib-bundle.sh
source "${SCRIPT_DIR}/lib-bundle.sh"

DESKTOP_SRC="${SCRIPT_DIR}/delfan-linux.desktop"
ICON_SRC="${SCRIPT_DIR}/delfan-linux.svg"

REQUESTED_BUNDLE_DIR=""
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

BUNDLE_DIR="$(delfan_resolve_bundle_dir "${REPO_ROOT}" "${REQUESTED_BUNDLE_DIR}")"
OUTPUT_APPIMAGE="${OUTPUT_DIR}/Delfan-Linux-x86_64.AppImage"

if ! command -v appimagetool >/dev/null 2>&1; then
  echo "Error: 'appimagetool' was not found in PATH." >&2
  exit 1
fi

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/delfan-appimage.XXXXXX")"
APPDIR="${WORK_DIR}/Delfan.AppDir"
cleanup() {
  rm -rf "${WORK_DIR}"
}
trap cleanup EXIT

mkdir -p \
  "${APPDIR}/usr/bin" \
  "${APPDIR}/usr/lib" \
  "${APPDIR}/usr/share/applications" \
  "${APPDIR}/usr/share/icons/hicolor/scalable/apps" \
  "${OUTPUT_DIR}"

cp -a "${BUNDLE_DIR}/delfan_linux" "${APPDIR}/usr/bin/delfan_linux"
cp -a "${BUNDLE_DIR}/lib" "${APPDIR}/usr/bin/lib"
cp -a "${BUNDLE_DIR}/data" "${APPDIR}/usr/bin/data"
chmod 0755 "${APPDIR}/usr/bin/delfan_linux"

delfan_bundle_runtime_libs "${APPDIR}/usr/bin" "${APPDIR}/usr/lib"
delfan_write_launcher "${APPDIR}/AppRun"

delfan_install_desktop_file "${DESKTOP_SRC}" "${APPDIR}/delfan-linux.desktop" "delfan_linux"
delfan_install_desktop_file "${DESKTOP_SRC}" "${APPDIR}/usr/share/applications/delfan-linux.desktop" "delfan_linux"

cp "${ICON_SRC}" "${APPDIR}/delfan-linux.svg"
cp "${ICON_SRC}" "${APPDIR}/.DirIcon"
cp "${ICON_SRC}" "${APPDIR}/usr/share/icons/hicolor/scalable/apps/delfan-linux.svg"
chmod -R u+rwX,go+rX,go-w "${APPDIR}"
chmod 0755 "${APPDIR}/AppRun" "${APPDIR}/usr/bin/delfan_linux"
chmod 0644 \
  "${APPDIR}/delfan-linux.svg" \
  "${APPDIR}/.DirIcon" \
  "${APPDIR}/usr/share/icons/hicolor/scalable/apps/delfan-linux.svg"

rm -f "${OUTPUT_APPIMAGE}"
ARCH=x86_64 APPIMAGE_EXTRACT_AND_RUN=1 appimagetool \
  --no-appstream \
  "${APPDIR}" \
  "${OUTPUT_APPIMAGE}"
chmod 0755 "${OUTPUT_APPIMAGE}"

echo "Built AppImage: ${OUTPUT_APPIMAGE}"
