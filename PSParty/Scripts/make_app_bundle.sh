#!/bin/bash
# Builds "PS Party.app" into dist/. --install also replaces /Applications/PS Party.app
# (quitting a running copy first) and opens it.
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="PS Party"
BUILD_DIR=".build/release"
APP_DIR="dist/${APP_NAME}.app"

swift build -c release

rm -rf "dist"
mkdir -p "${APP_DIR}/Contents/MacOS" "${APP_DIR}/Contents/Resources"
cp "${BUILD_DIR}/PSParty" "${APP_DIR}/Contents/MacOS/PSParty"
cp "Resources/Info.plist" "${APP_DIR}/Contents/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then
    cp "Resources/AppIcon.icns" "${APP_DIR}/Contents/Resources/AppIcon.icns"
fi

codesign --force --deep --sign - --entitlements "Resources/PSParty.entitlements" "${APP_DIR}"
echo "Built ${APP_DIR}"

if [ "${1:-}" = "--install" ]; then
    osascript -e 'tell application id "com.farazfarid.psparty" to quit' >/dev/null 2>&1 || true
    sleep 1
    rm -rf "/Applications/${APP_NAME}.app"
    ditto "${APP_DIR}" "/Applications/${APP_NAME}.app"
    open "/Applications/${APP_NAME}.app"
    echo "Installed /Applications/${APP_NAME}.app"
fi
