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
VERSION="$(delfan_read_version "${REPO_ROOT}" "${OVERRIDE_VERSION}")"
ARCHIVE_STEM="fanoos-${VERSION}-linux-x64"
OUTPUT_TARBALL="${OUTPUT_DIR}/${ARCHIVE_STEM}.tar.gz"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/fanoos-tarball.XXXXXX")"
STAGE_DIR="${WORK_DIR}/${ARCHIVE_STEM}"
cleanup() {
  rm -rf "${WORK_DIR}"
}
trap cleanup EXIT

mkdir -p \
  "${STAGE_DIR}/usr/bin" \
  "${STAGE_DIR}/usr/lib" \
  "${STAGE_DIR}/usr/share/applications" \
  "${STAGE_DIR}/usr/share/icons/hicolor/512x512/apps" \
  "${OUTPUT_DIR}"

cp -a "${BUNDLE_DIR}/fanoos" "${STAGE_DIR}/usr/bin/fanoos"
cp -a "${BUNDLE_DIR}/lib" "${STAGE_DIR}/usr/bin/lib"
cp -a "${BUNDLE_DIR}/data" "${STAGE_DIR}/usr/bin/data"
chmod 0755 "${STAGE_DIR}/usr/bin/fanoos"

delfan_bundle_runtime_libs "${STAGE_DIR}/usr/bin" "${STAGE_DIR}/usr/lib"
delfan_write_launcher "${STAGE_DIR}/fanoos"
delfan_install_desktop_file \
  "${DESKTOP_SRC}" \
  "${STAGE_DIR}/usr/share/applications/com.fanoos.app.desktop" \
  "fanoos"

cp "${ICON_SRC}" "${STAGE_DIR}/usr/share/icons/hicolor/512x512/apps/fanoos.png"
cp "${ICON_SRC}" "${STAGE_DIR}/usr/share/icons/hicolor/512x512/apps/com.fanoos.app.png"
chmod -R u+rwX,go+rX,go-w "${STAGE_DIR}"
chmod 0755 "${STAGE_DIR}/fanoos" "${STAGE_DIR}/usr/bin/fanoos"
chmod 0644 \
  "${STAGE_DIR}/usr/share/icons/hicolor/512x512/apps/fanoos.png" \
  "${STAGE_DIR}/usr/share/icons/hicolor/512x512/apps/com.fanoos.app.png"

rm -f "${OUTPUT_TARBALL}"
tar --owner=0 --group=0 --numeric-owner -czf "${OUTPUT_TARBALL}" -C "${WORK_DIR}" "${ARCHIVE_STEM}"
chmod 0644 "${OUTPUT_TARBALL}"

echo "Built tarball: ${OUTPUT_TARBALL}"
