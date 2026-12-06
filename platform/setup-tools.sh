#!/bin/sh
set -eu

checkout=${1:?Usage: sh platform/setup-tools.sh <new MCP checkout directory>}
revision=67772f2dc0150afc0925442c796beea9a9f89b87
test ! -e "$checkout"

git init -q "$checkout"
git -C "$checkout" remote add origin https://github.com/FurinyaWorks/genshin-miliastra-mcp.git
git -C "$checkout" fetch --depth=1 origin "$revision"
git -C "$checkout" checkout -q --detach FETCH_HEAD
test "$(git -C "$checkout" rev-parse HEAD)" = "$revision"

# Keep pinned tarball integrity hashes from npm-shrinkwrap.json (which includes luaparse)
# while rewriting npmmirror URLs to the public npm registry and syncing package-lock.json.
node - "$checkout/npm-shrinkwrap.json" "$checkout/package-lock.json" <<'JS'
const fs = require("node:fs");
const [shrinkwrap, pkgLock] = process.argv.slice(2);
const contents = fs.readFileSync(shrinkwrap, "utf8")
  .replaceAll("https://registry.npmmirror.com/", "https://registry.npmjs.org/");
fs.writeFileSync(shrinkwrap, contents);
if (fs.existsSync(pkgLock)) {
  fs.writeFileSync(pkgLock, contents);
}
JS
npm --prefix "$checkout" ci --no-audit --no-fund
npm --prefix "$checkout" run build:core
