#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
test -z "$(git status --porcelain --untracked-files=all)"
exec sh scripts/check.sh "$@"
