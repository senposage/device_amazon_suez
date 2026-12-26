#!/usr/bin/env bash
# Apply the two PR platform patches to the source checkout; safe to rerun.
set -euo pipefail
top=$(cd "$(dirname "$0")/../../../.." && pwd)
device="$top/device/amazon/suez"
projects=(packages/apps/Camera2 system/core)
patches=(camera2-photomodule.patch suez-reboot-recovery.patch)
pending=()
for i in "${!projects[@]}"; do
    dir="$top/${projects[$i]}"
    patch="$device/patches/suez-pr1/${patches[$i]}"
    if git -C "$dir" apply --reverse --check "$patch" 2>/dev/null; then
        printf 'Already applied: %s\n' "${projects[$i]}"
    else
        git -C "$dir" apply --check "$patch"
        pending+=("$i")
    fi
done
for i in "${pending[@]}"; do
    git -C "$top/${projects[$i]}" apply "$device/patches/suez-pr1/${patches[$i]}"
    printf 'Applied: %s\n' "${projects[$i]}"
done
