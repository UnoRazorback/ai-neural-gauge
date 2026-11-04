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

readonly RELEASE_XCODE_VERSION="27.1"
readonly RELEASE_XCODE_BUILD="27A9275"

release_xcode_requirement() {
    printf 'Xcode %s build %s' "${RELEASE_XCODE_VERSION}" "${RELEASE_XCODE_BUILD}"
}

release_xcode_version_matches() {
    local version_output="$1"
    [[ "${version_output}" == "Xcode ${RELEASE_XCODE_VERSION}"$'\n'"Build version ${RELEASE_XCODE_BUILD}" ]]
}

configure_release_developer_dir() {
    DEVELOPER_DIR="$(resolve_release_developer_dir)"
    export DEVELOPER_DIR
}
