#!/bin/bash
# Shared macOS activity identity. No document or model metadata belongs here.
readonly RELEASE_ACTIVITY_GROUP="DZ8B5454ZN.com.rayconsulting.local-ai-activity"
readonly RELEASE_ACTIVITY_WAKE="com.rayconsulting.local-ai-activity.changed"

verify_release_activity_configuration() {
    local info="$1" entitlements="$2"
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :LocalAIActivityAppGroupIdentifier' "$info" 2>/dev/null)" == "$RELEASE_ACTIVITY_GROUP" ]] || return 1
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :LocalAIActivityWakeNotificationName' "$info" 2>/dev/null)" == "$RELEASE_ACTIVITY_WAKE" ]] || return 1
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :LocalAIActivityEnabled' "$info" 2>/dev/null)" == true ]] || return 1
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups:0' "$entitlements" 2>/dev/null)" == "$RELEASE_ACTIVITY_GROUP" ]] || return 1
    if /usr/libexec/PlistBuddy -c 'Print :com.apple.security.application-groups:1' "$entitlements" >/dev/null 2>&1; then
        return 1
    fi
    [[ "$(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.get-task-allow' "$entitlements" 2>/dev/null)" != true ]] || return 1
}
