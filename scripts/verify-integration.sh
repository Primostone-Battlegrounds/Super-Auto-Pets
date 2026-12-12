#!/bin/sh
set -eu

cd "$(git rev-parse --show-toplevel)"

target_ref=
for candidate in refs/remotes/origin/develop refs/heads/develop refs/remotes/origin/main refs/heads/main; do
    if git rev-parse --verify --quiet "${candidate}^{commit}" >/dev/null 2>&1; then
        target_ref=$candidate
        break
    fi
done

if [ -z "$target_ref" ]; then
    printf 'HARNESS_ERROR: cannot resolve trusted target ref\n' >&2
    exit 1
fi

trusted_base=$(git merge-base "$target_ref" HEAD)
printf 'HARNESS_INTEGRATION_BASE=%s target=%s head=%s\n' "$trusted_base" "$target_ref" "$(git rev-parse HEAD)"

if git cat-file -e "$trusted_base:scripts/check-harness.mjs" 2>/dev/null; then
    harness_script=$(git show "$trusted_base:scripts/check-harness.mjs")
    [ -n "$harness_script" ] || { printf 'HARNESS_ERROR: empty baseline check-harness.mjs\n' >&2; exit 1; }
    printf '%s\n' "$harness_script" | node --input-type=module - integrate "$trusted_base" "$@"
else
    printf 'HARNESS_BOOTSTRAP_NOTICE: scripts/check-harness.mjs absent at %s; running candidate copy for initial migration\n' "$trusted_base" >&2
    node scripts/check-harness.mjs integrate "$trusted_base" "$@"
fi

if git cat-file -e "$trusted_base:scripts/check-frozen-design.sh" 2>/dev/null; then
    frozen_script=$(git show "$trusted_base:scripts/check-frozen-design.sh")
    [ -n "$frozen_script" ] || { printf 'HARNESS_ERROR: empty baseline check-frozen-design.sh\n' >&2; exit 1; }
    sh -c "$frozen_script" scripts/check-frozen-design.sh
else
    sh scripts/check-frozen-design.sh
fi
