# 原生动物美术生产规约（v5/v6 精品管线）

本文档记录《小动物自走棋》千星原生美术的轻量、可复用生产管线。该管线经 Gate 2 盲审与冷留出测试（`hedgehog`、`penguin`）及全量 68 只动物/召唤物与 38 项食物/装备验证，可将任意精品原创 2D 角色设计稿在 **6–8 秒/只**内稳定转译为千星原生图元资产，实现零手工拼图元、风格统一与模拟器像素级一致（`0.65–1.15 RGB MAE`）。

---

## 1. 架构与单一数据源（SSOT）

| 实体 | 存储位置 / 载体 | 职责 |
|---|---|---|
| **Master Artwork** | `art_work/masters/master_<id>_v1*.jpg` | 通过审美评审的精品 2D 原创设计稿（美术意图 SSOT） |
| **Asset Manifest** | `art_work/asset_manifest.json` | 单份轻量 JSON 清单，记录全部 68 项动物/召唤物的设计稿 SHA-256、生图模型、拟合路线、指标与验收状态 |
| **Fit-ready & Fitted JSON** | `art_work/rollout/<id>.json` | 预处理及配对描边拟合中间产物（`canvas = 100`，`[-50, 50]` 浮点坐标） |
| **Native Portrait (运行时 SSOT)** | `src/autopets/art_turtle_t1_t3.lua`、`src/autopets/art_turtle_t4_t6.lua`、`src/autopets/art_turtle_items.lua` | 商店、编队、五对五战斗、图鉴共享的唯一原生图元定义 |
| **Frozen Candidate GIL** | `build/super-auto-pets-v5-art-candidate.gil` | 冻结可交付包，所有验证必须绑定同一候选 GIL 及其 SHA-256 |

---

## 2. 精品设计稿规范（渠道解耦）

管线对生图渠道完全解耦：支持 Codex 原生生图、ChatGPT Images 2.6（`gpt-image-2.6-sunburst`）、Antigravity `generate_image`（当前主用 `gemini-3.1-flash-image`）或人工手绘 PNG/JPG。

### 统一风格提示词模板
> Cute 2D storybook casual game character illustration of a **[SPECIES + KEY TRAITS]**, full body, facing right in 3/4 side view, charming expressive dark eyes with white specular dot, clean consistent warm dark-brown outline (`#231712`), soft 2-tone cel shading, pure flat solid white background (`#FFFFFF`), centered with ~15% padding, no cast shadow, no text, no frame, no props except species signature trait.

- **参考图锚定**：除首批基准样本（`beaver`、`otter`）外，每批生图均附带 `master_beaver_v1` 与 `master_otter_v1` 作为风格参考，确保全库描边粗细、配色饱和度、头身比例与右向朝向严格统一。
- **质量硬门槛**：必须纯白底、完整剪影不裁边、右向、物种特征清晰（门牙/贝壳/条纹/鹿角/尾羽/翅膀/绷带等）、无多余文字或地面投影。

---

## 3. 官方已实测图元白名单（17 个）

所有扩展图元均已通过 Beyond Simulator 实绘染色、旋转、非均匀拉伸、镜像与透明叠加测试（`art_work/probes/verified-primitives.json`、`verified-primitives-sim.png`）。

| 分类 | Image ID | 调色板别名 (`palette.v5`) | 备注与平台限制 |
|---|---|---|---|
| 基础几何（6） | `100001` | `R` (Rect) | 支持 `imageType` 写入 |
| | `100002` | `C` (Circle/Ellipse) | **禁止写 `imageType`**（千星运行期报错） |
| | `100003` | `T` (Triangle) | **禁止写 `imageType`**；支持 `rx/ry` 3D 剪切 |
| | `100004` | `RT` (Right Triangle) | **禁止写 `imageType`** |
| | `100005` | `RR` (Rounded Rect) | **禁止写 `imageType`** |
| | `100006` | `Hex` (Hexagon) | **禁止写 `imageType`** |
| 高表达纯白可染色图元（11） | `100103` | `S` (Soft Square) | 纯白可染色 |
| | `100157` | `RR2` (Soft Rounded Square) | 躯干/耳朵/大色块主力 |
| | `100181` | `Cap` (Capsule Pill) | 四肢/尾巴/颈部/长条主力 |
| | `100182` | `CapW` (Wide Capsule) | **含 9-slice `m_Border`，强制 `imageType = Basic`** |
| | `100186` | `HD` (Half-Disk / Dome) | 龟壳/背脊/脸颊/圆顶 |
| | `106025` | `H` (Heart) | 强制 `Basic` |
| | `106026` | `Chev` (Chevron) | 强制 `Basic` |
| | `106055` | `TR` (Teardrop / Petal) | 喙/尾尖/耳尖/水滴，强制 `Basic` |
| | `106056` | `G` (Drop / Gem) | 强制 `Basic` |
| | `106081` | `Gm` (Diamond / Spark) | 强制 `Basic` |
| | `106084` | `Arc` (Curved Arc / Crescent) | 微笑/眼眉/弯尾/纹路，强制 `Basic` |

> **关键平台规则**：`platform/turtle_portrait_renderer.lua` 必须通过 `supports_image_type_write(id)` 严格保护 `100002..100006` 不写 `imageType`，并对所有 `id > 100006` 强制设置 `Enum.ImageType.Basic`（除非显式指定 `stretch`）以避免 9-slice 拉伸失真。

