#!/usr/bin/env python3
"""Compact JSON -> Lua emitter for Super Auto Pets v5/v6 native portraits.

Reads fitted portrait JSON files (e.g. `art_work/golden_v5/<id>.json`, canvas 100,
float coordinates, verified 17-primitive allowlist + optional STH 3D rx/ry) and emits
ultra-compact Lua helper calls (`C, R, T, RT, RR, Cap, H, Chev, TR, G, Gm, HD, Arc`,
plus `S4, S5, Ring, D`) wrapped in `P({...})` (`palette.v5.portrait`), validated by
`src/autopets/art_palette.lua` (`canvas = 100`, `v5 = true`, `no_auto_rim = true`).

All 68 animals at 44L fit comfortably inside `turtle_art_pkg <= 250 KB`
(well under the 320 KB redline and 400 KB MCP schema hard limit).

Usage:
  python3 scripts/emit-v5-lua.py art_work/golden_v5/beaver.json
  python3 scripts/emit-v5-lua.py --patch-file src/autopets/art_turtle_t1_t3.lua \\
      art_work/golden_v5/beaver.json art_work/golden_v5/otter.json
  python3 scripts/emit-v5-lua.py --batch-dir art_work/golden_v5
"""

from __future__ import annotations

import argparse
import json
import math
import os
import re
import subprocess
import sys
from pathlib import Path

VERIFIED_PRIMITIVES = {
    100001, 100002, 100003, 100004, 100005, 100006,
    100103, 100157, 100181, 100182, 100186,
    106025, 106026, 106055, 106056, 106081, 106084,
}

BORDER_PRIMITIVES = {100182, 106025, 106026, 106055, 106056, 106081, 106084}

# Ordered list of (image_id, short_helper_name, palette.v5_field)
V5_HELPERS: list[tuple[int, str, str]] = [
    (100002, "C", "C"),
    (100001, "R", "R"),
    (100003, "T", "T"),
    (100004, "S4", "S4"),
    (100005, "S5", "S5"),
    (100006, "Ring", "Ring"),
    (100181, "RT", "RT"),
    (100182, "RR", "RR"),
    (100157, "Cap", "Cap"),
    (100186, "H", "H"),
    (100103, "Chev", "Chev"),
    (106025, "D", "D"),
    (106026, "TR", "TR"),
    (106055, "G", "G"),
    (106056, "Gm", "Gm"),
    (106081, "HD", "HD"),
    (106084, "Arc", "Arc"),
]

IMG_TO_HELPER: dict[int, str] = {img: name for img, name, _ in V5_HELPERS}

# Legacy v4 palette locals preserved only when still referenced by unmigrated pets
LEGACY_LOCALS: list[tuple[str, str]] = [
    ("E", "palette.E"),
    ("portrait", "palette.portrait"),
    ("ink", "palette.ink"),
    ("light", "palette.highlight"),
    ("glint", "palette.highlight"),
    ("warm", "palette.warm"),
    ("rim", "palette.sticker_rim"),
    ("blush", "palette.blush"),
]

PORTRAIT_DEF_RE = re.compile(
    r"^    ([A-Za-z_]\w*) = (?:portrait(?:_v5)?|P)\s*\(?\{",
    flags=re.MULTILINE,
)


def fmt_num(v: float) -> str:
    f = float(v)
    if not math.isfinite(f):
        raise ValueError(f"Non-finite number: {v}")
    r = round(f, 2)
    if abs(r) < 1e-9:
        return "0"
    if abs(r - round(r)) < 1e-9:
        return str(int(round(r)))
    return f"{r:.2f}".rstrip("0").rstrip(".")


