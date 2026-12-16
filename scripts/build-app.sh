#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-0.1.0}"
OUT_DIR="${2:-${ROOT_DIR}/dist}"
APP_DIR="${OUT_DIR}/Touchy.app"

echo "==> Building Touchy v${VERSION} (release, arm64)..."
cd "${ROOT_DIR}"
swift build -c release --arch arm64 --product Touchy
swift build -c release --arch arm64 --product touchy-cli

BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"
APP_BIN="${BIN_DIR}/Touchy"
CLI_BIN="${BIN_DIR}/touchy-cli"

if [[ ! -x "${APP_BIN}" || ! -x "${CLI_BIN}" ]]; then
    echo "error: expected built binaries in ${BIN_DIR}" >&2
    exit 1
fi

rm -rf "${APP_DIR}"
mkdir -p "${APP_DIR}/Contents/MacOS" "${APP_DIR}/Contents/Resources"

cp "${APP_BIN}" "${APP_DIR}/Contents/MacOS/Touchy"
cp "${CLI_BIN}" "${APP_DIR}/Contents/MacOS/touchy-cli"
chmod +x "${APP_DIR}/Contents/MacOS/Touchy" "${APP_DIR}/Contents/MacOS/touchy-cli"

echo "==> Generating app icon..."
swift "${ROOT_DIR}/scripts/generate-icon.swift" "${APP_DIR}/Contents/Resources/Touchy.icns"

cat > "${APP_DIR}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>Touchy</string>
    <key>CFBundleIconFile</key>
    <string>Touchy</string>
    <key>CFBundleIdentifier</key>
    <string>dev.gridness.touchy</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Touchy</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${VERSION}</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2026 gridness. Licensed under MPL-2.0.</string>
</dict>
</plist>
EOF

echo "==> Ad-hoc code signing ${APP_DIR}..."
codesign --force --deep --sign - --identifier "dev.gridness.touchy" "${APP_DIR}"
codesign --verify --deep --strict "${APP_DIR}"

echo "==> Built ${APP_DIR}"
