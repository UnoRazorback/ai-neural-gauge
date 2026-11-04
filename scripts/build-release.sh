#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly ROOT_DIR
readonly PROJECT_PATH="${ROOT_DIR}/AI Neural Gauge.xcodeproj"
readonly SCHEME="AI Neural Gauge"
readonly RELEASE_ENTITLEMENTS="${ROOT_DIR}/AI Neural Gauge/Resources/AI-Neural-Gauge.entitlements"
readonly REPORTER_ENTITLEMENTS="${ROOT_DIR}/AI Gauge Reporter/AI-Gauge-Reporter.entitlements"
readonly MARKETING_VERSION="0.3.1"
readonly ARTIFACT_VERSION="0.3.1-5"
BUILD_ROOT="$(mktemp -d "/tmp/ai-neural-gauge-release.XXXXXX")"
readonly BUILD_ROOT
readonly ARCHIVE_PATH="${BUILD_ROOT}/AI Neural Gauge.xcarchive"
readonly SIGNING_APP="${BUILD_ROOT}/AI Neural Gauge.app"
readonly LEGACY_STAGE_DIR="${ROOT_DIR}/dist/AI-Neural-Gauge-${ARTIFACT_VERSION}"
readonly ZIP_PATH="${ROOT_DIR}/dist/AI-Neural-Gauge-${ARTIFACT_VERSION}.zip"
readonly CHECKSUM_PATH="${ZIP_PATH}.sha256"

# shellcheck disable=SC1091
source "${SCRIPT_DIR}/release-toolchain.sh"
# shellcheck disable=SC1091
source "${SCRIPT_DIR}/release-artifacts.sh"

cleanup() {
    case "${BUILD_ROOT}" in
        /tmp/ai-neural-gauge-release.*)
            rm -rf "${BUILD_ROOT}"
            ;;
        *)
            echo "warning: refusing to clean unexpected temporary path: ${BUILD_ROOT}" >&2
            ;;
    esac
}

trap cleanup EXIT

fail() {
    echo "error: $*" >&2
    exit 1
}

verify_toolchain() {
    [[ -x "${DEVELOPER_DIR}/usr/bin/xcodebuild" ]] ||
        fail "xcodebuild not found under DEVELOPER_DIR=${DEVELOPER_DIR}"

    local version_output
    version_output="$("${DEVELOPER_DIR}/usr/bin/xcodebuild" -version)"
    release_xcode_version_matches "${version_output}" ||
        fail "release requires $(release_xcode_requirement)"

    echo "Using ${version_output//$'\n'/, }"
}

clean_release_outputs() {
    [[ "${LEGACY_STAGE_DIR}" == "${ROOT_DIR}/dist/AI-Neural-Gauge-${ARTIFACT_VERSION}" ]] ||
        fail "refusing to clean unexpected staging path"

    rm -rf "${LEGACY_STAGE_DIR}"
    rm -f "${ZIP_PATH}"
    remove_release_checksum "${CHECKSUM_PATH}"
    mkdir -p "$(dirname "${ZIP_PATH}")"
}

clean_release_outputs
configure_release_developer_dir
verify_toolchain
echo "Building AI Neural Gauge ${MARKETING_VERSION} artifact ${ARTIFACT_VERSION}"

"${DEVELOPER_DIR}/usr/bin/xcodebuild" test \
    -project "${PROJECT_PATH}" \
    -scheme "${SCHEME}" \
    -destination "platform=macOS,arch=arm64" \
    -derivedDataPath "${BUILD_ROOT}/DerivedData"

"${DEVELOPER_DIR}/usr/bin/xcodebuild" archive \
    -project "${PROJECT_PATH}" \
    -scheme "${SCHEME}" \
    -configuration Release \
    -destination "generic/platform=macOS" \
    -archivePath "${ARCHIVE_PATH}" \
    -derivedDataPath "${BUILD_ROOT}/DerivedData" \
    ARCHS=arm64 \
    ONLY_ACTIVE_ARCH=YES \
    SKIP_INSTALL=NO

readonly ARCHIVED_APP="${ARCHIVE_PATH}/Products/Applications/AI Neural Gauge.app"
[[ -d "${ARCHIVED_APP}" ]] || fail "archive did not contain AI Neural Gauge.app"

# Sign outside FileProvider-backed project directories so Finder metadata cannot
# race codesign; only the finished app is copied to the public staging path.
/usr/bin/ditto "${ARCHIVED_APP}" "${SIGNING_APP}"

# Local packages use an ad-hoc signature so integrity can be verified. A public
# download still requires Developer ID signing and Apple notarization.
/usr/bin/xattr -cr "${SIGNING_APP}"
readonly SIGNING_HELPER="${SIGNING_APP}/Contents/Helpers/ai-gauge-reporter"
[[ -x "${SIGNING_HELPER}" ]] || fail "archive did not contain the reporter helper"
if [[ -n "${AI_GAUGE_SIGNING_IDENTITY:-}" ]]; then
    /usr/bin/codesign --force --options runtime --timestamp \
        --entitlements "${REPORTER_ENTITLEMENTS}" --sign "${AI_GAUGE_SIGNING_IDENTITY}" "${SIGNING_HELPER}"
    /usr/bin/codesign --force --options runtime --timestamp \
        --entitlements "${RELEASE_ENTITLEMENTS}" --sign "${AI_GAUGE_SIGNING_IDENTITY}" "${SIGNING_APP}"
else
    /usr/bin/codesign --force --options runtime --entitlements "${REPORTER_ENTITLEMENTS}" --sign - "${SIGNING_HELPER}"
    /usr/bin/codesign --force --options runtime --entitlements "${RELEASE_ENTITLEMENTS}" --sign - "${SIGNING_APP}"
fi

if [[ -n "${AI_GAUGE_SIGNING_IDENTITY:-}" ]]; then
    "${SCRIPT_DIR}/verify-release.sh" "${SIGNING_APP}"
else
    "${SCRIPT_DIR}/verify-release.sh" --allow-adhoc "${SIGNING_APP}"
fi
publish_release_zip \
    "${SIGNING_APP}" \
    "${ARTIFACT_VERSION}" \
    "${ZIP_PATH}" \
    "${CHECKSUM_PATH}"

echo "Release ZIP: ${ZIP_PATH}"
echo "Release checksum: ${CHECKSUM_PATH}"