def emit_layer_lua(layer: dict) -> str:
    img = int(layer["image"])
    if img not in VERIFIED_PRIMITIVES:
        raise ValueError(f"Unverified primitive id: {img}")
    fn = IMG_TO_HELPER[img]
    x = float(layer["x"])
    y = float(layer["y"])
    w = float(layer["w"])
    h = float(layer["h"])
    r = max(0, min(255, int(round(float(layer["r"])))))
    g = max(0, min(255, int(round(float(layer["g"])))))
    b = max(0, min(255, int(round(float(layer["b"])))))
    hex_lit = f"0x{r:02X}{g:02X}{b:02X}"

    rz = float(layer.get("rz", 0.0) or 0.0)
    a_raw = layer.get("a", layer.get("alpha", 255))
    a = 255 if a_raw is None else max(0, min(255, int(round(float(a_raw)))))
    sx = float(layer.get("sx", 1.0) if layer.get("sx") is not None else 1.0)
    sy = float(layer.get("sy", 1.0) if layer.get("sy") is not None else 1.0)
    rx = float(layer.get("rx", 0.0) or 0.0)
    ry = float(layer.get("ry", 0.0) or 0.0)

    default_itype = "basic" if img in BORDER_PRIMITIVES else ""
    itype_raw = layer.get("image_type")
    itype_str = default_itype if itype_raw is None else str(itype_raw).strip().lower()
    if itype_str not in ("", "basic", "stretch"):
        raise ValueError(f"Invalid image_type: {itype_str!r}")
    non_def_itype = itype_str != default_itype

    args = [fmt_num(x), fmt_num(y), fmt_num(w), fmt_num(h), hex_lit]
    if abs(ry) >= 1e-6:
        it_arg = json.dumps(itype_str) if non_def_itype else "nil"
        args.extend([fmt_num(rz), str(a), fmt_num(sx), fmt_num(sy), it_arg, fmt_num(rx), fmt_num(ry)])
    elif abs(rx) >= 1e-6:
        it_arg = json.dumps(itype_str) if non_def_itype else "nil"
        args.extend([fmt_num(rz), str(a), fmt_num(sx), fmt_num(sy), it_arg, fmt_num(rx)])
    elif non_def_itype:
        args.extend([fmt_num(rz), str(a), fmt_num(sx), fmt_num(sy), json.dumps(itype_str)])
    elif abs(sx - 1.0) >= 1e-6 or abs(sy - 1.0) >= 1e-6:
        args.extend([fmt_num(rz), str(a), fmt_num(sx), fmt_num(sy)])
    elif a != 255:
        args.extend([fmt_num(rz), str(a)])
    elif abs(rz) >= 1e-6:
        args.append(fmt_num(rz))

    return f"{fn}(" + ",".join(args) + ")"


def _load_qa_gate():
    art_fit_dir = Path(__file__).resolve().parent / "art_fit"
    if str(art_fit_dir) not in sys.path:
        sys.path.insert(0, str(art_fit_dir))
    from qa_gate import load_manifest_if_exists, validate_export_gate
    return load_manifest_if_exists, validate_export_gate


def enforce_qa_gate(
    entries: list[tuple[Path, dict]],
    manifest_path: Path | None,
    allow_qa_fail: bool = False,
) -> None:
    """Hard export gate: refuse to emit/patch any portrait failing QA (unless explicit debug flag set)."""
    load_manifest_if_exists, validate_export_gate = _load_qa_gate()
    manifest = load_manifest_if_exists(manifest_path)
    failures: list[str] = []
    for jp, data in entries:
        ok, reasons = validate_export_gate(data, manifest=manifest)
        if not ok:
            aid = data.get("animal_id", jp.stem)
            failures.append(f"  - {aid} ({jp.name}): " + "; ".join(reasons))
    if failures:
        msg = "EXPORT BLOCKED BY ART QA GATE (qa_pass != true):\n" + "\n".join(failures)
        if allow_qa_fail:
            print(f"WARNING [--unsafe-allow-qa-fail]: bypassing QA gate!\n{msg}", file=sys.stderr)
            return
        raise RuntimeError(msg)


