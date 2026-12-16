#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-}"
if [[ -z "${VERSION}" ]]; then
    echo "Usage: scripts/release.sh <version> (e.g. 1.0.0)" >&2
    exit 1
fi

TAG="v${VERSION}"
OUT_DIR="${ROOT_DIR}/dist"
DMG_NAME="Touchy_${VERSION}_arm64.dmg"
DMG_PATH="${OUT_DIR}/${DMG_NAME}"
SHA_PATH="${DMG_PATH}.sha256"

cd "${ROOT_DIR}"

echo "==> Running test suite..."
swift test

echo "==> Building app & DMG..."
"${ROOT_DIR}/scripts/build-app.sh" "${VERSION}" "${OUT_DIR}"

APP_DIR="${OUT_DIR}/Touchy.app"
CLI_BIN="${APP_DIR}/Contents/MacOS/touchy-cli"
ACTUAL_VERSION="$("${CLI_BIN}" --version)"
if [[ "${ACTUAL_VERSION}" != "${VERSION}" ]]; then
    echo "error: CLI version (${ACTUAL_VERSION}) does not match release version (${VERSION})." >&2
    exit 1
fi
diff -u <("${CLI_BIN}" completions bash) "${APP_DIR}/Contents/Resources/completions/touchy.bash"
diff -u <("${CLI_BIN}" completions zsh) "${APP_DIR}/Contents/Resources/completions/_touchy"
diff -u <("${CLI_BIN}" completions fish) "${APP_DIR}/Contents/Resources/completions/touchy.fish"

"${ROOT_DIR}/scripts/package-dmg.sh" "${VERSION}" "${OUT_DIR}"

if ! git rev-parse "${TAG}" >/dev/null 2>&1; then
    echo "==> Tagging ${TAG}..."
    git tag -a "${TAG}" -m "Touchy ${VERSION}"
    git push origin "${TAG}"
fi

echo "==> Publishing GitHub Release ${TAG}..."
if gh release view "${TAG}" >/dev/null 2>&1; then
    gh release upload "${TAG}" "${DMG_PATH}" "${SHA_PATH}" --clobber
else
    gh release create "${TAG}" "${DMG_PATH}" "${SHA_PATH}" \
        --title "Touchy ${TAG}" \
        --generate-notes
fi

echo "==> Release ${TAG} complete."
