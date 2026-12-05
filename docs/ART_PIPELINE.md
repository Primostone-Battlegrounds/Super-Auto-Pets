# 原生动物美术生产规约（v5/v6 精品管线）

本文档记录《小动物自走棋》千星原生美术的轻量、可复用生产管线。该管线经 Gate 2 盲审与冷留出测试（`hedgehog`、`penguin`）及全量 68 只动物/召唤物与 38 项食物/装备验证，可将任意精品原创 2D 角色设计稿在 **6–8 秒/只**内稳定转译为千星原生图元资产，实现零手工拼图元、风格统一与模拟器像素级一致（`0.65–1.15 RGB MAE`）。

---

## 1. 架构与单一数据源（SSOT）

| 实体 | 存储位置 / 载体 | 职责 |
|---|---|---|
| **Master Artwork** | `art_work/masters/master_<id>_v7.jpg` | 通过审美评审的精品 2D 原创设计稿（512×512 紧凑 JPEG，随常规 Git 持久化，不含 Git LFS） |
| **Semantic Anchors** | `art_work/anchors/<id>.json` | 轻量语义锚点（`head_bbox`、`visible_eyes`、`eye_style`、`snout_or_beak_bbox`、`anatomy_hints`），防止身体高光劫持、鼻吻误判为眼、斜眼偏移与断肢 |
| **Prompts** | `art_work/prompts/` | 各批次生图提示词与风格模板记录 |
| **Asset Manifest** | `art_work/asset_manifest.json` | 单份轻量 JSON 清单，记录全部 68 项动物/召唤物的设计稿与拟合 JSON 双 SHA-256、真实溯源状态（历史未回收资产与 M1 重制资产分明）、指标与验收状态 |
| **Fitted JSON** | `art_work/rollout/<id>.json` | 配对描边拟合产物与独立 QA 审计结果（`canvas = 100`，`[-50, 50]` 浮点坐标，`qa_pass`） |
| **Native Portrait (运行时 SSOT)** | `src/autopets/art_turtle_t1_t3.lua`、`src/autopets/art_turtle_t4_t6.lua`、`src/autopets/art_turtle_items.lua` | 商店、编队、五对五战斗、图鉴共享的唯一原生图元定义 |
| **Frozen Candidate GIL** | `build/super-auto-pets-v5-art-candidate.gil` | 冻结可交付包，所有验证必须绑定同一候选 GIL 及其 SHA-256 |

---

## 2. 精品设计稿规范（渠道解耦）

管线对生图渠道完全解耦：支持 Codex 原生生图、ChatGPT Images 2.6（`gpt-image-2.6-sunburst`）、Antigravity `generate_image`（当前主用 `gemini-3.1-flash-image`）或人工手绘 PNG/JPG。

### 统一风格提示词模板
> Cute 2D storybook casual game character illustration of a **[SPECIES + KEY TRAITS]**, full body, facing right in 3/4 side view, charming expressive dark eyes with white specular dot, clean consistent warm dark-brown outline (`#231712`), soft 2-tone cel shading, pure flat solid white background (`#FFFFFF`), centered with ~15% padding, no cast shadow, no text, no frame, no props except species signature trait.

- **参考图锚定**：除首批基准样本（`beaver`、`otter`）外，每批生图均附带风格参考或统一模板，确保全库描边粗细、配色饱和度、头身比例与右向朝向严格统一。
- **质量硬门槛**：必须纯白底、完整剪影不裁边、右向、物种特征清晰（门牙/贝壳/条纹/鹿角/尾羽/翅膀/绷带等）、无多余文字或地面投影。

---

## 3. 官方已实测图元白名单（17 个）

所有扩展图元均已通过 Beyond Simulator 实绘染色、旋转、非均匀拉伸、镜像与透明叠加测试。生产 ID 以 `src/autopets/art_palette.lua` 为准，官方客户端结果单独记录。

| 分类 | Image ID | 调色板别名 (`palette.v5`) | 备注与平台限制 |
|---|---|---|---|
| 基础几何（6） | `100001` | `R` (Rect) | 支持 `imageType` 写入 |
| | `100002` | `C` (Circle/Ellipse) | **禁止写 `imageType`**（千星运行期报错） |
| | `100003` | `T` (Triangle) | **禁止写 `imageType`**；支持 `rx/ry` 3D 剪切 |
| | `100004` | `S4`（四角星） | **禁止写 `imageType`** |
| | `100005` | `S5`（五角星） | **禁止写 `imageType`** |
| | `100006` | `Ring`（圆环） | **禁止写 `imageType`** |
| 高表达纯白可染色图元（11） | `100103` | `Chev`（箭头） | 纯白可染色 |
| | `100157` | `Cap`（胶囊） | 官方纹理为横向细长轮廓 |
| | `100181` | `RT`（圆角三角） | 默认尖端向右 |
| | `100182` | `RR`（圆角方形） | 含 9-slice 边界，v5 默认 `Basic` |
| | `100186` | `H`（心形） | 纯白可染色 |
| | `106025` | `D`（圆盘） | v5 默认 `Basic` |
| | `106026` | `TR`（细圆环） | v5 默认 `Basic` |
| | `106055` | `G`（柔光） | v5 默认 `Basic` |
| | `106056` | `Gm`（柔光） | v5 默认 `Basic` |
| | `106081` | `HD`（半圆盘） | v5 默认 `Basic` |
| | `106084` | `Arc`（弧线） | v5 默认 `Basic` |

