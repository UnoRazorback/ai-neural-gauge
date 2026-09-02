#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR

fail() {
    echo "test failure: $*" >&2
    exit 1
}

[[ -f "${SCRIPT_DIR}/release-safety.sh" ]] ||
    fail "release safety helper is missing"

# shellcheck disable=SC1091
source "${SCRIPT_DIR}/release-safety.sh"

TEST_ROOT="$(mktemp -d "/tmp/ai-neural-gauge-release-safety-tests.XXXXXX")"
readonly TEST_ROOT

cleanup() {
    case "${TEST_ROOT}" in
        /tmp/ai-neural-gauge-release-safety-tests.*)
            rm -rf "${TEST_ROOT}"
            ;;
        *)
            echo "warning: refusing to clean unexpected test path: ${TEST_ROOT}" >&2
            ;;
    esac
}
trap cleanup EXIT

test_benign_release_artifact_is_accepted() {
    local artifact="${TEST_ROOT}/benign"
    printf '%s\n' 'AI Neural Gauge release artifact' > "${artifact}"

    verify_no_local_ai_fixture_markers "${artifact}" ||
        fail "benign release artifact was rejected"
}

test_every_local_ai_fixture_marker_is_rejected() {
    local markers=(
        '--ui-test-local-ai-activity-fixture'
        '--ui-test-local-ai-activity-state'
        '11111111-1111-4111-8111-111111111111'
        '22222222-2222-4222-8222-222222222222'
        'Summarizing · On device · Active'
        'Extracting · On device · Completed 12 minutes ago'
    )

    local index=0
    local marker
    for marker in "${markers[@]}"; do
        local artifact="${TEST_ROOT}/rejected-${index}"
        printf 'prefix\000%s\000suffix\n' "${marker}" > "${artifact}"
        if verify_no_local_ai_fixture_markers "${artifact}" 2>/dev/null; then
            fail "forbidden local AI fixture marker was accepted: ${marker}"
        fi
        index=$((index + 1))
    done
}

test_benign_release_artifact_is_accepted
test_every_local_ai_fixture_marker_is_rejected

echo "Release safety tests passed"
