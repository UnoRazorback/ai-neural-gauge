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
production=$'Authority=Developer ID Application: John Scott Ray (DZ8B5454ZN)\nAuthority=Developer ID Certification Authority\nAuthority=Apple Root CA\nTeamIdentifier=DZ8B5454ZN'
adhoc=$'Signature=adhoc\nTeamIdentifier=not set'
verify_release_signer "$production"
verify_release_signer "$adhoc" true
reject_signer() {
    if verify_release_signer "$1" "${2:-false}"; then
        echo 'FAILED: accepted unauthorized production signer' >&2
        exit 1
    fi
}
reject_signer "$adhoc"
reject_signer "${production//DZ8B5454ZN/WRONGTEAM1}"
reject_signer "${production//DZ8B5454ZN/WRONGTEAM1}" true
reject_signer "${production//Developer ID Application/Apple Development}"
reject_signer $'Authority=Developer ID Application: Someone (DZ8B5454ZN)'
reject_signer "$production"$'\nSignature=adhoc'
echo 'Release signer tests passed (2 positive, 6 negative)'
