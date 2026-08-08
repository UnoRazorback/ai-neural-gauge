#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly ROOT_DIR
readonly PROJECT_PATH="${ROOT_DIR}/AI Neural Gauge.xcodeproj"
readonly SCHEME="AI Neural Gauge"
readonly MARKETING_VERSION="0.3.1"
readonly ARTIFACT_VERSION="0.3.1-beta.1"
BUILD_ROOT="$(mktemp -d "/tmp/ai-neural-gauge-release.XXXXXX")"
readonly BUILD_ROOT
readonly ARCHIVE_PATH="${BUILD_ROOT}/AI Neural Gauge.xcarchive"
readonly SIGNING_APP="${BUILD_ROOT}/AI Neural Gauge.app"
readonly STAGE_DIR="${ROOT_DIR}/dist/AI-Neural-Gauge-${ARTIFACT_VERSION}"
readonly STAGED_APP="${STAGE_DIR}/AI Neural Gauge.app"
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
        fail "release requires Xcode 27.0 build 27A5228h"

    echo "Using ${version_output//$'\n'/, }"
}

clean_release_outputs() {
    [[ "${STAGE_DIR}" == "${ROOT_DIR}/dist/AI-Neural-Gauge-${ARTIFACT_VERSION}" ]] ||
        fail "refusing to clean unexpected staging path"

    rm -rf "${STAGE_DIR}"
    rm -f "${ZIP_PATH}"
    remove_release_checksum "${CHECKSUM_PATH}"
    mkdir -p "${STAGE_DIR}"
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
if [[ -n "${AI_GAUGE_SIGNING_IDENTITY:-}" ]]; then
    /usr/bin/codesign --force --deep --options runtime --timestamp \
        --sign "${AI_GAUGE_SIGNING_IDENTITY}" "${SIGNING_APP}"
else
    /usr/bin/codesign --force --deep --options runtime --sign - "${SIGNING_APP}"
fi

/usr/bin/ditto "${SIGNING_APP}" "${STAGED_APP}"
"${SCRIPT_DIR}/verify-release.sh" "${STAGED_APP}"

(
    cd "${ROOT_DIR}/dist"
    /usr/bin/zip -qry -X "${ZIP_PATH}" "$(basename "${STAGE_DIR}")"
)
write_release_checksum "${ZIP_PATH}" "${CHECKSUM_PATH}"

echo "Release app: ${STAGED_APP}"
echo "Release ZIP: ${ZIP_PATH}"
echo "Release checksum: ${CHECKSUM_PATH}"
