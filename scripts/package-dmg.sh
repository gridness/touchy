#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="${1:-${ROOT_DIR}/dist/Touchy.app}"
OUT_DIR="${2:-${ROOT_DIR}/dist}"

if [[ ! -d "${APP_DIR}" ]]; then
    "${ROOT_DIR}/scripts/build-app.sh" "${OUT_DIR}"
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${APP_DIR}/Contents/Info.plist")"
DMG_NAME="Touchy_${VERSION}_arm64.dmg"
DMG_PATH="${OUT_DIR}/${DMG_NAME}"
SHA_PATH="${DMG_PATH}.sha256"

STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGE_DIR}"' EXIT

mkdir -p "${OUT_DIR}"
ditto "${APP_DIR}" "${STAGE_DIR}/Touchy.app"
ln -s /Applications "${STAGE_DIR}/Applications"

rm -f "${DMG_PATH}" "${SHA_PATH}"

echo "==> Creating ${DMG_NAME}..."
hdiutil create \
    -volname "Touchy ${VERSION}" \
    -srcfolder "${STAGE_DIR}" \
    -ov \
    -format UDZO \
    "${DMG_PATH}"

SHA256="$(shasum -a 256 "${DMG_PATH}" | awk '{print $1}')"
printf "%s  %s\n" "${SHA256}" "${DMG_NAME}" > "${SHA_PATH}"

echo "==> Packaged ${DMG_PATH}"
echo "==> SHA256: ${SHA256}"
