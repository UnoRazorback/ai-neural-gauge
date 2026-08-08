#!/bin/bash

remove_release_checksum() {
    [[ $# -eq 1 ]] || {
        echo "error: remove_release_checksum requires a checksum path" >&2
        return 1
    }
    rm -f "$1"
}

write_release_checksum() (
    set -euo pipefail

    [[ $# -eq 2 ]] || {
        echo "error: write_release_checksum requires ZIP and checksum paths" >&2
        return 1
    }

    local zip_path="$1"
    local checksum_path="$2"
    local shasum_bin="${AI_GAUGE_SHASUM_BIN:-/usr/bin/shasum}"
    local zip_dir
    local zip_name
    local checksum_dir
    local checksum_name
    local temporary_checksum=""

    remove_release_checksum "${checksum_path}"
    [[ -f "${zip_path}" ]] || {
        echo "error: release ZIP not found: ${zip_path}" >&2
        return 1
    }
    [[ -x "${shasum_bin}" ]] || {
        echo "error: shasum tool is not executable: ${shasum_bin}" >&2
        return 1
    }

    zip_dir="$(cd "$(dirname "${zip_path}")" && pwd)"
    zip_name="$(basename "${zip_path}")"
    checksum_dir="$(cd "$(dirname "${checksum_path}")" && pwd)"
    checksum_name="$(basename "${checksum_path}")"
    temporary_checksum="$(mktemp "${checksum_dir}/.${checksum_name}.tmp.XXXXXX")"

    trap '[[ -z "${temporary_checksum}" ]] || rm -f "${temporary_checksum}"; exit 1' HUP INT TERM
    trap '[[ -z "${temporary_checksum}" ]] || rm -f "${temporary_checksum}"' EXIT

    (
        cd "${zip_dir}"
        "${shasum_bin}" -a 256 "${zip_name}"
    ) > "${temporary_checksum}"
    (
        cd "${zip_dir}"
        "${shasum_bin}" -a 256 -c "${temporary_checksum}" >/dev/null
    )

    /bin/mv -f "${temporary_checksum}" "${checksum_path}"
    temporary_checksum=""

    if ! (
        cd "${zip_dir}"
        "${shasum_bin}" -a 256 -c "${checksum_path}" >/dev/null
    ); then
        remove_release_checksum "${checksum_path}"
        echo "error: published release checksum did not verify: ${checksum_path}" >&2
        return 1
    fi
)
