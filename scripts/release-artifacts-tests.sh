#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR

# shellcheck disable=SC1091
source "${SCRIPT_DIR}/release-artifacts.sh"

TEST_ROOT="$(mktemp -d "/tmp/ai-neural-gauge-release-artifacts-tests.XXXXXX")"
readonly TEST_ROOT

cleanup() {
    case "${TEST_ROOT}" in
        /tmp/ai-neural-gauge-release-artifacts-tests.*)
            rm -rf "${TEST_ROOT}"
            ;;
        *)
            echo "warning: refusing to clean unexpected test path: ${TEST_ROOT}" >&2
            ;;
    esac
}
trap cleanup EXIT

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

test_successful_checksum_is_published_and_verifies() {
    local fixture_dir="${TEST_ROOT}/success"
    local zip_path="${fixture_dir}/fixture.zip"
    local checksum_path="${zip_path}.sha256"
    mkdir -p "${fixture_dir}"
    printf 'deterministic ZIP fixture\n' > "${zip_path}"

    write_release_checksum "${zip_path}" "${checksum_path}"

    [[ -f "${checksum_path}" ]] || fail "successful write did not publish a checksum"
    (
        cd "${fixture_dir}"
        /usr/bin/shasum -a 256 -c "$(basename "${checksum_path}")" >/dev/null
    ) || fail "published checksum did not verify"
}

test_missing_zip_cannot_leave_a_stale_checksum() {
    local fixture_dir="${TEST_ROOT}/missing"
    local zip_path="${fixture_dir}/missing.zip"
    local checksum_path="${zip_path}.sha256"
    mkdir -p "${fixture_dir}"
    printf 'stale checksum\n' > "${checksum_path}"

    if write_release_checksum "${zip_path}" "${checksum_path}" 2>/dev/null; then
        fail "missing ZIP unexpectedly produced a checksum"
    fi
    [[ ! -e "${checksum_path}" ]] || fail "missing ZIP left a stale checksum"
}

test_failed_final_verification_removes_published_checksum() {
    local fixture_dir="${TEST_ROOT}/verify-failure"
    local zip_path="${fixture_dir}/fixture.zip"
    local checksum_path="${zip_path}.sha256"
    local count_path="${fixture_dir}/shasum-count"
    local failing_shasum="${fixture_dir}/failing-shasum"
    mkdir -p "${fixture_dir}"
    printf 'verification fixture\n' > "${zip_path}"

    apply_test_shasum_wrapper "${failing_shasum}"
    if AI_GAUGE_SHASUM_BIN="${failing_shasum}" \
        AI_GAUGE_CHECKSUM_TEST_COUNT="${count_path}" \
        write_release_checksum "${zip_path}" "${checksum_path}" 2>/dev/null; then
        fail "forced final verification failure unexpectedly succeeded"
    fi
    [[ ! -e "${checksum_path}" ]] || fail "failed verification left a checksum"
}

test_interrupted_write_leaves_no_partial_or_published_checksum() {
    local fixture_dir="${TEST_ROOT}/interrupted"
    local zip_path="${fixture_dir}/fixture.zip"
    local checksum_path="${zip_path}.sha256"
    local signal_path="${fixture_dir}/shasum-started"
    local slow_shasum="${fixture_dir}/slow-shasum"
    mkdir -p "${fixture_dir}"
    printf 'interruption fixture\n' > "${zip_path}"

    apply_slow_test_shasum "${slow_shasum}"
    (
        export AI_GAUGE_SHASUM_BIN="${slow_shasum}"
        export AI_GAUGE_CHECKSUM_TEST_SIGNAL="${signal_path}"
        write_release_checksum "${zip_path}" "${checksum_path}"
    ) &
    local writer_pid=$!

    local attempts=0
    while [[ ! -e "${signal_path}" && ${attempts} -lt 100 ]]; do
        /bin/sleep 0.02
        attempts=$((attempts + 1))
    done
    [[ -e "${signal_path}" ]] || fail "slow checksum fixture never started"

    kill -TERM "${writer_pid}"
    if wait "${writer_pid}" 2>/dev/null; then
        fail "interrupted checksum writer unexpectedly succeeded"
    fi
    [[ ! -e "${checksum_path}" ]] || fail "interrupted write published a checksum"
    if compgen -G "${checksum_path}.tmp.*" >/dev/null; then
        fail "interrupted write left a temporary checksum"
    fi
}

