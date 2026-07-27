#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly ROOT_DIR
readonly DEFAULT_DEVELOPER_DIR="/Users/scott/Downloads/Xcode-beta.app/Contents/Developer"
readonly EXPECTED_BUNDLE_ID="com.scottray.ai-neural-gauge"
readonly EXPECTED_DISPLAY_NAME="AI Neural Gauge"
readonly EXPECTED_VERSION="0.3.0"

export DEVELOPER_DIR="${DEVELOPER_DIR:-${DEFAULT_DEVELOPER_DIR}}"

fail() {
    echo "error: $*" >&2
    exit 1
}

plist_value() {
    /usr/libexec/PlistBuddy -c "Print :$1" "${INFO_PLIST}" 2>/dev/null ||
        fail "missing Info.plist key $1"
}

verify_toolchain() {
    [[ -x "${DEVELOPER_DIR}/usr/bin/xcodebuild" ]] ||
        fail "xcodebuild not found under DEVELOPER_DIR=${DEVELOPER_DIR}"

    local version_output
    version_output="$("${DEVELOPER_DIR}/usr/bin/xcodebuild" -version)"
    grep -Fqx "Xcode 27.0" <<<"${version_output}" ||
        fail "release verification requires Xcode 27.0"
    grep -Fqx "Build version 27A5228h" <<<"${version_output}" ||
        fail "release verification requires Xcode build 27A5228h"
}

[[ $# -eq 1 ]] || fail "usage: $0 /path/to/AI\\ Neural\\ Gauge.app"

readonly APP_PATH="$1"
readonly INFO_PLIST="${APP_PATH}/Contents/Info.plist"
readonly EXECUTABLE="${APP_PATH}/Contents/MacOS/AI Neural Gauge"
readonly RESOURCES="${APP_PATH}/Contents/Resources"

verify_toolchain

[[ -d "${APP_PATH}" ]] || fail "app bundle not found: ${APP_PATH}"
[[ -f "${INFO_PLIST}" ]] || fail "Info.plist not found"
[[ -x "${EXECUTABLE}" ]] || fail "app executable not found or not executable"
[[ -d "${RESOURCES}" ]] || fail "resource directory not found"

[[ "$(plist_value CFBundleIdentifier)" == "${EXPECTED_BUNDLE_ID}" ]] ||
    fail "unexpected bundle identifier"
[[ "$(plist_value CFBundleDisplayName)" == "${EXPECTED_DISPLAY_NAME}" ]] ||
    fail "unexpected display name"
[[ "$(plist_value CFBundleShortVersionString)" == "${EXPECTED_VERSION}" ]] ||
    fail "unexpected marketing version"
[[ "$(plist_value LSUIElement)" == "true" ]] ||
    fail "LSUIElement must be true"

ARCHITECTURES="$(/usr/bin/lipo -archs "${EXECUTABLE}")"
readonly ARCHITECTURES
[[ "${ARCHITECTURES}" == "arm64" ]] ||
    fail "expected arm64-only executable, found: ${ARCHITECTURES}"

ICON_NAME="$(plist_value CFBundleIconFile)"
readonly ICON_NAME
[[ -n "${ICON_NAME}" ]] || fail "CFBundleIconFile is empty"
[[ -f "${RESOURCES}/${ICON_NAME%.icns}.icns" ]] ||
    fail "compiled app icon is missing"
[[ -f "${RESOURCES}/Assets.car" ]] ||
    fail "compiled asset catalog is missing"

# The workspace may be FileProvider-backed and can attach Finder metadata after
# staging. Clear attributes only on the explicit app argument before verifying
# its signature; do not traverse or mutate any broader directory.
/usr/bin/xattr -cr "${APP_PATH}"
/usr/bin/codesign --verify --deep --strict --verbose=2 "${APP_PATH}"

INFO_XML="$(/usr/bin/plutil -convert xml1 -o - "${INFO_PLIST}")"
readonly INFO_XML
if grep -Eq '/Users/[^<[:space:]]+' <<<"${INFO_XML}"; then
    fail "personal /Users path found in Info.plist"
fi

while IFS= read -r resource; do
    case "${resource}" in
        *.plist|*.strings|*.json|*.txt|*.md|*.xml|*.html|*.css|*.js)
            if LC_ALL=C grep -aEq '/Users/[^[:space:]<"]+' "${resource}"; then
                fail "personal /Users path found in text resource: ${resource#"${ROOT_DIR}"/}"
            fi
            ;;
    esac
done < <(/usr/bin/find "${RESOURCES}" -type f -print)

echo "Verified AI Neural Gauge ${EXPECTED_VERSION}"
echo "  bundle: ${EXPECTED_BUNDLE_ID}"
echo "  architecture: ${ARCHITECTURES}"
echo "  icon: ${ICON_NAME%.icns}.icns"
echo "  LSUIElement: true"
echo "  signature: valid"
echo "  personal paths: none in plist/text resources"
