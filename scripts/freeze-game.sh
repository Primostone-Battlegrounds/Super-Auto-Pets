#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 ]]; then
  echo 'Usage: bash scripts/freeze-game.sh <verified package directory>' >&2
  exit 2
fi
package=$(cd -- "$1" && pwd)
cd "$(dirname "$0")/.."
repo=Primostone-Battlegrounds/Super-Auto-Pets

staging=$(mktemp -d)
trap 'rm -rf -- "$staging"' EXIT
cp -- "$package/super-auto-pets.gil" "$package/BUILD.json" "$staging/"
(cd "$package" && sha256sum --strict -c SHA256SUMS)
node scripts/acceptance-gate.mjs "$package" --require-go
cmp -- "$package/super-auto-pets.gil" "$staging/super-auto-pets.gil"
cmp -- "$package/BUILD.json" "$staging/BUILD.json"

read -r source build_id digest filename version < <(node -e '
  const b = require(process.argv[1]);
  console.log(b.sourceRevision, b.buildId, b.sha256, b.deliveryFilename, b.gameVersion);
' "$staging/BUILD.json")
tag="v$version"
mv -- "$staging/super-auto-pets.gil" "$staging/$filename"
printf '%s  %s\n' "$digest" "$staging/$filename" | sha256sum --strict -c

verify_tag() {
  local refs actual
  refs=$(git ls-remote "https://github.com/$repo.git" "refs/tags/$tag" "refs/tags/$tag^{}")
  actual=$(awk 'END { print $1 }' <<< "$refs")
  if [[ -n "$actual" && "$actual" != "$source" ]]; then
    echo "$tag points to $actual, expected $source" >&2
    return 1
  fi
}
verify_tag

release_info() {
  gh release view "$tag" --repo "$repo" --json isDraft,targetCommitish,assets,url
}
state="$staging/release.json"
if ! release_info > "$state" 2> "$staging/view-error"; then
  if [[ $(cat "$staging/view-error") != 'release not found' ]]; then
    cat "$staging/view-error" >&2
    exit 1
  fi
  printf 'Source SHA `%s`\n\nBuild `%s`\n\nGIL SHA-256 `%s`\n' "$source" "$build_id" "$digest" > "$staging/notes"
  gh release create "$tag" --repo "$repo" --draft --target "$source" --title "$tag" --notes-file "$staging/notes"
  release_info > "$state"
fi

verify_draft() {
  node -e '
    const assert = require("node:assert/strict");
    const r = require(process.argv[1]);
    assert.equal(r.isDraft, true, "Freeze only accepts a draft Release");
    assert.equal(r.targetCommitish, process.argv[2], "Draft targets another source");
    assert.ok(r.assets.every(a => !a.name.endsWith(".gil") || a.name === process.argv[3]),
      "Draft already contains a different GIL");
  ' "$state" "$source" "$filename"
}
verify_draft

read_back() {
  gh release download "$tag" --repo "$repo" --pattern "$1" --output "$staging/download"
  cmp -- "$staging/$1" "$staging/download"
  rm -- "$staging/download"
}
has_asset() {
  node -e 'process.exit(require(process.argv[1]).assets.some(a => a.name === process.argv[2]) ? 0 : 1)' "$state" "$1"
}
for asset in BUILD.json "$filename"; do
  if has_asset "$asset"; then
    read_back "$asset"
  fi
done
for asset in BUILD.json "$filename"; do
  if ! has_asset "$asset"; then
    gh release upload "$tag" --repo "$repo" "$staging/$asset"
    read_back "$asset"
  fi
done
verify_tag
release_info > "$state"
verify_draft
node -p 'require(process.argv[1]).url' "$state"