def emit_portrait_lua(data: dict, indent: str = "    ") -> str:
    animal_id = data["animal_id"]
    layers = data["layers"]
    canvas = float(data.get("coord_span", 100.0))
    metrics = data.get("metrics") or {}
    iou = metrics.get("silhouette_iou")
    wpsnr = metrics.get("weighted_psnr")
    fver = metrics.get("fitter_version")
    tag = str(fver) if fver else ("v6.3" if metrics.get("outline_t_u") is not None else "v5")
    meta_parts = [f"{tag} {len(layers)}L"]
    if iou is not None:
        meta_parts.append(f"IoU={iou:.3f}")
    if wpsnr is not None:
        meta_parts.append(f"wPSNR={wpsnr:.2f}")
    comment = " -- " + " ".join(meta_parts)

    inner_indent = indent + "    "
    lines = [f"{indent}{animal_id} = P({{{comment}"]
    encoded = [emit_layer_lua(l) for l in layers]
    # Pack 3 compact helper calls per line (minimal whitespace, clean diffability)
    for i in range(0, len(encoded), 3):
        chunk = ",".join(encoded[i : i + 3]) + ","
        lines.append(f"{inner_indent}{chunk}")
    if abs(canvas - 100.0) >= 1e-6:
        lines.append(f"{indent}}}, {{canvas={fmt_num(canvas)}}}),")
    else:
        lines.append(f"{indent}}}),")
    return "\n".join(lines)


def _strip_lua_comments(code: str) -> str:
    return re.sub(r"--[^\n]*", "", code)


def rebuild_header(source: str) -> str:
    """Rebuild top-of-file local bindings so ONLY actually-used helpers are declared (0 warnings)."""
    ret_match = re.search(r"^return \{", source, flags=re.MULTILINE)
    if not ret_match:
        raise RuntimeError("Could not find `return {` in target Lua file")

    preamble = source[: ret_match.start()]
    body = source[ret_match.start() :]
    clean_body = _strip_lua_comments(body)

    # Preserve leading comment lines before the first `local`
    lead_comments: list[str] = []
    for line in preamble.splitlines():
        if line.startswith("--"):
            lead_comments.append(line)
        elif line.strip() == "":
            continue
        else:
            break

    # Detect used identifiers in body (function calls `Name(` or word tokens for palette constants)
    used_calls = set(re.findall(r"\b([A-Za-z_]\w*)\s*(?:\(|\{)", clean_body))
    used_words = set(re.findall(r"\b([A-Za-z_]\w*)\b", clean_body))

    header_lines: list[str] = list(lead_comments)
    header_lines.append('local palette = require("autopets.art_palette")')

    used_v5 = [(name, field) for _, name, field in V5_HELPERS if name in used_calls]
    uses_P = "P" in used_calls
    uses_pv5 = "portrait_v5" in used_calls

    if used_v5 or uses_P or uses_pv5:
        header_lines.append("local v5 = palette.v5")
        v5_names: list[str] = []
        v5_exprs: list[str] = []
        if uses_P:
            v5_names.append("P")
            v5_exprs.append("v5.portrait")
        if uses_pv5:
            v5_names.append("portrait_v5")
            v5_exprs.append("v5.portrait")
        for name, field in used_v5:
            v5_names.append(name)
            v5_exprs.append(f"v5.{field}")
        # Split into readable chunks of <= 8 bindings per line
        for i in range(0, len(v5_names), 8):
            ns = ", ".join(v5_names[i : i + 8])
            es = ", ".join(v5_exprs[i : i + 8])
            header_lines.append(f"local {ns} = {es}")

    # Preserve legacy v4 locals only while unmigrated v4 portraits still reference them
    leg_names: list[str] = []
    leg_exprs: list[str] = []
    for name, expr in LEGACY_LOCALS:
        if name in ("E", "portrait"):
            if name in used_calls:
                leg_names.append(name)
                leg_exprs.append(expr)
        else:
            if name in used_words:
                leg_names.append(name)
                leg_exprs.append(expr)
    if leg_names:
        header_lines.append(f"local {', '.join(leg_names)} = {', '.join(leg_exprs)}")

    return "\n".join(header_lines) + "\n\n" + body


def discover_ids(lua_path: Path) -> set[str]:
    source = lua_path.read_text(encoding="utf-8")
    return set(PORTRAIT_DEF_RE.findall(source))


