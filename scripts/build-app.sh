#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${1:-${ROOT_DIR}/dist}"
APP_DIR="${OUT_DIR}/Touchy.app"
CONTENTS="${APP_DIR}/Contents"
MACOS_DIR="${CONTENTS}/MacOS"
FRAMEWORKS_DIR="${CONTENTS}/Frameworks"
RESOURCES_DIR="${CONTENTS}/Resources"

cd "${ROOT_DIR}"

BUILD_CONFIG="${TOUCHY_BUILD_CONFIG:-release}"
if [[ "${BUILD_CONFIG}" != "release" && "${BUILD_CONFIG}" != "debug" ]]; then
    echo "error: TOUCHY_BUILD_CONFIG must be 'release' or 'debug', got '${BUILD_CONFIG}'" >&2
    exit 1
fi

echo "==> Validating Resources/Info.plist..."
plutil -lint Resources/Info.plist >/dev/null
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"

ICON_TMP_DIR="$(mktemp -d)"
ICON_TMP="${ICON_TMP_DIR}/Touchy.icns"
trap 'rm -rf "${ICON_TMP_DIR}"' EXIT

echo "==> Generating app icon in background..."
swift "${ROOT_DIR}/scripts/generate-icon.swift" "${ICON_TMP}" &
ICON_PID=$!

echo "==> Building Touchy v${VERSION} (${BUILD_CONFIG}, arm64)..."
swift build -c "${BUILD_CONFIG}" --arch arm64 --disable-index-store

CANDIDATE_BIN_DIR=".build/arm64-apple-macosx/${BUILD_CONFIG}"
if [[ -x "${CANDIDATE_BIN_DIR}/Touchy" && -x "${CANDIDATE_BIN_DIR}/touchy-cli" ]]; then
    BIN_DIR="${CANDIDATE_BIN_DIR}"
else
    BIN_DIR="$(swift build -c "${BUILD_CONFIG}" --arch arm64 --show-bin-path)"
fi
APP_BIN="${BIN_DIR}/Touchy"
CLI_BIN="${BIN_DIR}/touchy-cli"

wait "${ICON_PID}"

if [[ ! -x "${APP_BIN}" || ! -x "${CLI_BIN}" ]]; then
    echo "error: expected built binaries in ${BIN_DIR}" >&2
    exit 1
fi

# Locate Sparkle.framework built/unpacked by SwiftPM
SPARKLE_FW=""
for candidate in \
    "${BIN_DIR}/Sparkle.framework" \
    ".build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework" \
    $(find .build -path "*/Sparkle.xcframework/macos-*/Sparkle.framework" -maxdepth 6 2>/dev/null || true)
do
    if [[ -d "${candidate}" ]]; then
        SPARKLE_FW="${candidate}"
        break
    fi
done

if [[ -z "${SPARKLE_FW}" ]]; then
    echo "error: could not locate Sparkle.framework inside .build/" >&2
    exit 1
fi

rm -rf "${APP_DIR}"
mkdir -p "${MACOS_DIR}" "${FRAMEWORKS_DIR}" "${RESOURCES_DIR}"

cp "Resources/Info.plist" "${CONTENTS}/Info.plist"
cp "${APP_BIN}" "${MACOS_DIR}/Touchy"
cp "${CLI_BIN}" "${MACOS_DIR}/touchy-cli"
chmod +x "${MACOS_DIR}/Touchy" "${MACOS_DIR}/touchy-cli"

echo "==> Embedding Sparkle.framework from ${SPARKLE_FW}..."
ditto "${SPARKLE_FW}" "${FRAMEWORKS_DIR}/Sparkle.framework"

# Ensure Touchy resolves @rpath/Sparkle.framework inside Contents/Frameworks
if ! otool -l "${MACOS_DIR}/Touchy" | grep -q "@executable_path/../Frameworks"; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "${MACOS_DIR}/Touchy"
fi

echo "==> Embedding generated app icon..."
mv "${ICON_TMP}" "${RESOURCES_DIR}/Touchy.icns"

echo "==> Generating shell completions..."
COMPLETIONS_DIR="${RESOURCES_DIR}/completions"
mkdir -p "${COMPLETIONS_DIR}"
"${CLI_BIN}" completions bash > "${COMPLETIONS_DIR}/touchy.bash"
"${CLI_BIN}" completions zsh > "${COMPLETIONS_DIR}/_touchy"
"${CLI_BIN}" completions fish > "${COMPLETIONS_DIR}/touchy.fish"
test -s "${COMPLETIONS_DIR}/touchy.bash"
test -s "${COMPLETIONS_DIR}/_touchy"
test -s "${COMPLETIONS_DIR}/touchy.fish"

echo "==> Ad-hoc code signing ${APP_DIR} (nested Sparkle XPC/Updater inside-out)..."
SPARKLE_B="${FRAMEWORKS_DIR}/Sparkle.framework/Versions/B"
for nested in \
    "${SPARKLE_B}/XPCServices/Installer.xpc" \
    "${SPARKLE_B}/XPCServices/Downloader.xpc" \
    "${SPARKLE_B}/Autoupdate" \
    "${SPARKLE_B}/Updater.app" \
    "${FRAMEWORKS_DIR}/Sparkle.framework"
do
    if [[ -e "${nested}" ]]; then
        codesign --force --sign - "${nested}"
    fi
done
codesign --force --sign - "${MACOS_DIR}/touchy-cli"
codesign --force --sign - "${MACOS_DIR}/Touchy"
codesign --force --sign - --identifier "dev.gridness.touchy" "${APP_DIR}"
codesign --verify --deep --strict "${APP_DIR}"

echo "==> Built ${APP_DIR}"
