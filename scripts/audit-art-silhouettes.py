"""Audit the live Turtle v3 Lua catalogs and write the Markdown evidence report."""

import argparse
from collections import Counter
from dataclasses import dataclass
from functools import lru_cache
from hashlib import sha256
from itertools import combinations
from math import comb
from pathlib import Path
import re
import runpy
from statistics import mean
import subprocess

from PIL import Image, ImageColor, __version__ as pillow_version


ROOT = Path(__file__).resolve().parents[1]
ATLAS = ROOT / "scripts/render-turtle-atlas.py"
BIBLE = ROOT / "docs/design/ART_BIBLE.md"
REPORT = ROOT / "docs/evidence/v3-art-silhouette-audit.md"
SIZES = (44, 66)
CATALOGS = {"pet": 61, "token": 7, "food": 27, "perk": 11}
LABELS = {"pet": "宠物", "token": "召唤物", "food": "食物", "perk": "装备"}
BACKGROUNDS = ("#BDE9A1", "#F9D08C")
INK = ImageColor.getrgb("#1E1512")
GLINT = ImageColor.getrgb("#FFF9E8")
WARM = ImageColor.getrgb("#FFE7C0")
ALPHA_CUTOFF = 128
CONTRAST_LIMIT = 3
NEAR_LIMIT = 0.18
VISIBLE_COLOR_MIN = 5
PALETTE_ROW = re.compile(
    r"^\|\s*`([a-z_]+)`(?:（稀有）)?\s*\|\s*"
    r"`(#[0-9A-Fa-f]{6})`\s*/\s*`(#[0-9A-Fa-f]{6})`\s*\|"
)


@dataclass
class Surface:
    minimum: float
    passing: int
    edge_pixels: int
    visible_colors: int


@dataclass
class Raster:
    mask: int
    histogram: dict
    bbox: tuple
    centroid_x: float
    foreground_pixels: int
    surfaces: list[Surface]
    dominant_pixels: dict


@dataclass
class Asset:
    key: str
    kind: str
    layers: list
    palette: tuple
    margin44: float
    rasters: dict[int, Raster]


@dataclass
class Direction:
    cues: str
    offsets: str
    # Minimum cue x displacement from the foreground centroid, per size.
    leads: tuple
    hidden_cues: tuple
    passed: bool


@dataclass
class Pair:
    left: str
    right: str
    distances: tuple
    colors: tuple


def read_palettes() -> dict:
    """Read the §3 table colors using the Lua catalog as part of the key."""
    sections = BIBLE.read_text(encoding="utf-8").split("## 3. ", 1)[1]
    sections = sections.split("\n## 4. ", 1)[0]
    palettes = {}
    kind = None
    for line in sections.splitlines():
        if line.startswith("### "):
            title = line[4:]
            if title.startswith("常规宠物"):
                kind = "pet"
            elif title == "七种召唤":
                kind = "token"
            elif title in ("十八种常规食物", "九种生成食物"):
                kind = "food"
            elif title == "十一种装备与状态徽记":
                kind = "perk"
            else:
                kind = None
        if kind is None or not line.startswith("|"):
            continue
        # Source/tier is an extra first column in the summon and item tables.
        row = line if kind == "pet" else line[line.index("|", 1):]
        match = PALETTE_ROW.match(row)
        if match:
            asset_id, primary, secondary = match.groups()
            key = f"{kind}.{asset_id}"
            if key in palettes:
                raise ValueError(f"Duplicate ART_BIBLE.md §3 entry: {key}")
            palettes[key] = (ImageColor.getrgb(primary), ImageColor.getrgb(secondary))
    return palettes


def layer_margin(layers: list) -> float:
    # Check the continuous bounds before Pillow can clip any pixels.
    return min(
        min(22 - abs(x) - w / 2, 22 - abs(y) - h / 2)
        for _, x, y, w, h, *_ in layers
    )


