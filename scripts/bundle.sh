#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CFG="release"
DO_INSTALL=0
DO_DMG=0

for arg in "$@"; do
  case "${arg}" in
    debug|release)
      CFG="${arg}"
      ;;
    --install)
      DO_INSTALL=1
      ;;
    --dmg)
      DO_DMG=1
      ;;
    -h|--help)
      echo "Usage: $0 [debug|release] [--install] [--dmg]"
      exit 0
      ;;
    *)
      echo "Usage: $0 [debug|release] [--install] [--dmg]" >&2
      exit 1
      ;;
  esac
done

cd "${ROOT_DIR}"

if [[ ! -f "${ROOT_DIR}/Resources/AppIcon.icns" ]]; then
  swift "${ROOT_DIR}/scripts/generate_icon.swift"
fi

BUILD_ARGS=(-c "${CFG}")
if [[ "${CFG}" == "release" ]]; then
  BUILD_ARGS+=(-Xswiftc -Osize -Xswiftc -whole-module-optimization -Xcc -Os -Xlinker -dead_strip)
fi

swift build "${BUILD_ARGS[@]}"

BIN_PATH="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)/VedioSoul"
APP_DIR="${ROOT_DIR}/build/VedioSoul.app"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
FRAMEWORKS_DIR="${CONTENTS_DIR}/Frameworks"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${FRAMEWORKS_DIR}" "${RESOURCES_DIR}"

cp "${BIN_PATH}" "${MACOS_DIR}/VedioSoul"
cp "${ROOT_DIR}/Resources/Info.plist" "${CONTENTS_DIR}/Info.plist"
cp "${ROOT_DIR}/Resources/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"

# Copy only transitively reachable dylibs from deps/lib
python3 - "${MACOS_DIR}/VedioSoul" "${ROOT_DIR}/deps/lib" "${FRAMEWORKS_DIR}" <<'PY'
import os, shutil, subprocess, sys

main_bin, lib_dir, fw_dir = sys.argv[1:4]
visited = set()
queue = [main_bin]

def rpath_deps(path):
    out = subprocess.check_output(["otool", "-L", path], text=True)
    for line in out.splitlines()[1:]:
        dep = line.strip().split(" ")[0]
        if dep.startswith("@rpath/") or dep.startswith("@loader_path/"):
            yield os.path.basename(dep)

while queue:
    cur = queue.pop()
    for name in rpath_deps(cur):
        if name in visited:
            continue
        src = os.path.realpath(os.path.join(lib_dir, name))
        if os.path.isfile(src):
            visited.add(name)
            dst = os.path.join(fw_dir, name)
            shutil.copy2(src, dst)
            queue.append(dst)
PY

if [[ "${CFG}" == "release" ]]; then
  install_name_tool -delete_rpath "${ROOT_DIR}/deps/lib" "${MACOS_DIR}/VedioSoul" 2>/dev/null || true
  strip -x "${MACOS_DIR}/VedioSoul"
  for dylib in "${FRAMEWORKS_DIR}/"*.dylib; do
    strip -x "${dylib}" 2>/dev/null || true
  done
fi

for dylib in "${FRAMEWORKS_DIR}/"*.dylib; do
  codesign --force -s - "${dylib}" >/dev/null
done

codesign --force -s - "${APP_DIR}"
echo "${APP_DIR}"

if [[ "${DO_INSTALL}" -eq 1 ]]; then
  DEST_APP="/Applications/VedioSoul.app"
  rm -rf "${DEST_APP}"
  cp -R "${APP_DIR}" "${DEST_APP}"
  LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
  if [[ -x "${LSREGISTER}" ]]; then
    "${LSREGISTER}" -f "${DEST_APP}" >/dev/null 2>&1 || true
  fi
  echo "Installed: ${DEST_APP}"
fi

if [[ "${DO_DMG}" -eq 1 ]]; then
  APP_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${ROOT_DIR}/Resources/Info.plist" 2>/dev/null || echo "")"
  if [[ -n "${APP_VERSION}" ]]; then
    DMG_PATH="${ROOT_DIR}/build/VedioSoul-${APP_VERSION}.dmg"
  else
    DMG_PATH="${ROOT_DIR}/build/VedioSoul.dmg"
  fi
  STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/vediosoul-dmg.XXXXXX")"
  trap 'rm -rf "${STAGING_DIR}"' EXIT
  cp -R "${APP_DIR}" "${STAGING_DIR}/VedioSoul.app"
  ln -s /Applications "${STAGING_DIR}/Applications"
  rm -f "${DMG_PATH}"
  hdiutil create -volname "VedioSoul" -srcfolder "${STAGING_DIR}" -ov -format ULMO "${DMG_PATH}" >/dev/null
  echo "DMG: ${DMG_PATH}"
fi
