#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR

# shellcheck disable=SC1091
source "${SCRIPT_DIR}/release-toolchain.sh"

fail() {
    echo "test failure: $*" >&2
    exit 1
}

assert_equal() {
    local expected="$1"
    local actual="$2"
    local message="$3"
    [[ "${actual}" == "${expected}" ]] ||
        fail "${message}: expected '${expected}', found '${actual}'"
}

export DEVELOPER_DIR="/opt/Selected.app/Contents/Developer"
export XCODE_BETA_PATH="/opt/Beta.app"
assert_equal \
    "/opt/Selected.app/Contents/Developer" \
    "$(resolve_release_developer_dir)" \
    "DEVELOPER_DIR must take precedence"

unset DEVELOPER_DIR
assert_equal \
    "/opt/Beta.app/Contents/Developer" \
    "$(resolve_release_developer_dir)" \
    "XCODE_BETA_PATH app bundle must resolve to Contents/Developer"

export XCODE_BETA_PATH="/Applications/Xcode-beta.app/"
assert_equal \
    "/Applications/Xcode-beta.app/Contents/Developer" \
    "$(resolve_release_developer_dir)" \
    "XCODE_BETA_PATH app bundle must ignore a trailing slash"

export XCODE_BETA_PATH="/opt/Beta.app/Contents/Developer"
assert_equal \
    "/opt/Beta.app/Contents/Developer" \
    "$(resolve_release_developer_dir)" \
    "XCODE_BETA_PATH may point directly to Contents/Developer"

release_xcode_version_matches $'Xcode 27.0\nBuild version 27A266a' ||
    fail "the required Xcode release must be accepted"

if release_xcode_version_matches $'Xcode 27.0\nBuild version 27A0000'; then
    fail "an unexpected Xcode build must be rejected"
fi

for rejected in $'Xcode 26.6\nBuild version 17F113' $'Xcode 27.0\nBuild version 27A5228h'; do
    if release_xcode_version_matches "${rejected}"; then
        fail "an older toolchain must be rejected"
    fi
done

echo "Release toolchain tests passed"