---

## 4. 拟合管线与标准命令（Route B2 · v6.5 Paired-Outline）

核心拟合器位于 `scripts/art_fit/`：
- `preprocess.py`：白底抠图、轮廓归一化、物种特征与面部 ROI 检测（含深色+彩色双路径眼睛检测）。
- `primitives.py`：与 Beyond Simulator 完全对齐的官方图元光栅化器（`Ry * Rx * Rz` 旋转顺序与缓存官方 PNG）。
- `fitter.py`（v6.5 配对描边结构化拟合）：
  1. **配对描边主干**：每个有机部位以成对 `(深色 +2T 描边底图元, 彩色填充图元)` 同步放置，彻底消除断线与黑色锯齿碎渣；
  2. **连通剪影不变量与亮边外溢墙**：防止高对比亮色边缘/条纹外溢到背景；
  3. **尾段预算封顶（<=4 段）**：防止长尾物种（如 `cat`）挤占五官层数；
  4. **Z 顶层五官保底**：确保眼睛（黑瞳+白色高光或特色彩眼）、鼻吻与核心物种特征位于最高图层，避免被身体色块吞没。
- `batch_fit.py`：批量拟合与自动 QA 拼图生成（检测 `MISSING_EYE`、IoU、Bleed、wPSNR、Face PSNR）。
- `scripts/emit-v5-lua.py`：超紧凑 Lua 代码发射器，自动按 ID 路由至 `art_turtle_t1_t3.lua`（37 项）与 `art_turtle_t4_t6.lua`（31 项）。

### 新增或重做单只/批量动物的标准命令

```bash
# 1. 对单只或整批 Master Artwork 执行 v6.5 配对描边拟合（44 层预算，canvas=100）
python3 scripts/art_fit/batch_fit.py \
  --masters-dir art_work/masters \
  --out-dir art_work/rollout \
  --budget 44 \
  --ids cat,beaver,otter

# 2. 将拟合产物发射为紧凑 Lua 定义并写回源码
python3 scripts/emit-v5-lua.py --batch-dir art_work/rollout

# 3. 离线渲染 106 项统一图鉴（草地 66px + 木纹 44px）并目检
python3 scripts/render-turtle-atlas.py --out docs/media/turtle-v5-atlas.png

# 4. 全量自动化单元测试与代码体积/预算校验（Lua 5.4 + 5.3 + 原生布局）
sh scripts/check-turtle.sh --fast

# 5. 生成冻结候选 GIL 并执行 Beyond Simulator 三模式实绘回读验证（严格只读安全）
MILIASTRA_ALLOW_LIVE_WRITE=0 node tests/native/verify-turtle-native.mjs \
  --write-gil build/super-auto-pets-v5-art-candidate.gil
MILIASTRA_ALLOW_LIVE_WRITE=0 node scripts/verify-turtle-v4-sim.mjs \
  --gil build/super-auto-pets-v5-art-candidate.gil \
  --out /tmp/sap-frozen-gil-verify
```

---

## 5. 预算红线与运行时约束

| 维度 | 平台硬上限 | 项目红线 | 当前冻结候选实测 |
|---|---|---|---|
| 单 UI 组控件总数 | `1,000` | `<= 920` | **`915 / 1,000`**（安全余量 85） |
| 单容器直接子控件 | `60`（MCP 上限） | `<= 48` | **`45 / 48`**（44 图层 + 1 FlashOverlay） |
| 共享肖像池配额 | — | 差异化分级 | `6×44 + 4×40 + 1×36 + 2×24 = 508L` |
| 单 Lua 脚本大小 | `400 KB` | `<= 320 KB` | `turtle_art_pkg = 159.57 KB`，`turtle_engine_pkg = 290.90 KB` |
| 多脚本 Lua 总大小 | — | `<= 800 KB` | **`578.90 KB`** |
| 候选 `.gil` 包体 | `20 MiB` | `<= 4 MiB` | **`3.49 MiB`**（3,656,680 B） |
| 战斗动效写入 | — | 仅改父容器 | 10 单位 44L 满编动效平均 **`2.81` 写入/帧/单位**（`0` 图层重建），帧耗时 `avg 2.36 ms / p95 5.66 ms` |

---

## 6. 历史沿革（v1–v4 基线说明）

- 早期版本沿用 [PR #5](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/5) 的手工图元构造与 [Steam 参照](REFERENCE_MATRIX.md#steam-官方参照) 基线，以及 [原塔生产规约](https://github.com/FurinyaWorks/Slay-the-Heavens/blob/73c21489efaab409d4c0c46bee517d410d3427fc/docs/art/NATIVE_MONSTER_PRODUCTION.md) 的读回取证与实例动效复验思想。
- `develop @ 9459f58`（v4）全库 68 项动物存在 90.77% 圆/椭圆瓶颈、20% 预算浪费于鼓包厚白边以及跳过精品设计稿等系统性缺陷，详见 `docs/evidence/v5-gate1-root-cause-audit.md`。
- 本 v5/v6 管线已将全库 **68 项动物/召唤物**与 **38 项食物/装备**（清除全部 143 层旧厚白边）统一至深棕描边绘本风格，详见 `docs/evidence/v5-gate3-final-delivery.md`。
