#!/usr/bin/env bash
set -euo pipefail

base=$1
head=$2
force=${3:-}
tier=docs
legacy=false
delivery=false

changes=$(mktemp)
trap 'rm -f "$changes"' EXIT

# Use the full merge-base diff. Keep both paths of renames and preserve unusual filenames.
if [[ -z "$base" ]]; then
  tier=full
  legacy=true
elif ! ancestor=$(git merge-base --all "$base" "$head") ||
     [[ ! "$ancestor" =~ ^[0-9a-f]{40}$ ]] ||
     ! git diff --raw --no-ext-diff --no-renames -z "$ancestor" "$head" > "$changes"; then
  printf 'Could not determine PR changes; running all checks.\n' >&2
  tier=full
  legacy=true
  delivery=true
else
  while IFS= read -r -d '' change && IFS= read -r -d '' file; do
    case "$file" in
      .github/workflows/game-delivery.yml|.github/actions/game-transfer/*|scripts/verify-delivery.mjs|scripts/simulator-verify.mjs|platform/product-release.json|scripts/product-release.mjs)
        delivery=true ;;
    esac

    case "$change" in
      ':100644 100644 '*|':100755 100755 '*|':000000 100644 '*|':000000 100755 '*|':100644 000000 '*|':100755 000000 '*) ;;
      *)
        tier=full
        legacy=true
        continue ;;
    esac

    case "$file" in
      docs/design/README.md)
        ;;
      docs/design/*|docs/specs/*|tests/art.lua)
        tier=full
        legacy=true ;;
      AGENTS.md|README.md|docs/*.md|backlog/tasks/*.md|backlog/completed/*.md)
        ;;
      scripts/play.lua|scripts/play-turtle.lua|scripts/audit-balance.lua|scripts/audit-room.lua|scripts/audit-turtle-balance.lua|tests/turtle/*.lua)
        if [[ "$change" == *' D' ]]; then
          tier=full
          legacy=true
        elif [[ "$tier" == docs ]]; then
          tier=fast
        fi ;;
      src/autopets/turtle/*)
        tier=full ;;
      *)
        if [[ "$file" =~ ^tests/[^/]+\.lua$ && "$change" != *' D' ]]; then
          if [[ "$tier" == docs ]]; then
            tier=fast
          fi
        else
          tier=full
          legacy=true
        fi ;;
    esac
  done < "$changes"
fi

if [[ "$force" == --force-full ]]; then
  tier=full
  legacy=true
fi

printf 'tier=%s\nlegacy=%s\ndelivery=%s\n' "$tier" "$legacy" "$delivery"
