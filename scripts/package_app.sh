#!/bin/zsh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="RCSOneRosterJSONParserGUI"
APP_BUNDLE_NAME="${APP_NAME}.app"
APP_IDENTIFIER="org.rcsnc.${APP_NAME}"
APP_VERSION="$(tr -d '[:space:]' < "${ROOT_DIR}/VERSION")"
APP_BUILD="1"
ICON_SOURCE="${ICON_SOURCE:-/Users/mike/RCSOneRosterJSON.png}"
DIST_DIR="${ROOT_DIR}/dist"
APP_PATH="${DIST_DIR}/${APP_BUNDLE_NAME}"
ZIP_PATH="${DIST_DIR}/${APP_NAME}.zip"
PKG_PATH="${DIST_DIR}/${APP_NAME}-${APP_VERSION}.pkg"
PKG_SHA_PATH="${PKG_PATH}.sha256"
ICON_NAME="RCSOneRosterJSON"
ICONSET_DIR="/tmp/${ICON_NAME}.iconset"
ICON_ICNS="/tmp/${ICON_NAME}.icns"
APP_SIGN_IDENTITY="${APP_SIGN_IDENTITY:-Developer ID Application: Rutherford County Schools (S6PHL8CDV2)}"
PKG_SIGN_IDENTITY="${PKG_SIGN_IDENTITY:-Developer ID Installer: Rutherford County Schools (S6PHL8CDV2)}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
RELEASE_BIN="${ROOT_DIR}/.build/arm64-apple-macosx/release/${APP_NAME}"

if [[ ! -f "${ICON_SOURCE}" ]]; then
  echo "Icon source not found at ${ICON_SOURCE}" >&2
  exit 1
fi

mkdir -p "${ROOT_DIR}/.codex-home" "${ROOT_DIR}/.build/ModuleCache" "${DIST_DIR}"

env HOME="${ROOT_DIR}/.codex-home" \
  CLANG_MODULE_CACHE_PATH="${ROOT_DIR}/.build/ModuleCache" \
  swift build -c release --product "${APP_NAME}"

rm -rf "${ICONSET_DIR}" "${ICON_ICNS}" "${APP_PATH}" "${ZIP_PATH}" "${PKG_PATH}" "${PKG_SHA_PATH}"
mkdir -p "${ICONSET_DIR}"

for size in 16 32 128 256 512; do
  sips -z "${size}" "${size}" "${ICON_SOURCE}" --out "${ICONSET_DIR}/icon_${size}x${size}.png" >/dev/null
  double_size=$((size * 2))
  sips -z "${double_size}" "${double_size}" "${ICON_SOURCE}" --out "${ICONSET_DIR}/icon_${size}x${size}@2x.png" >/dev/null
done

iconutil -c icns "${ICONSET_DIR}" -o "${ICON_ICNS}"

mkdir -p "${APP_PATH}/Contents/MacOS" "${APP_PATH}/Contents/Resources"
cp "${RELEASE_BIN}" "${APP_PATH}/Contents/MacOS/${APP_NAME}"
cp "${ICON_ICNS}" "${APP_PATH}/Contents/Resources/${ICON_NAME}.icns"

cat > "${APP_PATH}/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>en</string>
  <key>CFBundleExecutable</key>
  <string>${APP_NAME}</string>
  <key>CFBundleIconFile</key>
  <string>${ICON_NAME}</string>
  <key>CFBundleIdentifier</key>
  <string>${APP_IDENTIFIER}</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>${APP_NAME}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>${APP_VERSION}</string>
  <key>CFBundleVersion</key>
  <string>${APP_BUILD}</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

codesign --force --options runtime --timestamp --sign "${APP_SIGN_IDENTITY}" "${APP_PATH}"
ditto -c -k --sequesterRsrc --keepParent "${APP_PATH}" "${ZIP_PATH}"
pkgbuild --component "${APP_PATH}" --install-location /Applications --sign "${PKG_SIGN_IDENTITY}" "${PKG_PATH}"

if [[ -n "${NOTARY_PROFILE}" ]]; then
  xcrun notarytool submit "${PKG_PATH}" --keychain-profile "${NOTARY_PROFILE}" --wait
  xcrun stapler staple "${PKG_PATH}"
fi

shasum -a 256 "${PKG_PATH}" > "${PKG_SHA_PATH}"

echo "Created ${APP_PATH}"
echo "Created ${ZIP_PATH}"
echo "Created ${PKG_PATH}"
echo "Created ${PKG_SHA_PATH}"
