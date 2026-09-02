#!/bin/bash

local_ai_fixture_markers() {
    printf '%s\n' \
        '--ui-test-local-ai-activity-fixture' \
        '--ui-test-local-ai-activity-state' \
        '11111111-1111-4111-8111-111111111111' \
        '22222222-2222-4222-8222-222222222222' \
        'Summarizing · On device · Active' \
        'Extracting · On device · Completed 12 minutes ago'
}

verify_no_local_ai_fixture_markers() {
    local artifact="$1"
    local marker

    while IFS= read -r marker; do
        if LC_ALL=C /usr/bin/grep -aFq -- "${marker}" "${artifact}"; then
            echo "error: local AI UI-test fixture marker found in release artifact: ${marker}" >&2
            return 1
        fi
    done < <(local_ai_fixture_markers)
}