test_publish_release_zip_does_not_stage_mutable_app_in_output() {
    local fixture_dir="${TEST_ROOT}/package"
    local source_app="${fixture_dir}/source/AI Neural Gauge.app"
    local output_dir="${fixture_dir}/output"
    local zip_path="${output_dir}/AI-Neural-Gauge-0.3.1-beta.1.zip"
    local checksum_path="${zip_path}.sha256"
    mkdir -p "${source_app}/Contents/MacOS" "${output_dir}"
    printf 'signed app fixture\n' > "${source_app}/Contents/MacOS/AI Neural Gauge"

    publish_release_zip \
        "${source_app}" \
        "0.3.1-beta.1" \
        "${zip_path}" \
        "${checksum_path}"

    [[ -f "${zip_path}" ]] || fail "release ZIP was not published"
    [[ -f "${checksum_path}" ]] || fail "release checksum was not published"
    [[ ! -e "${output_dir}/AI-Neural-Gauge-0.3.1-beta.1" ]] ||
        fail "mutable app staging directory was published beside the ZIP"
    /usr/bin/unzip -Z1 "${zip_path}" |
        /usr/bin/grep -Fxq \
            'AI-Neural-Gauge-0.3.1-beta.1/AI Neural Gauge.app/Contents/MacOS/AI Neural Gauge' ||
        fail "release ZIP does not contain the expected app payload"
    (
        cd "${output_dir}"
        /usr/bin/shasum -a 256 -c "$(basename "${checksum_path}")" >/dev/null
    ) || fail "published package checksum did not verify"
}

apply_test_shasum_wrapper() {
    local wrapper_path="$1"
    {
        printf '%s\n' '#!/bin/bash'
        printf '%s\n' 'set -euo pipefail'
        printf '%s\n' 'count=0'
        # shellcheck disable=SC2016
        printf '%s\n' 'if [[ -f "${AI_GAUGE_CHECKSUM_TEST_COUNT}" ]]; then count="$(<"${AI_GAUGE_CHECKSUM_TEST_COUNT}")"; fi'
        # shellcheck disable=SC2016
        printf '%s\n' 'count=$((count + 1))'
        # shellcheck disable=SC2016
        printf '%s\n' 'printf "%s\n" "${count}" > "${AI_GAUGE_CHECKSUM_TEST_COUNT}"'
        # shellcheck disable=SC2016
        printf '%s\n' '[[ "${count}" -ne 3 ]] || exit 70'
        printf '%s\n' 'exec /usr/bin/shasum "$@"'
    } > "${wrapper_path}"
    chmod +x "${wrapper_path}"
}

apply_slow_test_shasum() {
    local wrapper_path="$1"
    {
        printf '%s\n' '#!/bin/bash'
        printf '%s\n' 'set -euo pipefail'
        # shellcheck disable=SC2016
        printf '%s\n' ': > "${AI_GAUGE_CHECKSUM_TEST_SIGNAL}"'
        printf '%s\n' '/bin/sleep 2'
        printf '%s\n' 'exit 70'
    } > "${wrapper_path}"
    chmod +x "${wrapper_path}"
}

test_successful_checksum_is_published_and_verifies
test_missing_zip_cannot_leave_a_stale_checksum
test_failed_final_verification_removes_published_checksum
test_interrupted_write_leaves_no_partial_or_published_checksum
test_publish_release_zip_does_not_stage_mutable_app_in_output

echo "release artifact checksum tests passed"
