#!/bin/bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
source "${SCRIPT_DIR}/release-activity.sh"
TEST_DIR="$(mktemp -d /tmp/gauge-activity-config.XXXXXX)"
trap 'rm -rf "$TEST_DIR"' EXIT
info="$TEST_DIR/Info.plist"
entitlements="$TEST_DIR/App.entitlements"
reset_fixture() {
    cp "$ROOT_DIR/AI Neural Gauge/Resources/Info.plist" "$info"
    cp "$ROOT_DIR/AI Neural Gauge/Resources/AI-Neural-Gauge.entitlements" "$entitlements"
}
reject_fixture() {
    if verify_release_activity_configuration "$info" "$entitlements"; then
        echo "FAILED: accepted $1" >&2
        exit 1
    fi
}
reset_fixture
verify_release_activity_configuration "$info" "$entitlements"
/usr/libexec/PlistBuddy -c 'Set :LocalAIActivityAppGroupIdentifier wrong.group' "$info"
reject_fixture 'wrong Info group'
reset_fixture
/usr/libexec/PlistBuddy -c 'Set :LocalAIActivityWakeNotificationName wrong.wake' "$info"
reject_fixture 'wrong wake name'
reset_fixture
/usr/libexec/PlistBuddy -c 'Set :LocalAIActivityEnabled false' "$info"
reject_fixture 'disabled production activity'
reset_fixture
/usr/libexec/PlistBuddy -c 'Delete :com.apple.security.application-groups' "$entitlements"
reject_fixture 'missing signed entitlement'
reset_fixture
/usr/libexec/PlistBuddy -c 'Set :com.apple.security.application-groups:0 wrong.group' "$entitlements"
reject_fixture 'wrong signed group'
reset_fixture
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.application-groups:1 string extra.group' "$entitlements"
reject_fixture 'extra signed group'
reset_fixture
/usr/libexec/PlistBuddy -c 'Add :com.apple.security.get-task-allow bool true' "$entitlements"
reject_fixture 'debug entitlement in release'
echo 'Release activity configuration tests passed (1 positive, 7 negative)'
