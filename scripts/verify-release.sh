#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly ROOT_DIR
readonly EXPECTED_BUNDLE_ID="com.scottray.ai-neural-gauge"
readonly EXPECTED_DISPLAY_NAME="AI Neural Gauge"
readonly EXPECTED_VERSION="0.3.1"
readonly EXPECTED_BUILD="5"
readonly EXPECTED_MINIMUM_SYSTEM_VERSION="13.0"

# shellcheck disable=SC1091
source "${SCRIPT_DIR}/release-toolchain.sh"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/release-safety.sh"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/release-activity.sh"
configure_release_developer_dir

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
    release_xcode_version_matches "${version_output}" ||
        fail "release verification requires $(release_xcode_requirement)"
}

ALLOW_ADHOC=false
if [[ "${1:-}" == --allow-adhoc ]]; then
    ALLOW_ADHOC=true
    shift
fi
readonly ALLOW_ADHOC
[[ $# -eq 1 ]] || fail "usage: $0 [--allow-adhoc] /path/to/AI\\ Neural\\ Gauge.app"

readonly APP_PATH="$1"
readonly INFO_PLIST="${APP_PATH}/Contents/Info.plist"
readonly EXECUTABLE="${APP_PATH}/Contents/MacOS/AI Neural Gauge"
readonly RESOURCES="${APP_PATH}/Contents/Resources"
readonly REPORTER="${APP_PATH}/Contents/Helpers/ai-gauge-reporter"

verify_toolchain

[[ -d "${APP_PATH}" ]] || fail "app bundle not found: ${APP_PATH}"
[[ -f "${INFO_PLIST}" ]] || fail "Info.plist not found"
[[ -x "${EXECUTABLE}" ]] || fail "app executable not found or not executable"
[[ -d "${RESOURCES}" ]] || fail "resource directory not found"
[[ -x "${REPORTER}" ]] || fail "reporter helper not found or not executable"
[[ "$(/usr/bin/find "${APP_PATH}/Contents/Helpers" -type f -name ai-gauge-reporter | wc -l | tr -d ' ')" == "1" ]] ||
    fail "expected exactly one reporter helper"
verify_no_local_ai_fixture_markers "${EXECUTABLE}" ||
    fail "release executable contains local AI UI-test fixture data"

[[ "$(plist_value CFBundleIdentifier)" == "${EXPECTED_BUNDLE_ID}" ]] ||
    fail "unexpected bundle identifier"
[[ "$(plist_value CFBundleDisplayName)" == "${EXPECTED_DISPLAY_NAME}" ]] ||
    fail "unexpected display name"
[[ "$(plist_value CFBundleShortVersionString)" == "${EXPECTED_VERSION}" ]] ||
    fail "unexpected marketing version"
[[ "$(plist_value CFBundleVersion)" == "${EXPECTED_BUILD}" ]] ||
    fail "unexpected build version"
[[ "$(plist_value LSMinimumSystemVersion)" == "${EXPECTED_MINIMUM_SYSTEM_VERSION}" ]] ||
    fail "unexpected minimum system version"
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
/usr/bin/codesign --verify --strict --verbose=2 "${REPORTER}"
CODESIGN_DETAILS="$(/usr/bin/codesign -d --verbose=4 "${APP_PATH}" 2>&1)"
readonly CODESIGN_DETAILS
verify_release_signer "${CODESIGN_DETAILS}" "${ALLOW_ADHOC}" ||
    fail "production release requires Developer ID Application signing from team DZ8B5454ZN"
if ! grep -Fxq 'Signature=adhoc' <<<"${CODESIGN_DETAILS}"; then
    /usr/bin/codesign --verify --strict \
        -R '=anchor apple generic and certificate leaf[subject.OU] = "DZ8B5454ZN" and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' \
        "${APP_PATH}"
else
    echo "Nonproduction ad-hoc verification: shared container authorization is not established"
fi
grep -Eq '^CodeDirectory .*flags=.*\([^)]*runtime[^)]*\)' <<<"${CODESIGN_DETAILS}" ||
    fail "hardened runtime flag is missing"

REPORTER_CODESIGN_DETAILS="$(/usr/bin/codesign -d --verbose=4 "${REPORTER}" 2>&1)"
readonly REPORTER_CODESIGN_DETAILS
verify_release_signer "${REPORTER_CODESIGN_DETAILS}" "${ALLOW_ADHOC}" ||
    fail "reporter helper must use the same approved signing boundary"
grep -Eq '^CodeDirectory .*flags=.*\([^)]*runtime[^)]*\)' <<<"${REPORTER_CODESIGN_DETAILS}" ||
    fail "reporter hardened runtime flag is missing"

ENTITLEMENTS_FILE="$(mktemp /tmp/gauge-release-entitlements.XXXXXX)"
REPORTER_ENTITLEMENTS_FILE="$(mktemp /tmp/gauge-reporter-entitlements.XXXXXX)"
trap 'rm -f "${ENTITLEMENTS_FILE}" "${REPORTER_ENTITLEMENTS_FILE}"' EXIT
/usr/bin/codesign -d --entitlements :- "${APP_PATH}" >"${ENTITLEMENTS_FILE}" 2>/dev/null
verify_release_activity_configuration "${INFO_PLIST}" "${ENTITLEMENTS_FILE}" ||
    fail "signed activity entitlement and production Info configuration must match"
/usr/bin/codesign -d --entitlements :- "${REPORTER}" >"${REPORTER_ENTITLEMENTS_FILE}" 2>/dev/null
[[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups:0' "${REPORTER_ENTITLEMENTS_FILE}" 2>/dev/null)" == "${RELEASE_ACTIVITY_GROUP}" ]] ||
    fail "reporter App Group entitlement does not match the app"
if /usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups:1' "${REPORTER_ENTITLEMENTS_FILE}" >/dev/null 2>&1; then
    fail "reporter has an unexpected additional App Group entitlement"
fi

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
echo "  build: ${EXPECTED_BUILD}"
echo "  minimum macOS: ${EXPECTED_MINIMUM_SYSTEM_VERSION}"
echo "  icon: ${ICON_NAME%.icns}.icns"
echo "  LSUIElement: true"
echo "  signature: valid, hardened runtime"
echo "  personal paths: none in plist/text resources"
