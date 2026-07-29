#!/bin/bash

resolve_release_developer_dir() {
    if [[ -n "${DEVELOPER_DIR:-}" ]]; then
        printf '%s\n' "${DEVELOPER_DIR}"
        return
    fi

    if [[ -n "${XCODE_BETA_PATH:-}" ]]; then
        local xcode_beta_path="${XCODE_BETA_PATH}"
        while [[ "${xcode_beta_path}" == */ && "${xcode_beta_path}" != "/" ]]; do
            xcode_beta_path="${xcode_beta_path%/}"
        done

        case "${xcode_beta_path}" in
            */Contents/Developer)
                printf '%s\n' "${xcode_beta_path}"
                ;;
            *.app)
                printf '%s/Contents/Developer\n' "${xcode_beta_path}"
                ;;
            *)
                printf '%s\n' "${xcode_beta_path}"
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