def patch_lua_file(lua_path: Path, json_entries: list[tuple[Path, dict]]) -> int:
    source = lua_path.read_text(encoding="utf-8")
    patched = 0

    for _, data in json_entries:
        animal_id = data["animal_id"]
        replacement = emit_portrait_lua(data, indent="    ")
        pattern = re.compile(
            rf"^    {re.escape(animal_id)} = (?:portrait(?:_v5)?|P)\s*\(?\{{\s*(?:--[^\n]*)?\n.*?^    \}}(?:,\s*\{{[^}}]*\}})?\)?,",
            flags=re.MULTILINE | re.DOTALL,
        )
        matches = list(pattern.finditer(source))
        if len(matches) != 1:
            raise RuntimeError(
                f"Expected exactly 1 definition of '{animal_id}' in {lua_path}, found {len(matches)}"
            )
        m = matches[0]
        source = source[: m.start()] + replacement + source[m.end() :]
        patched += 1
        print(f"Patched {animal_id} ({len(data['layers'])}L, {len(replacement.encode())} B) in {lua_path.name}")

    source = rebuild_header(source)
    lua_path.write_text(source, encoding="utf-8")
    return patched


def measure_art_pkg_bytes(repo_root: Path) -> tuple[int, str]:
    """Compute exact `turtle_art_pkg` byte size via platform/turtle-native.mjs (or exact file sum fallback)."""
    mcp_root = os.environ.get(
        "MILIASTRA_MCP_ROOT",
        os.environ.get("MILIASTRA_MCP_CHECKOUT", str(repo_root.parent / ".tools" / "mcp")),
    )
    js_probe = f"""
import {{ createRequire }} from 'node:module';
import path from 'node:path';
import {{ pathToFileURL }} from 'node:url';
const requireTool = createRequire(path.join({json.dumps(mcp_root)}, 'package.json'));
const parse = requireTool('luaparse').parse;
const {{ nativeTurtle }} = await import(pathToFileURL(path.join({json.dumps(str(repo_root))}, 'platform/turtle-native.mjs')));
const pkg = nativeTurtle(parse).libraryScripts.find(s => s.name === 'turtle_art_pkg');
console.log(Buffer.byteLength(pkg.source, 'utf8'));
"""
    try:
        proc = subprocess.run(
            ["node", "--input-type=module", "-e", js_probe],
            cwd=str(repo_root),
            capture_output=True,
            text=True,
            timeout=15,
            check=True,
        )
        exact_bytes = int(proc.stdout.strip().splitlines()[-1])
        return exact_bytes, "exact (nativeTurtle)"
    except Exception:
        art_files = [
            repo_root / "src/autopets/art_palette.lua",
            repo_root / "src/autopets/art_turtle_t1_t3.lua",
            repo_root / "src/autopets/art_turtle_t4_t6.lua",
            repo_root / "src/autopets/art_turtle_items.lua",
            repo_root / "src/autopets/art_turtle.lua",
            repo_root / "platform/turtle_portrait_renderer.lua",
        ]
        total = sum(p.stat().st_size for p in art_files if p.exists()) + 1800
        return total, "estimated (module sum + 1.8KB wrapper)"


def print_size_report(repo_root: Path) -> None:
    t13 = (repo_root / "src/autopets/art_turtle_t1_t3.lua").stat().st_size
    t46 = (repo_root / "src/autopets/art_turtle_t4_t6.lua").stat().st_size
    items = (repo_root / "src/autopets/art_turtle_items.lua").stat().st_size
    pkg_bytes, mode = measure_art_pkg_bytes(repo_root)
    pkg_kb = pkg_bytes / 1024.0
    print(
        f"\n[art_pkg size] t1_t3={t13:,} B | t4_t6={t46:,} B | items={items:,} B\n"
        f"[art_pkg size] turtle_art_pkg = {pkg_bytes:,} B ({pkg_kb:.2f} KB, {mode}) "
        f"[target <= 250 KB, redline 320 KB, MCP hard limit 400 KB]"
    )
    if pkg_bytes > 320 * 1024:
        print("WARNING: turtle_art_pkg exceeds 320 KB redline!", file=sys.stderr)


