#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

# Git tree from the approved v2.0.0 review (758a189), usable in shallow checkouts.
frozen_path=docs/design/revisions/v2.0.0
frozen_tree=9e2ebb35266bfbd481129569fabbbcdef18cecd5
if ! actual_tree=$(git rev-parse "HEAD:$frozen_path") ||
    [ "$actual_tree" != "$frozen_tree" ] ||
    ! git diff --no-ext-diff --quiet --cached HEAD -- "$frozen_path" ||
    ! git diff --no-ext-diff --quiet -- "$frozen_path" ||
    ! extra_files=$(git ls-files --others -- "$frozen_path") ||
    [ -n "$extra_files" ]; then
    printf 'Frozen design changed: %s\n' "$frozen_path" >&2
    exit 1
fi
printf 'Frozen v2.0.0 design tree verified\n'