def pixels(image: Image.Image) -> tuple:
    return tuple(zip(*(band.tobytes() for band in image.split())))


def silhouette(image: Image.Image) -> Image.Image:
    return image.getchannel("A").point(
        [0] * ALPHA_CUTOFF + [1] * (256 - ALPHA_CUTOFF)
    )


def centered_mask(mask: Image.Image, bbox: tuple) -> int:
    crop = mask.crop(bbox)
    result = Image.new("L", mask.size)
    result.paste(crop, ((mask.width - crop.width) // 2, (mask.height - crop.height) // 2))
    # One set bit per occupied pixel. A Python int supports fast intersection/union.
    return int.from_bytes(result.tobytes(), "little")


def contour_indices(mask: bytes, size: int, foreground: list[int]) -> list[int]:
    contour = []
    for index in foreground:
        y, x = divmod(index, size)
        if (
            x == 0 or x == size - 1 or y == 0 or y == size - 1
            or not all(mask[index + step] for step in (-1, 1, -size, size))
        ):
            contour.append(index)
    return contour


def linearize(channel: int) -> float:
    value = channel / 255
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


LINEAR = tuple(map(linearize, range(256)))


@lru_cache(maxsize=65536)
def luminance(rgb: tuple) -> float:
    r, g, b = (LINEAR[channel] for channel in rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def measure_surface(image: Image.Image, contour: list[int],
                    dominant_pixels: dict, background: str) -> Surface:
    bg = Image.new("RGBA", image.size, background)
    composited = pixels(Image.alpha_composite(bg, image).convert("RGB"))
    bg_rgb = ImageColor.getrgb(background)
    base = luminance(bg_rgb)
    contrasts = []
    for index in contour:
        edge = luminance(composited[index])
        contrasts.append((max(edge, base) + 0.05) / (min(edge, base) + 0.05))
    visible = sum(
        any(composited[index] != bg_rgb for index in indices)
        for indices in dominant_pixels.values()
    )
    return Surface(min(contrasts), sum(c >= CONTRAST_LIMIT for c in contrasts),
                   len(contrasts), visible)


def measure_color_coverage(layers: list, size: int, foreground: list[int], render) -> dict:
    """Render each source color's coverage with occlusion and the atlas filter."""
    palette = {tuple(layer[5:]) for layer in layers}
    coverage = {}
    for color in palette:
        mask_layers = []
        for layer in layers:
            channel = 255 if tuple(layer[5:]) == color else 0
            mask_layers.append([*layer[:5], channel, channel, channel])
        image = render(mask_layers, size)
        red = image.getchannel("R").tobytes()
        alpha = image.getchannel("A").tobytes()
        # Pillow returns straight alpha, so multiply by alpha for absolute coverage.
        indices = [index for index in foreground if 2 * red[index] * alpha[index] >= 255 ** 2]
        if indices:
            coverage[color] = indices
    return coverage


def measure_raster(image: Image.Image, layers: list, render) -> Raster:
    size = image.width
    mask = silhouette(image)
    bbox = mask.getbbox()
    if bbox is None:
        raise ValueError("Portrait has an empty rendered silhouette")
    mask_bytes = mask.tobytes()
    foreground = [index for index, value in enumerate(mask_bytes) if value]
    contour = contour_indices(mask_bytes, size, foreground)
    values = pixels(image)
    histogram = Counter()
    for index in foreground:
        r, g, b, _ = values[index]
        histogram[(r >> 4, g >> 4, b >> 4)] += 1
    coverage = measure_color_coverage(layers, size, foreground, render)
    return Raster(
        centered_mask(mask, bbox),
        {rgb: count / len(foreground) for rgb, count in histogram.items()},
        bbox,
        mean(index % size + 0.5 for index in foreground) - size / 2,
        len(foreground),
        [measure_surface(image, contour, coverage, bg) for bg in BACKGROUNDS],
        {color: len(indices) for color, indices in coverage.items()},
    )


def cue_is_visible(image: Image.Image, layers: list, index: int, render) -> bool:
    without_layer = render(layers[:index] + layers[index + 1:], image.width)
    return any(
        actual[3] >= ALPHA_CUTOFF
        and max(abs(a - b) for a, b in zip(actual, omitted)) >= 16
        for actual, omitted in zip(pixels(image), pixels(without_layer))
    )


def measure_direction(asset: Asset, images: dict, render, ellipse: int) -> Direction:
    layers = asset.layers
    glints = [
        i for i, layer in enumerate(layers)
        if layer[0] == ellipse and tuple(layer[3:5]) == (2, 2) and tuple(layer[5:]) == GLINT
    ]
    eyes = [
        (i - 1, i) for i in glints
        if i > 0 and layers[i - 1][0] == ellipse
        and tuple(layers[i - 1][3:5]) in ((5, 6), (6, 7))
        and tuple(layers[i - 1][5:]) == INK
    ]
    offsets = [
        (layers[glint][1] - layers[eye][1], layers[glint][2] - layers[eye][2])
        for eye, glint in eyes
    ]
    if asset.key == "token.bus":
        # §3 specifies a coach. Its small warm ellipse is the front lamp.
        markers = [
            i for i, layer in enumerate(layers)
            if layer[0] == ellipse and tuple(layer[3:5]) == (5, 4)
            and tuple(layer[5:]) == WARM
        ]
        cue_label = "车灯"
        geometry_ok = len(markers) == 1
        cues = {index: "车灯" for index in markers}
    else:
        markers = [eye for eye, _ in eyes]
        cue_label = f"{len(eyes)} 对眼点／高光"
        geometry_ok = bool(eyes) and len(eyes) == len(glints) and all(d == (1, 1) for d in offsets)
        cues = {index: f"眼点 {n}" for n, index in enumerate(markers, 1)}
        cues.update({index: f"高光 {n}" for n, index in enumerate(glints, 1)})
    leads = tuple(
        min((layers[i][1] * size / 44 - asset.rasters[size].centroid_x for i in markers),
            default=float("nan"))
        for size in SIZES
    )
    hidden_cues = tuple(
        tuple(label for index, label in cues.items()
              if not cue_is_visible(images[size], layers, index, render))
        if cues else ("缺失",)
        for size in SIZES
    )
    return Direction(
        f"{cue_label} " + "、".join(f"({layers[i][1]:+d},{layers[i][2]:+d})" for i in markers),
        "、".join(f"({x:+d},{y:+d})" for x, y in offsets) or "—",
        leads, hidden_cues,
        geometry_ok and all(layers[i][1] > 0 for i in markers)
        and all(lead > 0 for lead in leads) and not any(hidden_cues),
    )


def collect(data: dict, palettes: dict, atlas: dict):
    assets = {}
    directions = {}
    combat_masks = {(size, mirror): set() for size in SIZES for mirror in (False, True)}
    render = atlas["render_portrait"]
    for kind, expected in CATALOGS.items():
        catalog = data[kind]
        if len(catalog) != expected:
            raise ValueError(f"{kind}: expected {expected} assets, got {len(catalog)}")
        for asset_id, layers in sorted(catalog.items()):
            key = f"{kind}.{asset_id}"
            if any(w <= 0 or h <= 0 for _, _, _, w, h, *_ in layers):
                raise ValueError(f"{key}: non-positive layer dimensions")
            images = {size: render(layers, size) for size in SIZES}
            rasters = {size: measure_raster(image, layers, render) for size, image in images.items()}
            asset = Asset(key, kind, layers, palettes[key], layer_margin(layers), rasters)
            assets[key] = asset
            if kind in ("pet", "token"):
                directions[key] = measure_direction(asset, images, render, atlas["ELLIPSE_IMAGE"])
                flipped = [[layer[0], -layer[1], *layer[2:]] for layer in layers]
                for size in SIZES:
                    combat_masks[size, False].add(rasters[size].mask)
                    mask = silhouette(render(flipped, size))
                    combat_masks[size, True].add(centered_mask(mask, mask.getbbox()))
    return assets, directions, combat_masks


def pair_metrics(assets: dict[str, Asset]) -> list[Pair]:
    pairs = []
    for left, right in combinations(assets.values(), 2):
        distances, colors = [], []
        for size in SIZES:
            a, b = left.rasters[size], right.rasters[size]
            distances.append(1 - (a.mask & b.mask).bit_count() / (a.mask | b.mask).bit_count())
            colors.append(sum(
                abs(a.histogram.get(rgb, 0) - b.histogram.get(rgb, 0))
                for rgb in sorted(a.histogram.keys() | b.histogram.keys())
            ) / 2)
        pairs.append(Pair(left.key, right.key, tuple(distances), tuple(colors)))
    return pairs


def pair_name(pair: Pair) -> str:
    return f"`{pair.left}` / `{pair.right}`"


def ranking(pairs: list[Pair], size_index: int) -> list[Pair]:
    return sorted(pairs, key=lambda pair: (
        pair.distances[size_index], pair.colors[size_index], pair.left, pair.right,
    ))


def rgb_hex(rgb: tuple) -> str:
    return "#" + "".join(f"{channel:02X}" for channel in rgb)


def surface_cell(surface: Surface) -> str:
    return (f"{surface.minimum:.4f} / {surface.passing}/{surface.edge_pixels} "
            f"/ {surface.visible_colors}")


def palette_cell(asset: Asset, raster: Raster) -> str:
    return " / ".join(
        f"{raster.dominant_pixels.get(color, 0)}/{raster.foreground_pixels}"
        for color in asset.palette
    )


def add_summary(lines, assets, directions, combat_masks, pairs):
    all_assets = list(assets.values())
    bounds_pass = sum(asset.margin44 >= 0 for asset in all_assets)
    source_hits = []
    for asset in all_assets:
        colors = {tuple(layer[5:]) for layer in asset.layers}
        source_hits.append(tuple(color in colors for color in asset.palette))
    primary = sum(hit[0] for hit in source_hits)
    secondary = sum(hit[1] for hit in source_hits)
    both = sum(all(hit) for hit in source_hits)
    passing_directions = sum(direction.passed for direction in directions.values())
    combat_pairs = [pair for pair in pairs if pair.left in directions and pair.right in directions]
    lines.extend([
        "## 总览",
        "",
        f"- 实时导出 **{len(assets)} 项**，含 61 只宠物、7 只召唤物、27 种食物和 11 件装备。"
        f"两个尺寸各计算 **{len(pairs):,} 对**，合计 {len(pairs) * len(SIZES):,} 次剪影及颜色比较。",
        f"- 44px 与 66px 逐层边界均通过 **{bounds_pass}/{len(assets)}**。"
        f"44px 全库最小边距 {min(asset.margin44 for asset in all_assets):.2f}px。",
        f"- §3 源图层主色命中 **{primary}/{len(assets)}**，辅色 **{secondary}/{len(assets)}**，"
        f"两色同时命中 **{both}/{len(assets)}**。按 212 个颜色槽计命中 "
        f"**{primary + secondary}/{2 * len(assets)}（{(primary + secondary) / (2 * len(assets)):.2%}）**。",
        f"- 右向局部特征通过 **{passing_directions}/{len(directions)}**。"
        "另列整体剪影 X 重心，便于复核配重和面部／车灯朝向。",
        "",
        "| 尺寸 | 草地轮廓全通过 | 木槽轮廓全通过 | 草地 ≥5 色 | 木槽 ≥5 色 | 主／辅色同时实绘命中 | 站场剪影唯一数 原向／镜像 | 站场近似对 | 全库近似对 |",
        "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
    ])
    summaries = []
    for i, size in enumerate(SIZES):
        rasters = [asset.rasters[size] for asset in all_assets]
        contrast_counts, visible_counts = [], []
        for bg in range(len(BACKGROUNDS)):
            surfaces = [raster.surfaces[bg] for raster in rasters]
            contrast_counts.append(sum(s.minimum >= CONTRAST_LIMIT for s in surfaces))
            visible_counts.append(sum(s.visible_colors >= VISIBLE_COLOR_MIN for s in surfaces))
        palette_both = sum(
            all(color in asset.rasters[size].dominant_pixels for color in asset.palette)
            for asset in all_assets
        )
        combat_near = sum(pair.distances[i] < NEAR_LIMIT for pair in combat_pairs)
        all_near = sum(pair.distances[i] < NEAR_LIMIT for pair in pairs)
        lines.append(
            f"| {size}px | {contrast_counts[0]}/106 | {contrast_counts[1]}/106"
            f" | {visible_counts[0]}/106 | {visible_counts[1]}/106 | {palette_both}/106"
            f" | {len(combat_masks[size, False])}/68 · {len(combat_masks[size, True])}/68"
            f" | {combat_near} | {all_near} |"
        )
        summaries.append(
            f"{size}px 草地／木槽轮廓全通过 {contrast_counts[0]}/106、{contrast_counts[1]}/106，"
            f"可见色 ≥5 为 {visible_counts[0]}/106、{visible_counts[1]}/106，站场近似 {combat_near} 对"
        )
    return bounds_pass, both, passing_directions, summaries


def add_comparisons(lines, pair_groups, directions):
    lines.extend(["", "## 最接近的剪影对", ""])
    for label, group in pair_groups.items():
        lines.extend([
            f"### {label}（{len(group):,} 对）",
            "",
            "| 名次 | 44px 配对 | Jaccard 距离 | 颜色差异 | 66px 配对 | Jaccard 距离 | 颜色差异 |",
            "| ---: | --- | ---: | ---: | --- | ---: | ---: |",
        ])
        top44, top66 = [ranking(group, i)[:15] for i in range(len(SIZES))]
        for rank, (p44, p66) in enumerate(zip(top44, top66), 1):
            lines.append(
                f"| {rank} | {pair_name(p44)} | {p44.distances[0]:.6f} | {p44.colors[0]:.6f}"
                f" | {pair_name(p66)} | {p66.distances[1]:.6f} | {p66.colors[1]:.6f} |"
            )
        common = len({(pair.left, pair.right) for pair in top44}
                     & {(pair.left, pair.right) for pair in top66})
        lines.extend(["", f"两尺寸 Top 15 共有 {common} 对。"])
        for i, top in enumerate((top44, top66)):
            color_nearest = min(top, key=lambda pair: pair.colors[i])
            below_limit = sum(pair.distances[i] < NEAR_LIMIT for pair in group)
            lines.append(
                f"{SIZES[i]}px 共有 {below_limit} 对低于 0.18。Top 15 中颜色最接近的是 "
                f"{pair_name(color_nearest)}，颜色差异 {color_nearest.colors[i]:.6f}，"
                f"剪影距离 {color_nearest.distances[i]:.6f}。"
            )
        lines.append("")

    close_pairs = [
        pair for pair in pair_groups["全库"] if min(pair.distances) < NEAR_LIMIT
    ]
    lines.extend([
        "### 距离低于 0.18 的完整清单",
        "",
        "§3 对站场配对采用此阈值触发人工近似复核。全库清单也保留食物、装备和跨目录配对。",
        "",
        "| 配对 | 44px 距离 | 44px 颜色差异 | 66px 距离 | 66px 颜色差异 | 范围 |",
        "| --- | ---: | ---: | ---: | ---: | --- |",
    ])
    for pair in sorted(close_pairs, key=lambda pair: (min(pair.distances), pair.left, pair.right)):
        scope = "站场" if pair.left in directions and pair.right in directions else "含食物或装备"
        lines.append(
            f"| {pair_name(pair)} | {pair.distances[0]:.6f} | {pair.colors[0]:.6f}"
            f" | {pair.distances[1]:.6f} | {pair.colors[1]:.6f} | {scope} |"
        )


def add_directions(lines, assets, directions):
    lines.extend([
        "", "## 68 项站场朝向", "",
        "| ID | 面部或车灯中心（母版 x,y） | 眼神光偏移（母版 Δx,Δy）"
        " | 整体 X 重心 44 / 66（px） | 特征在重心右方至少 44 / 66（px）"
        " | 特征可见性 44 / 66 | 右向判定 |",
        "| --- | --- | --- | ---: | ---: | --- | --- |",
    ])
    for key, result in directions.items():
        xs = " / ".join(f"{assets[key].rasters[size].centroid_x:+.3f}" for size in SIZES)
        leads = " / ".join(f"{value:+.3f}" for value in result.leads)
        visible = " / ".join("不可分 " + "、".join(cues) if cues else "全可见"
                             for cues in result.hidden_cues)
        verdict = "通过" if result.passed else "待复核"
        lines.append(f"| `{key}` | {result.cues} | {result.offsets} | {xs} | {leads} | {visible} | {verdict} |")
    for size in SIZES:
        right = sum(assets[key].rasters[size].centroid_x > 0 for key in directions)
        lines.extend(["", f"- {size}px 整体剪影 X 重心落在画布右半侧的有 {right}/68 项。"])


def add_asset_metrics(lines, assets):
    lines.extend([
        "", "## 106 项逐项指标", "",
        "对比度单元依次是最低边缘对比值（比 1）、达标边缘像素数／全部边缘像素数、"
        "可见原色数。源命中以 ✓／× 依次标记主、辅色。实绘覆盖各给出主色、辅色的"
        "覆盖至少一半的像素数／剪影像素数。包围盒以左、上、右、下表示，右下端为开区间。",
    ])
    for kind, label in LABELS.items():
        lines.extend([
            "", f"### {label}", "",
            "| ID | 层数 | 最小边距 44 / 66（px） | 像素包围盒 44 / 66 | §3 主／辅与源命中"
            " | 44px 主／辅覆盖 | 66px 主／辅覆盖 | 44px 草地 | 44px 木槽 | 66px 草地 | 66px 木槽 |",
            "| --- | ---: | ---: | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |",
        ])
        for asset in assets.values():
            if asset.kind != kind:
                continue
            source_colors = {tuple(layer[5:]) for layer in asset.layers}
            palette = " / ".join(
                f"`{rgb_hex(color)}` {'✓' if color in source_colors else '×'}" for color in asset.palette
            )
            margins = " / ".join(f"{asset.margin44 * size / 44:.2f}" for size in SIZES)
            boxes = " / ".join(",".join(map(str, asset.rasters[size].bbox)) for size in SIZES)
            shares = [palette_cell(asset, asset.rasters[size]) for size in SIZES]
            surfaces = [surface_cell(surface) for size in SIZES for surface in asset.rasters[size].surfaces]
            cells = [f"`{asset.key}`", str(len(asset.layers)), margins, boxes, palette, *shares, *surfaces]
            lines.append("| " + " | ".join(cells) + " |")


def add_conclusions(lines, assets, directions, pairs):
    lines.extend(["", "## 量化结论", ""])
    combat = [pair for pair in pairs if pair.left in directions and pair.right in directions]
    for i, size in enumerate(SIZES):
        nearest = ranking(combat, i)[0]
        surface_count = sum(
            surface.minimum < CONTRAST_LIMIT
            for asset in assets.values() for surface in asset.rasters[size].surfaces
        )
        weakest = min(
            (asset.rasters[size].surfaces[bg].minimum, asset.key, BACKGROUNDS[bg])
            for asset in assets.values() for bg in range(len(BACKGROUNDS))
        )
        lines.append(
            f"- {size}px 站场最接近的是 {pair_name(nearest)}，剪影距离 "
            f"{nearest.distances[i]:.6f}，颜色差异 {nearest.colors[i]:.6f}。"
            f"轮廓低于 3:1 的有 {surface_count}/212 个资产与底色组合，"
            f"最低为 `{weakest[1]}` 在 `{weakest[2]}` 上的 {weakest[0]:.4f}:1。"
        )
    duplicates = [pair for pair in pairs if 0 in pair.distances]
    if duplicates:
        lines.append("- 至少一个尺寸的居中剪影完全相同的配对有 "
                     f"{len(duplicates)} 对，具体尺寸和颜色差异见近似清单。")
    else:
        lines.append("- 两尺寸的全库居中剪影距离均大于零。")
    attention = [f"`{key}`" for key, result in directions.items() if not result.passed]
    if attention:
        lines.append("- 朝向检查待复核项为 " + "、".join(attention) + "，具体缺失信号见朝向表。")
    lines.append(
        "- §3 的固定及机器新增近似对仍适用 300ms 两选一人工辨识验收。"
        "本次证据来自离线 Pillow 图元渲染，实机纹理采样和人工辨识结果另行取证。"
    )


def build_report(assets, directions, combat_masks, pairs, pair_groups, lua_version, supersample):
    lines = [
        "# Turtle v3 · 106 项原生图元剪影与对比度审计",
        "",
        "复现命令为 `python scripts/audit-art-silhouettes.py`。"
        f"本次使用 `{lua_version}` 与 Pillow `{pillow_version}`。",
        "",
        "## 测量口径",
        "",
        "- 通过 Lua 实时载入目录聚合模块，按 Lua 图层顺序绘制矩形与椭圆。"
        f"复用现有图鉴的 {supersample} 倍超采样和 Lanczos 缩样，"
        "生成 44×44 与 66×66 RGBA 图像。每个尺寸均实绘合成两个指定底色。",
        "- 剪影取 alpha ≥128 的像素，裁剪到非空包围盒并平移至画布中心。"
        "半像素偏差朝左上取整。距离为 1−交集像素数／并集像素数。"
        "两个尺寸独立排名，同距时依次比较颜色差异和配对 ID。"
        "站场唯一性按原向及逐层 X 取反后的居中位图分别精确比较。",
        "- 颜色差异取剪影内前景 RGB 的归一化直方图总变差距离。"
        "RGB 各通道按 16 个等宽箱划分，距离为所有箱频率差绝对值之和的一半。"
        "剪影和颜色距离均在 0–1 内，越接近 0 越相似。",
        "- 逐个测量与剪影外相邻的四邻域边缘像素，涵盖内孔和分离部件。"
        "用实际合成 RGB 的线性 sRGB 相对亮度计算对比度。"
        "最低值 ≥3:1 时整条轮廓通过。判定使用未舍入值。",
        "- 可见原色按 Lua RGB 逐色重绘遮罩。目标色置白，其余置黑，保留原图层遮挡。"
        "剪影内至少一个像素须有 ≥50% 的该色覆盖率，且实际合成像素须与底色有别。"
        "抗锯齿过渡色不单独计数。主／辅覆盖给出各色达到该覆盖率的像素比例。",
        "- 边界以缩放前的图层矩形精确量测，取四侧最小边距再按尺寸缩放。"
        "零边距符合 §3 的 ±22 上限，负值表示图层越界。逐项列出实绘像素包围盒。",
        "- 方向取眼点中心与剪影像素重心的水平差，"
        "眼点须在画布中心及剪影重心右方，高光须相对眼点右上偏移 (+1,+1) 母版 px。"
        "逐个拿掉眼点或高光重绘，两尺寸都须有至少一个有效前景像素的 RGBA 通道变化 ≥16。"
        "木壳车 `token.bus` 以右侧车灯作同样的可见性与位置检查。",
        "- 宠物内含稀有树懒，食物内含生成食物。"
        "召唤物计入全库及站场筛查，同 ID 的食物和装备按目录独立计数。",
        "",
    ]
    summary = add_summary(lines, assets, directions, combat_masks, pairs)
    add_comparisons(lines, pair_groups, directions)
    add_directions(lines, assets, directions)
    add_asset_metrics(lines, assets)
    add_conclusions(lines, assets, directions, pairs)
    lines.extend(["", "## 输入文件指纹", "", "| 文件 | SHA-256 |", "| --- | --- |"])
    sources = [BIBLE, ATLAS, *sorted((ROOT / "src/autopets").glob("art_turtle*.lua")),
               ROOT / "src/autopets/art_palette.lua"]
    for path in sources:
        relative = path.relative_to(ROOT).as_posix()
        # Hash normalized text so the report is reproducible with CRLF or LF checkout.
        digest = sha256(path.read_text(encoding="utf-8").encode("utf-8")).hexdigest()
        lines.append(f"| `{relative}` | `{digest}` |")
    lines.extend(["", "指纹按 UTF-8 文本和 LF 换行计算。", ""])
    return "\n".join(lines), summary


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lua", help="Path to the Lua 5.4 executable")
    args = parser.parse_args()
    # run_path reuses the atlas implementation without generating bytecode files.
    atlas = runpy.run_path(str(ATLAS))
    lua_bin = atlas["find_lua54"](ROOT, args.lua)
    version = subprocess.run(
        [lua_bin, "-e", "io.write(_VERSION)"], check=True, capture_output=True, text=True, cwd=ROOT,
    ).stdout
    if version != "Lua 5.4":
        raise RuntimeError(f"Expected Lua 5.4, got {version!r}")
    lua_version = subprocess.run(
        [lua_bin, "-v"], check=True, capture_output=True, text=True, cwd=ROOT,
    ).stdout.split("  ", 1)[0].strip()
    data = atlas["load_art_data"](ROOT, lua_bin)
    palettes = read_palettes()
    expected_keys = {f"{kind}.{name}" for kind in CATALOGS for name in data[kind]}
    if palettes.keys() != expected_keys:
        raise ValueError(
            f"ART_BIBLE.md §3 keys differ from Lua: missing={sorted(expected_keys - palettes.keys())}, "
            f"extra={sorted(palettes.keys() - expected_keys)}"
        )
    assets, directions, combat_masks = collect(data, palettes, atlas)
    pairs = pair_metrics(assets)
    pair_groups = {}
    for kind in ("pet", "food", "perk"):
        group = [pair for pair in pairs if assets[pair.left].kind == assets[pair.right].kind == kind]
        if len(group) != comb(CATALOGS[kind], 2):
            raise RuntimeError(f"Unexpected {kind} pair count: {len(group)}")
        pair_groups[LABELS[kind] + "内"] = group
    pair_groups["全库"] = pairs
    if len(pairs) != comb(106, 2) or len(directions) != 68:
        raise RuntimeError("Incomplete pair or direction audit")
    report, summary = build_report(
        assets, directions, combat_masks, pairs, pair_groups, lua_version, atlas["SUPERSAMPLE"],
    )
    REPORT.write_text(report, encoding="utf-8", newline="\n")
    bounds, palette, facing, sizes = summary
    print(f"已审计 {len(assets)} 项、每尺寸 {len(pairs):,} 对。")
    print(f"零越界 {bounds}/106，主辅色同时命中 {palette}/106，右向通过 {facing}/68。")
    for line in sizes:
        print(line)
    print(REPORT.relative_to(ROOT).as_posix())
    # Exit status describes execution. Measured misses remain in the report.
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
