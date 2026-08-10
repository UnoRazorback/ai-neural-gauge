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

publish_release_zip() (
    set -euo pipefail

    [[ $# -eq 4 ]] || {
        echo "error: publish_release_zip requires app, artifact version, ZIP, and checksum paths" >&2
        return 1
    }

    local source_app="$1"
    local artifact_version="$2"
    local zip_path="$3"
    local checksum_path="$4"
    local expected_zip_name="AI-Neural-Gauge-${artifact_version}.zip"
    local package_root=""
    local package_dir=""
    local package_app=""
    local package_zip=""
    local temporary_zip=""
    local published=0

    [[ -d "${source_app}" ]] || {
        echo "error: release app not found: ${source_app}" >&2
        return 1
    }
    [[ "$(basename "${source_app}")" == "AI Neural Gauge.app" ]] || {
        echo "error: unexpected release app name: ${source_app}" >&2
        return 1
    }
    [[ "${artifact_version}" =~ ^[0-9A-Za-z.-]+$ ]] || {
        echo "error: invalid artifact version: ${artifact_version}" >&2
        return 1
    }
    [[ "$(basename "${zip_path}")" == "${expected_zip_name}" ]] || {
        echo "error: unexpected release ZIP name: ${zip_path}" >&2
        return 1
    }
    [[ "${checksum_path}" == "${zip_path}.sha256" ]] || {
        echo "error: checksum path must be the release ZIP path plus .sha256" >&2
        return 1
    }

    package_root="$(mktemp -d "/tmp/ai-neural-gauge-package.XXXXXX")"
    package_dir="${package_root}/AI-Neural-Gauge-${artifact_version}"
    package_app="${package_dir}/AI Neural Gauge.app"
    package_zip="${package_root}/${expected_zip_name}"

    # Invoked indirectly by the EXIT trap below.
    # shellcheck disable=SC2329
    cleanup_release_package() {
        [[ -z "${temporary_zip}" ]] || rm -f "${temporary_zip}"
        case "${package_root}" in
            /tmp/ai-neural-gauge-package.*)
                rm -rf "${package_root}"
                ;;
            *)
                echo "warning: refusing to clean unexpected package path: ${package_root}" >&2
                ;;
        esac
        if [[ "${published}" -ne 1 ]]; then
            rm -f "${zip_path}"
            remove_release_checksum "${checksum_path}"
        fi
    }
    trap cleanup_release_package EXIT
    trap 'exit 1' HUP INT TERM

    mkdir -p "${package_dir}" "$(dirname "${zip_path}")"
    /usr/bin/ditto "${source_app}" "${package_app}"
    (
        cd "${package_root}"
        /usr/bin/zip -qry -X "${package_zip}" "$(basename "${package_dir}")"
    )

    temporary_zip="$(mktemp "$(dirname "${zip_path}")/.${expected_zip_name}.tmp.XXXXXX")"
    /usr/bin/ditto "${package_zip}" "${temporary_zip}"
    /bin/mv -f "${temporary_zip}" "${zip_path}"
    temporary_zip=""
    write_release_checksum "${zip_path}" "${checksum_path}"
    published=1
)
