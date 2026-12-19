#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-1.0.1}"
OUT_DIR="${2:-${ROOT_DIR}/dist}"
APP_DIR="${OUT_DIR}/Touchy.app"
DMG_NAME="Touchy_${VERSION}_arm64.dmg"
DMG_PATH="${OUT_DIR}/${DMG_NAME}"
SHA_PATH="${DMG_PATH}.sha256"

if [[ ! -d "${APP_DIR}" ]]; then
    "${ROOT_DIR}/scripts/build-app.sh" "${VERSION}" "${OUT_DIR}"
fi

STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGE_DIR}"' EXIT

cp -R "${APP_DIR}" "${STAGE_DIR}/Touchy.app"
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
