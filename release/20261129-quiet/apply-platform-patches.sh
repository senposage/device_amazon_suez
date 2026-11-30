#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
top=$(cd "$here/../../../../.." && pwd)
pending_projects=()
pending_patches=()
while IFS=$'\t' read -r project base patch; do
    [[ -z "$project" || "$project" == \#* ]] && continue
    directory="$top/$project"
    test "$(git -C "$directory" rev-parse HEAD)" = "$base" || {
        printf 'Unexpected base in %s (need %s)\n' "$project" "$base" >&2
        exit 1
    }
    path="$here/platform/$patch"
    if git -C "$directory" apply --reverse --check "$path" 2>/dev/null; then
        printf 'Already applied %s\n' "$project"
        continue
    fi
    git -C "$directory" apply --check "$path"
    pending_projects+=("$directory")
    pending_patches+=("$path")
done < "$here/platform/bases.tsv"
for i in "${!pending_projects[@]}"; do
    git -C "${pending_projects[$i]}" apply "${pending_patches[$i]}"
    printf 'Applied %s\n' "${pending_patches[$i]##*/}"
done
