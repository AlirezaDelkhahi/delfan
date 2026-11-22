#!/usr/bin/env bash
# Shared packaging helpers for Delfan Linux (AppImage, tarball, and .deb).
# Sourced by packaging scripts; intentionally does not set shell options here
# so callers retain control over `set -euo pipefail`.

# Standard system/graphics/desktop/audio host libraries intentionally provided
# by the target distribution rather than bundled from the build environment.
DELFAN_SYSTEM_LIB_EXCLUDE_REGEX='^(ld-linux|libc\.so|libm\.so|libmvec\.so|libdl\.so|libpthread\.so|librt\.so|libresolv\.so|libnss_|libnsl\.so|libcrypt\.so|libutil\.so|libgcc_s\.so|libstdc\+\+\.so|libGL|libEGL|libGLES|libGLdispatch|libGLX|libOpenGL|libdrm|libgbm|libvulkan|libepoxy|libva|libvdpau|libX11|libXext|libXfixes|libXi|libXrender|libXrandr|libXcursor|libXdamage|libXcomposite|libXinerama|libXau|libXdmcp|libxcb|libxkbcommon|libwayland|libgtk-3|libgdk-3|libgdk_pixbuf|libglib-2\.0|libgobject-2\.0|libgio-2\.0|libgmodule-2\.0|libpango|libcairo|libharfbuzz|libfontconfig|libfreetype|libatk|libfribidi|libthai|libdatrie|libpixman-1|libpng16|libgraphite2|libz\.so|libexpat|libdbus|libsystemd|libasound|libpulse|libpipewire|libmount|libblkid|libselinux|libpcre|libpcre2|libffi|libuuid|libcap|libgpg-error|libgcrypt|liblzma|libzstd|liblz4|libgmp|libp11-kit|libbrotli)'

delfan_resolve_bundle_dir() {
  local repo_root="$1"
  local requested_bundle_dir="${2:-}"

  if [[ -n "${requested_bundle_dir}" ]]; then
    if [[ -f "${requested_bundle_dir}/delfan_linux" && -d "${requested_bundle_dir}/lib" && -d "${requested_bundle_dir}/data" ]]; then
      printf '%s\n' "${requested_bundle_dir}"
      return 0
    fi
    echo "Error: Specified bundle directory '${requested_bundle_dir}' is incomplete." >&2
    return 1
  fi

  local release_bundle="${repo_root}/build/linux/x64/release/bundle"
  if [[ -f "${release_bundle}/delfan_linux" && -d "${release_bundle}/lib" && -d "${release_bundle}/data" ]]; then
    printf '%s\n' "${release_bundle}"
    return 0
  fi

  local dist_bundle="${repo_root}/dist"
  if [[ -f "${dist_bundle}/delfan_linux" && -d "${dist_bundle}/lib" && -d "${dist_bundle}/data" ]]; then
    printf '%s\n' "${dist_bundle}"
    return 0
  fi

  echo "Error: Release bundle not found in '${release_bundle}' or '${dist_bundle}'." >&2
  echo "Run 'flutter build linux --release' or 'docker compose --profile build run --rm build' first." >&2
  return 1
}

delfan_read_version() {
  local repo_root="$1"
  local override_version="${2:-}"
  local version=""

  if [[ -n "${override_version}" ]]; then
    version="${override_version}"
    version="${version#v}"
    version="${version#V}"
  else
    local pubspec="${repo_root}/pubspec.yaml"
    if [[ ! -f "${pubspec}" ]]; then
      echo "Error: '${pubspec}' not found and --version was not supplied." >&2
      return 1
    fi
    version="$(awk '/^version:[[:space:]]*/ { sub(/^version:[[:space:]]*/, ""); gsub(/[[:space:]]+/, ""); print; exit }' "${pubspec}")"
    version="${version%%+*}"
  fi

  if [[ ! "${version}" =~ ^[0-9][0-9A-Za-z.+~-]*$ ]]; then
    echo "Error: Invalid package version '${version}' (expected leading digit and safe characters)." >&2
    return 1
  fi

  printf '%s\n' "${version}"
}

