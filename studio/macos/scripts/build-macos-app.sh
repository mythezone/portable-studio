#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MACOS_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
REPO_ROOT="$(cd "${MACOS_DIR}/../.." && pwd)"
PKG_DIR="${MACOS_DIR}/PortableStudio"
PACKAGING_DIR="${MACOS_DIR}/Packaging"
DIST_DIR="${MACOS_DIR}/dist"
SITE_ASSETS_DIR="${REPO_ROOT}/site/assets"

VERSION="0.1.0"
BUILD_NUMBER="1"
ARCH="arm64"
IDENTITY="-"
INSTALLER_IDENTITY=""
APP_STORE=0
SKIP_DMG=0
RUN_TESTS=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      VERSION="$2"
      shift 2
      ;;
    --build-number)
      BUILD_NUMBER="$2"
      shift 2
      ;;
    --arch)
      ARCH="$2"
      shift 2
      ;;
    --identity)
      IDENTITY="$2"
      shift 2
      ;;
    --installer-identity)
      INSTALLER_IDENTITY="$2"
      shift 2
      ;;
    --app-store)
      APP_STORE=1
      shift
      ;;
    --skip-dmg)
      SKIP_DMG=1
      shift
      ;;
    --run-tests)
      RUN_TESTS=1
      shift
      ;;
    -h|--help)
      cat <<'EOF'
Usage: build-macos-app.sh [options]
  --version <ver>              Bundle version (default: 0.1.0)
  --build-number <num>         Bundle build number (default: 1)
  --arch <arm64|x86_64>        Target macOS architecture (default: arm64)
  --identity <name|->          Codesign identity (default: - ad-hoc)
  --installer-identity <name>  Optional 3rd Party Mac Developer Installer cert for signed .pkg
  --app-store                  Use Mac App Store sandbox entitlements & emit .pkg
  --skip-dmg                   Skip DMG packaging
  --run-tests                  Run swift test before building release bundle
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
done

mkdir -p "${DIST_DIR}" "${SITE_ASSETS_DIR}"

echo "[1/6] Generating Portable Studio AppIcon..."
python3 "${SCRIPT_DIR}/generate-icon.py"

if [[ "${RUN_TESTS}" -eq 1 ]]; then
  echo "[2/6] Running Swift unit tests..."
  (cd "${PKG_DIR}" && swift test)
else
  echo "[2/6] Skipping swift test (pass --run-tests to execute)"
fi

echo "[3/6] Building release binary (${ARCH})..."
(cd "${PKG_DIR}" && swift build -c release --arch "${ARCH}")
BIN_DIR="$(cd "${PKG_DIR}" && swift build -c release --arch "${ARCH}" --show-bin-path)"
BIN_PATH="${BIN_DIR}/PortableStudio"
if [[ ! -x "${BIN_PATH}" ]]; then
  echo "ERROR: Compiled binary not found at ${BIN_PATH}" >&2
  exit 1
fi

APP_NAME="Portable Studio.app"
APP_DIR="${DIST_DIR}/${APP_NAME}"
CONTENTS_DIR="${APP_DIR}/Contents"
MACOS_BIN_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

rm -rf "${APP_DIR}"
mkdir -p "${MACOS_BIN_DIR}" "${RESOURCES_DIR}"

echo "[4/6] Assembling ${APP_NAME} bundle..."
cp "${BIN_PATH}" "${MACOS_BIN_DIR}/PortableStudio"
chmod +x "${MACOS_BIN_DIR}/PortableStudio"
cp "${PACKAGING_DIR}/Info.plist" "${CONTENTS_DIR}/Info.plist"
cp "${PACKAGING_DIR}/AppIcon.icns" "${RESOURCES_DIR}/AppIcon.icns"
cp "${PACKAGING_DIR}/PrivacyInfo.xcprivacy" "${RESOURCES_DIR}/PrivacyInfo.xcprivacy"
printf 'APPL????' > "${CONTENTS_DIR}/PkgInfo"

/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "${CONTENTS_DIR}/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER}" "${CONTENTS_DIR}/Info.plist"