`platform/turtle_portrait_renderer.lua` 用 `supports_image_type_write(id)` 保护 `100002..100006`。生产 v5 图层对带 9-slice 边界的默认列表使用 `Basic`，其余可写图元沿用 `Stretch`，并接受层内显式指定的合法模式。

---

## 4. 拟合管线与标准命令（Route B2 · v7.0 Anchored Paired-Outline）

核心拟合器与硬门禁位于 `scripts/art_fit/`：
- `anchors.py`：加载并校验 `art_work/anchors/<id>.json` 语义锚点。
- `preprocess.py`：白底抠图、轮廓归一化、语义锚点引导的 Head ROI 与重要度权重图生成。
- `primitives.py`：与 Beyond Simulator 完全对齐的官方图元光栅化器（`Ry * Rx * Rz`），自动从 `SAP_PRIM_CACHE_DIR` / `QXQY_IMAGE_CACHE_DIR` / `~/.cache/beyond-simulator/images/` 解析缓存并在缺失时自动从 `https://oss.070077.xyz/images/{sprite,border}/<id>.{png,json}` 拉取（不再依赖 `/tmp/sap-prim-probe`）。
- `render_utils.py`：共享字体、背景与对比拼图渲染工具。
- `fitter.py`（v7.0 配对描边结构化拟合）：
  1. **黑眼+彩眼联合头部打分**：彻底修复早期深色眼优先劫持彩眼（如僵尸蟋蟀复眼）的缺陷，并结合 `head_bbox` 与 `snout_or_beak_bbox` 防止身体高光或鼻吻误判为眼；
  2. **配对描边主干 + 前沿连通生长（Connected Frontier Growth）**：以 `alpha >= 0.55` 实体重叠约束保证四肢、弯曲尾巴与躯干无缝连通（`CC = 1`），无悬空断肢；
  3. **眼睛对齐与无杂弧保护**：限制双眼高度差（`max_eye_dy`）与单眼侧视数量（`visible_eyes`），避免斜眼偏移与企鹅喙下杂弧；
  4. **Z 顶层五官保底**：确保眼睛（黑瞳/彩眼+高光）、鼻吻与核心物种特征位于最高图层。
- `qa_gate.py`：独立语义锚点 QA 审计与导出硬门禁（校验眼位/头区/彩眼/鼻吻排错/连通性/指标一致性）。
- `batch_fit.py`：并行批量拟合与 QA 拼图生成，QA 未通过时标记 `qa_pass: false` 并默认返回非零退出码。
- `scripts/emit-v5-lua.py`：紧凑 Lua 代码发射器，内置硬 QA 门禁，拒绝导出任何 `qa_pass != true` 或清单拒收的资产（仅显式传入 `--unsafe-allow-qa-fail` 调试开关可绕过）。

### 新增或重做单只/批量动物的标准命令

```bash
# 1. 对单只或整批 Master Artwork 执行 v7.0 锚点引导配对描边拟合（44 层预算，canvas=100）
python3 scripts/art_fit/batch_fit.py \
  --batch m1_rep7 \
  --masters-dir art_work/masters \
  --anchors-dir art_work/anchors \
  --out-dir art_work/rollout \
  --budget 44 \
  --ids skunk,penguin,zombie_cricket,gorilla,boar,elephant,leopard

# 2. 通过硬 QA 门禁校验并将拟合产物发射为紧凑 Lua 定义写回源码
python3 scripts/emit-v5-lua.py --batch-dir art_work/rollout

# 3. 运行反例与洁净环境可复现性单元测试
python3 -m unittest discover -s tests/art -v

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


## 首发局部缺陷验收

固定生产图元、设计像素尺寸和朝向，在草地绿、图鉴浅米色、深色及透明棋盘上合成同一张前景，检查 Alpha。局部疑点用逐层消融确认。内部孔洞、失去结构作用的游离图元及主体轮廓外的覆盖是独立的检查项。尾巴与躯干之间的开放空间、正常肢体间隙、舌头和肉垂需结合结构判断。整体 IoU 和连通域合格后，仍需在实际尺寸检查五官与装配关系。

离线左向光栅化按父容器负 X 缩放复现，先执行层缩放和旋转，再反射世界 X。回归用非对称图元检查反射后的 Alpha 和颜色，另检查水獭、脏老鼠的头部 Alpha 及脏老鼠尾部飞片。场景复验同时核对图鉴网格、详情和专用召唤预览槽的不同倍率。运行 `python3 tests/art/test_art_pipeline_qa.py` 复验。

局部校准在清单 `calibration` 内标注基础提交、任务和方法。已记录原稿的拟合数据重新计算同一原稿的指标与 QA 并经现有导出器生成生产 Lua。历史 v6.3 从生产 Lua 校准，缺失的原稿和拟合数据继续保留原有溯源状态，旧指标只对应基线。