delfan_bundle_runtime_libs() {
  local bin_dir="$1"
  local out_lib_dir="$2"

  if ! command -v readelf >/dev/null 2>&1; then
    echo "Error: 'readelf' (binutils) was not found in PATH." >&2
    return 1
  fi
  if ! command -v ldd >/dev/null 2>&1; then
    echo "Error: 'ldd' was not found in PATH." >&2
    return 1
  fi

  mkdir -p "${out_lib_dir}"

  local -A seen_bins=()
  local -a queue=("${bin_dir}/delfan_linux")
  shopt -s nullglob
  for bundled_so in "${bin_dir}/lib/"*.so*; do
    queue+=("${bundled_so}")
  done
  shopt -u nullglob

  local idx=0
  while [[ ${idx} -lt ${#queue[@]} ]]; do
    local target="${queue[${idx}]}"
    idx=$((idx + 1))

    # Walk direct DT_NEEDED entries only so excluded host libraries do not pull
    # their host-only transitive dependencies into out_lib_dir.
    local needed_libs
    needed_libs="$(LC_ALL=C readelf -d "${target}" 2>/dev/null | sed -n 's/.*Shared library: \[\(.*\)\].*/\1/p' || true)"
    [[ -n "${needed_libs}" ]] || continue

    local ld_env="${bin_dir}/lib:${out_lib_dir}${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"
    local ld_out
    ld_out="$(LC_ALL=C LD_LIBRARY_PATH="${ld_env}" ldd "${target}" 2>/dev/null || true)"
    if grep -q '=> not found' <<< "${ld_out}"; then
      echo "Error: Unresolved shared library dependency in '${target}':" >&2
      grep '=> not found' <<< "${ld_out}" >&2
      return 1
    fi

    local -A path_map=()
    while IFS='|' read -r key resolved; do
      [[ -n "${key}" && -n "${resolved}" ]] || continue
      path_map["${key}"]="${resolved}"
    done < <(awk '/=> \//{print $1 "|" $3}' <<< "${ld_out}")

    while IFS= read -r needed_entry; do
      [[ -n "${needed_entry}" ]] || continue
      local dep_name
      dep_name="$(basename -- "${needed_entry}")"

      if [[ "${dep_name}" =~ ${DELFAN_SYSTEM_LIB_EXCLUDE_REGEX} ]]; then
        continue
      fi
      if [[ -e "${bin_dir}/lib/${dep_name}" || -e "${out_lib_dir}/${dep_name}" ]]; then
        continue
      fi
      if [[ -n "${seen_bins[${dep_name}]:-}" ]]; then
        continue
      fi

      local dep_path="${path_map[${needed_entry}]:-${path_map[${dep_name}]:-}}"
      if [[ -z "${dep_path}" && "${needed_entry}" == /* && -e "${needed_entry}" ]]; then
        dep_path="${needed_entry}"
      fi
      if [[ -z "${dep_path}" || ! -e "${dep_path}" ]]; then
        echo "Error: Required shared library '${needed_entry}' (needed by '${target}') could not be resolved." >&2
        return 1
      fi
      if [[ "${dep_path}" == "${bin_dir}/lib/"* || "${dep_path}" == "${out_lib_dir}/"* ]]; then
        continue
      fi

      seen_bins["${dep_name}"]=1
      cp -L "${dep_path}" "${out_lib_dir}/${dep_name}"
      chmod 0644 "${out_lib_dir}/${dep_name}" || true
      queue+=("${out_lib_dir}/${dep_name}")
    done <<< "${needed_libs}"
  done

  if ! ls "${out_lib_dir}"/libmpv.so.* >/dev/null 2>&1; then
    echo "Error: Failed to bundle libmpv.so.* into '${out_lib_dir}'." >&2
    return 1
  fi
}

delfan_write_launcher() {
  local target_script="$1"
  mkdir -p "$(dirname -- "${target_script}")"

  cat > "${target_script}" <<'EOF'
#!/bin/sh
set -eu
SELF="$(readlink -f -- "$0")"
HERE="$(CDPATH= cd -- "$(dirname -- "$SELF")" && pwd)"
export DELFAN_ORIG_LD_LIBRARY_PATH="${LD_LIBRARY_PATH-__UNSET__}"
export DELFAN_APPDIR="${HERE}"
export LC_NUMERIC=C
for candidate in "${HERE}/usr/lib"/libmpv.so.*; do
  if [ -f "$candidate" ]; then
    export LIBMPV_LIBRARY_PATH="$candidate"
    break
  fi
done
export LD_LIBRARY_PATH="${HERE}/usr/bin/lib:${HERE}/usr/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"
exec "${HERE}/usr/bin/delfan_linux" "$@"
EOF
  chmod 0755 "${target_script}"
}

delfan_install_desktop_file() {
  local src_desktop="$1"
  local dest_desktop="$2"
  local exec_value="$3"

  mkdir -p "$(dirname -- "${dest_desktop}")"
  awk -v exec_val="${exec_value}" '
    /^Exec=/ { print "Exec=" exec_val; next }
    { print }
  ' "${src_desktop}" > "${dest_desktop}"
  chmod 0644 "${dest_desktop}"

  if command -v desktop-file-validate >/dev/null 2>&1; then
    desktop-file-validate "${dest_desktop}"
  fi
}
