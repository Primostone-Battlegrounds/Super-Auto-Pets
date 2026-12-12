#!/bin/sh
set -eu

case "$#:${1-}" in
    0:) ;;
    1:--fast) ;;
    *) printf 'Usage: sh scripts/check.sh [--fast]\n' >&2; exit 2 ;;
esac

cd "$(dirname "$0")/.."

printf 'SAP_RULES_REVISION=%s\n' "$(git rev-parse HEAD)"
node scripts/check-harness.mjs check
backlog doctor
node --test tests/*.test.mjs

lua54=${LUA:-lua5.4}
lua53=${LUA53:-lua5.3}
"$lua54" -E -e 'assert(_VERSION == "Lua 5.4", "Lua 5.4 required")'
"$lua53" -E -e 'assert(_VERSION == "Lua 5.3", "Lua 5.3 required")'
for runtime in "$lua54" "$lua53"; do
    "$runtime" -v
    "$runtime" -E - scripts/*.lua <<'LUA'
for _, file in ipairs(arg) do
    assert(loadfile(file))
end
LUA
    for suite in tests/*.lua; do
        "$runtime" -E "$suite"
    done
done

if [ -d src/autopets/turtle ] || [ -f scripts/check-turtle.sh ]; then
    LUA="$lua54" LUA53="$lua53" sh scripts/check-turtle.sh "$@"
fi
printf 'SAP_RULES_RESULT=passed\n'