if [[ "${APP_STORE}" -eq 1 ]]; then
  ENTITLEMENTS="${PACKAGING_DIR}/PortableStudio-MAS.entitlements"
  EDITION="mas-sandbox"
else
  ENTITLEMENTS="${PACKAGING_DIR}/PortableStudio-Direct.entitlements"
  EDITION="direct"
fi

echo "[5/6] Signing ${APP_NAME} (${EDITION}, identity=${IDENTITY})..."
if [[ "${IDENTITY}" == "-" ]]; then
  codesign --force --deep --sign - --entitlements "${ENTITLEMENTS}" "${APP_DIR}"
  SIGNING_MODE="ad-hoc"
else
  codesign --force --deep --options runtime --timestamp --sign "${IDENTITY}" --entitlements "${ENTITLEMENTS}" "${APP_DIR}"
  SIGNING_MODE="signed:${IDENTITY}"
fi
codesign --verify --deep --strict --verbose=2 "${APP_DIR}"

if [[ "${APP_STORE}" -eq 1 ]]; then
  PKG_PATH="${DIST_DIR}/PortableStudio-${VERSION}-macOS-${ARCH}-MAS.pkg"
  rm -f "${PKG_PATH}"
  if [[ -n "${INSTALLER_IDENTITY}" ]]; then
    productbuild --component "${APP_DIR}" /Applications --sign "${INSTALLER_IDENTITY}" "${PKG_PATH}"
  else
    productbuild --component "${APP_DIR}" /Applications "${PKG_PATH}"
  fi
  echo "Created App Store installer package: ${PKG_PATH}"
fi

if [[ "${SKIP_DMG}" -eq 0 ]]; then
  DMG_NAME="PortableStudio-${VERSION}-macOS-${ARCH}.dmg"
  DMG_PATH="${DIST_DIR}/${DMG_NAME}"
  DMG_STAGE="$(mktemp -d "${TMPDIR:-/tmp}/portable_studio_dmg.XXXXXX")"
  trap 'rm -rf "${DMG_STAGE}"' EXIT

  echo "[6/6] Creating and verifying ${DMG_NAME}..."
  cp -R "${APP_DIR}" "${DMG_STAGE}/${APP_NAME}"
  ln -s /Applications "${DMG_STAGE}/Applications"
  rm -f "${DMG_PATH}"
  hdiutil create \
    -volname "Portable Studio" \
    -srcfolder "${DMG_STAGE}" \
    -ov \
    -format UDZO \
    "${DMG_PATH}" >/dev/null

  hdiutil verify "${DMG_PATH}" >/dev/null
  DMG_SHA256="$(shasum -a 256 "${DMG_PATH}" | awk '{print $1}')"
  DMG_SIZE_BYTES="$(stat -f%z "${DMG_PATH}")"

  printf '%s  %s\n' "${DMG_SHA256}" "${DMG_NAME}" > "${DMG_PATH}.sha256"
  printf '%s  %s\n' "${DMG_SHA256}" "${DMG_NAME}" > "${SITE_ASSETS_DIR}/dmg-sha256.txt"

  python3 - "${SITE_ASSETS_DIR}/release-meta.json" "${VERSION}" "${BUILD_NUMBER}" "${ARCH}" "${DMG_NAME}" "${DMG_SHA256}" "${DMG_SIZE_BYTES}" "${SIGNING_MODE}" <<'PY'
import datetime, json, sys
from pathlib import Path

out_path = Path(sys.argv[1])
payload = {
    "appName": "Portable Studio",
    "bundleIdentifier": "com.muiao.portable.studio",
    "version": sys.argv[2],
    "buildNumber": sys.argv[3],
    "arch": sys.argv[4],
    "dmgFilename": sys.argv[5],
    "dmgDownloadUrl": f"https://github.com/mythezone/portable-studio/releases/download/v{sys.argv[2]}/{sys.argv[5]}",
    "sha256": sys.argv[6],
    "sizeBytes": int(sys.argv[7]),
    "signingMode": sys.argv[8],
    "minimumSystemVersion": "14.0",
    "builtAt": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
}
out_path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
PY

  echo "DMG: ${DMG_PATH}"
  echo "SHA256: ${DMG_SHA256} (${DMG_SIZE_BYTES} bytes)"
fi
