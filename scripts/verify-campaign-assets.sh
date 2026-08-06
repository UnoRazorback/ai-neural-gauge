#!/usr/bin/env bash
set -euo pipefail

assets_dir="docs/campaign/2026-08-tester-campaign/assets"

check_asset() {
  local filename="$1"
  local expected_width="$2"
  local expected_height="$3"
  local path="$assets_dir/$filename"

  test -s "$path"

  local dimensions
  dimensions="$(sips -g pixelWidth -g pixelHeight "$path")"
  local actual_width actual_height
  actual_width="$(awk '/pixelWidth:/ { print $2 }' <<<"$dimensions")"
  actual_height="$(awk '/pixelHeight:/ { print $2 }' <<<"$dimensions")"

  if [[ "$actual_width" != "$expected_width" || "$actual_height" != "$expected_height" ]]; then
    echo "Dimension mismatch for $filename: expected ${expected_width}x${expected_height}, got ${actual_width}x${actual_height}" >&2
    exit 1
  fi

  echo "Verified $filename (${actual_width}x${actual_height})"
}

check_asset "live-evidence-1600x900.png" 1600 900
check_asset "native-mac-carousel-1080x1350.png" 1080 1350
check_asset "tool-challenge-1600x900.png" 1600 900
check_asset "tester-card-1080x1350.png" 1080 1350
check_asset "progress-1080x1350.png" 1080 1350
check_asset "story-1080x1920.png" 1080 1920