def run_batch_dir(
    batch_dir: Path,
    repo_root: Path,
    manifest_path: Path | None = None,
    allow_qa_fail: bool = False,
) -> int:
    t13_path = repo_root / "src/autopets/art_turtle_t1_t3.lua"
    t46_path = repo_root / "src/autopets/art_turtle_t4_t6.lua"
    t13_ids = discover_ids(t13_path)
    t46_ids = discover_ids(t46_path)

    overlap = t13_ids & t46_ids
    if overlap:
        raise RuntimeError(f"Duplicate IDs across t1_t3 and t4_t6: {sorted(overlap)}")

    t13_batch: list[tuple[Path, dict]] = []
    t46_batch: list[tuple[Path, dict]] = []
    skipped: list[str] = []

    for jp in sorted(batch_dir.glob("*.json")):
        try:
            data = json.loads(jp.read_text(encoding="utf-8"))
        except Exception as exc:
            print(f"Skipping unreadable JSON {jp.name}: {exc}", file=sys.stderr)
            continue
        if not isinstance(data, dict) or "animal_id" not in data or not isinstance(data.get("layers"), list):
            continue
        aid = str(data["animal_id"])
        if aid in t13_ids:
            t13_batch.append((jp, data))
        elif aid in t46_ids:
            t46_batch.append((jp, data))
        else:
            skipped.append(f"{jp.name} ({aid})")

    all_entries = t13_batch + t46_batch
    if not all_entries:
        print(f"No roster portrait JSONs found in {batch_dir}", file=sys.stderr)
        return 1

    # Hard QA Gate BEFORE mutating ANY Lua file!
    enforce_qa_gate(all_entries, manifest_path=manifest_path, allow_qa_fail=allow_qa_fail)

    n13 = patch_lua_file(t13_path, t13_batch) if t13_batch else 0
    n46 = patch_lua_file(t46_path, t46_batch) if t46_batch else 0
    print(
        f"\nBatch summary ({batch_dir}): patched {n13 + n46} portraits "
        f"({n13} in art_turtle_t1_t3.lua [37 slots: T1-T3 + 7 tokens], "
        f"{n46} in art_turtle_t4_t6.lua [31 slots: T4-T6 + sloth])"
    )
    if skipped:
        print(f"Skipped non-roster JSONs: {', '.join(skipped)}", file=sys.stderr)
    print_size_report(repo_root)
    return 0


def main() -> int:
    default_repo = Path(__file__).resolve().parent.parent
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("json_files", nargs="*", type=Path, help="Input v5/v7 portrait JSON files")
    parser.add_argument("--patch-file", type=Path, default=None, help="Target Lua art file to patch in place")
    parser.add_argument(
        "--batch-dir",
        type=Path,
        default=None,
        help="Directory of fitted portrait JSONs to route and patch across art_turtle_t1_t3.lua & art_turtle_t4_t6.lua",
    )
    parser.add_argument("--repo", type=Path, default=default_repo, help="Repository root path")
    parser.add_argument(
        "--manifest",
        type=Path,
        default=None,
        help="Optional asset_manifest.json path (defaults to <repo>/art_work/asset_manifest.json if present)",
    )
    parser.add_argument(
        "--unsafe-allow-qa-fail",
        action="store_true",
        help="DEBUG ONLY: bypass hard QA export gate (never use for production rollout)",
    )
    args = parser.parse_args()

    repo_root = args.repo.resolve()
    manifest_path = args.manifest if args.manifest is not None else (repo_root / "art_work" / "asset_manifest.json")

    try:
        if args.batch_dir is not None:
            if not args.batch_dir.is_dir():
                parser.error(f"--batch-dir is not a directory: {args.batch_dir}")
            return run_batch_dir(
                args.batch_dir,
                repo_root,
                manifest_path=manifest_path,
                allow_qa_fail=args.unsafe_allow_qa_fail,
            )

        if not args.json_files:
            parser.error("Provide json_files or --batch-dir <dir>")

        entries = [(jp, json.loads(jp.read_text(encoding="utf-8"))) for jp in args.json_files]
        enforce_qa_gate(entries, manifest_path=manifest_path, allow_qa_fail=args.unsafe_allow_qa_fail)

        if args.patch_file:
            patch_lua_file(args.patch_file, entries)
            print_size_report(repo_root)
        else:
            for _, data in entries:
                print(emit_portrait_lua(data))
        return 0
    except RuntimeError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
