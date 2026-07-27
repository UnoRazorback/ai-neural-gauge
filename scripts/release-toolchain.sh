#!/bin/bash

resolve_release_developer_dir() {
    if [[ -n "${DEVELOPER_DIR:-}" ]]; then
        printf '%s\n' "${DEVELOPER_DIR}"
        return
    fi

    if [[ -n "${XCODE_BETA_PATH:-}" ]]; then
        case "${XCODE_BETA_PATH}" in
            */Contents/Developer)
                printf '%s\n' "${XCODE_BETA_PATH}"
                ;;
            *.app)
                printf '%s/Contents/Developer\n' "${XCODE_BETA_PATH%/}"
                ;;
            *)
                printf '%s\n' "${XCODE_BETA_PATH}"
                ;;
        esac
        return
    fi

    /usr/bin/xcode-select -p
}

release_xcode_version_matches() {
    local version_output="$1"
    grep -Fqx "Xcode 27.0" <<<"${version_output}" &&
        grep -Fqx "Build version 27A5228h" <<<"${version_output}"
}

configure_release_developer_dir() {
    DEVELOPER_DIR="$(resolve_release_developer_dir)"
    export DEVELOPER_DIR
}
