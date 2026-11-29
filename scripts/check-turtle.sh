#!/bin/sh
set -eu

case "$#:${1-}" in
    0:) mode=full; seeds=64 ;;
    1:--fast) mode=fast; seeds=16 ;;
    *) printf 'Usage: sh scripts/check-turtle.sh [--fast]\n' >&2; exit 2 ;;
esac

cd "$(dirname "$0")/.."
export LC_ALL=C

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

node - src/autopets/turtle src/autopets/art_turtle*.lua src/autopets/juice.lua <<'NODE'
const fs = require('node:fs');
const path = require('node:path');

function luaFiles(target) {
    if (!fs.statSync(target).isDirectory()) return [target];
    return fs.readdirSync(target, { withFileTypes: true })
        .filter(entry => entry.isDirectory() || entry.name.endsWith('.lua'))
        .flatMap(entry => luaFiles(path.join(target, entry.name)));
}

// Tokenize Lua comments and strings together so commented code is ignored.
const tokens = /--(?:\[(=*)\[[\s\S]*?\]\1\]|[^\r\n]*)|\[(=*)\[([\s\S]*?)\]\2\]|"((?:\\[\s\S]|[^"\\])*)"|'((?:\\[\s\S]|[^'\\])*)'|[A-Za-z_]\w*|[^\s]/g;
const globals = new Set(['platform', 'game', 'Enum', 'io', 'IO', 'dofile', 'loadfile', 'print']);
const members = new Map([
    ['string', new Set(['pack', 'unpack', 'packsize'])],
    ['os', new Set(['execute', 'remove', 'rename', 'tmpname'])],
    ['package', new Set(['loadlib'])],
    ['_G', globals],
    ['_ENV', globals],
]);

for (const file of process.argv.slice(2).flatMap(luaFiles)) {
    const source = fs.readFileSync(file, 'utf8');
    const code = [...source.matchAll(tokens)].filter(match => !match[0].startsWith('--'));
    for (const [index, match] of code.entries()) {
        const [token, , , long, double, single] = match;
        const literal = long ?? double ?? single;
        const before = code[index - 1]?.[0];
        const requires = before === 'require' || (before === '(' && code[index - 2]?.[0] === 'require');
        const separator = code[index + 1]?.[0];
        const property = code[index + 2];
        const member = separator === '[' ? property?.[3] ?? property?.[4] ?? property?.[5]
            : separator === '.' || separator === ':' ? property?.[0] : undefined;
        if ((literal === undefined && globals.has(token)) ||
            (requires && literal !== undefined && globals.has(literal.split(/[./\\]/, 1)[0])) ||
            /(?:^|[.\/\\])platform(?:[.\/\\]|$)/.test(literal ?? '') ||
            members.get(token)?.has(member)) {
            const line = source.slice(0, match.index).split('\n').length;
            console.error(`${file}:${line}: forbidden Turtle dependency ${member ? token + '.' + member : token}`);
            process.exitCode = 1;
        }
    }
}
NODE
printf 'Turtle source dependency check passed\n'

lua5.4 -e 'assert(_VERSION == "Lua 5.4")'
lua5.3 -e 'assert(_VERSION == "Lua 5.3")'

failed=0
run() {
    if "$@"; then
        return
    fi
    printf 'FAILED: %s\n' "$*" >&2
    failed=1
}

set -- tests/turtle/*.lua
[ -f "$1" ] || { printf 'No Turtle suites found\n' >&2; exit 1; }
for runtime in lua5.4 lua5.3; do
    printf '%s Turtle suites (%s)\n' "$runtime" "$mode"
    for suite do
        case "$mode:$suite" in
            fast:tests/turtle/test_combo_fuzz.lua|fast:tests/turtle/test_parity_edges.lua)
                printf 'Skipped in --fast: %s\n' "$suite"
                continue ;;
        esac
        run "$runtime" "$suite"
    done
done
run lua5.4 tests/native/juice-runtime.lua
run node --test tests/design-contract.test.mjs tests/product-release.test.mjs \
    tests/native/game-lobby.test.mjs tests/native/art-bible-layout.test.mjs

audit_dir=$(mktemp -d)
trap 'rm -f "$audit_dir/lua54" "$audit_dir/lua53"; rmdir "$audit_dir"' 0
trap 'exit 1' HUP INT TERM
if lua5.4 scripts/play-turtle.lua --audit "$seeds" --canonical > "$audit_dir/lua54" &&
    lua5.3 scripts/play-turtle.lua --audit "$seeds" --canonical > "$audit_dir/lua53" &&
    [ -s "$audit_dir/lua54" ] &&
    cmp "$audit_dir/lua54" "$audit_dir/lua53"; then
    printf 'Turtle audit: %s seeds, canonical state byte-identical on Lua 5.4 and 5.3\n' "$seeds"
else
    printf 'Turtle canonical audit failed\n' >&2
    failed=1
fi

if [ "$failed" -eq 0 ]; then
    printf 'SAP_TURTLE_RESULT=passed\n'
fi
exit "$failed"
