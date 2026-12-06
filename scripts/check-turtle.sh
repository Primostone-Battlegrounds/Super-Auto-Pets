#!/bin/sh
set -eu

case "$#:${1-}" in
    0:) mode=full; seeds=64 ;;
    1:--fast) mode=fast; seeds=16 ;;
    *) printf 'Usage: sh scripts/check-turtle.sh [--fast]\n' >&2; exit 2 ;;
esac

cd "$(dirname "$0")/.."
export LC_ALL=C

sh scripts/check-frozen-design.sh

node - src/autopets/turtle src/autopets/art_turtle*.lua src/autopets/juice.lua src/autopets/audio_catalog.lua <<'NODE'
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

lua54=${LUA:-lua5.4}
lua53=${LUA53:-lua5.3}
"$lua54" -E -e 'assert(_VERSION == "Lua 5.4")'
"$lua53" -E -e 'assert(_VERSION == "Lua 5.3")'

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
for runtime in "$lua54" "$lua53"; do
    printf '%s Turtle suites (%s)\n' "$runtime" "$mode"
    for suite do
        run "$runtime" -E "$suite"
    done
    run "$runtime" -E tests/native/juice-runtime.lua
    run node tests/native/run-turtle-runtime.mjs "$runtime"
done
run node --test tests/native/game-lobby.test.mjs tests/native/art-bible-layout.test.mjs

audit_dir=$(mktemp -d)
trap 'rm -f "$audit_dir/lua54" "$audit_dir/lua53"; rmdir "$audit_dir"' 0
trap 'exit 1' HUP INT TERM
if "$lua54" -E scripts/play-turtle.lua --audit "$seeds" --canonical > "$audit_dir/lua54" &&
    "$lua53" -E scripts/play-turtle.lua --audit "$seeds" --canonical > "$audit_dir/lua53" &&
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
