# 《小动物自走棋》原生美术生产能力突破与成品质量纠偏专项 · 最终交付报告（Gate 3）

- **专项分支**：`feat/art-v5-breakthrough`（基线 `develop @ 9459f58`）
- **冻结代码提交（源资产与运行时）**：`500438f4d9dc4cf4007fbe4e378ecfa3dc5750dd`
- **单一冻结候选 GIL**：`build/super-auto-pets-v5-art-candidate.gil`
- **GIL 大小 / SHA-256**：`3,656,680 B`（`3.49 MiB <= 4 MiB`）/ `6d78fb707beedead11bd24c7752fef2065da3b40b9239500cae3a21e20a8302f`
- **Gate 3 独立盲审结论**：**`APPROVE_WITH_MINOR_POLISH`（8.5 / 10 商业可发售水准 vs 旧版 v4 5.4 / 10 退回；全库 106 项 `0` 个 P1 阻断项）**

---

## 交付件 1：旧版画质失效根因与首次质量损失环节（已实证）

详见完整审计报告：[v5-gate1-root-cause-audit.md](v5-gate1-root-cause-audit.md)。通过复现 `develop @ 9459f58`（`PR #76 / TASK-47`）并逐段对照实机链路，定位质量损失的 **6 项叠加根因**（首次损失发生于链路第 1 步）：

1. **跳过精品设计稿直接代码手拼（首要根因）**：历史链路不存在原创 Master Artwork，直接以 44×44 整数坐标手工堆砌几何块，导致物种特征退化（河狸门牙成方块、水獭贝壳与胡须失真、圆头圆身模板感重）。
2. **圆/椭圆垄断（90.77%）**：`art_palette.lua` 仅放行 7 种基础图元，全库 68 项共 2,265 次调用中圆/椭圆占 2,056 次（90.77%），缺少弧形、胶囊、半圆、水滴等有机曲面图元。
3. **20.0% 图层预算被厚白边吞噬**：`#FFFDF5` 白色贴纸外框占用 453 / 2,265 层，造成鼓包外轮廓并挤压五官与躯干细节。
4. **44×44 整数坐标与 35 层上限**：整数对齐导致细小五官偏移，35 层扣除白边后实际有效造型不足 28 层。
5. **UI 视觉占比挤压动物主体**：旧版商店卡片动物包围盒占比仅 21.9%（实际面积 ~11%），战斗动物高度仅 6.5%–7.9%，被厚重 `Lv` 底板与大号攻血徽章喧宾夺主。
6. **旧盲审相对打分失效**：旧盲审仅对比 `v4 vs v3`，未对照商业精品基准，也未在真实游戏尺寸与双底色下审查轮廓与五官。

---

## 交付件 2：生图渠道、扩展官方图元、拟合路线、精度与预算实验结论

### 2.1 生图渠道审计（A2 快速熔断原则）
- **Codex 原生生图**：当前运行在 Antigravity 虚拟环境，不适用。
- **ChatGPT 网页端 GUI**：无头 VM 无登录会话，遵循 A2 单次快速熔断原则（不绕过登录/验证），保留长期降本潜力。
- **OpenAI Image API**：环境未配置 `OPENAI_API_KEY`，不可用。
- **主用渠道（Antigravity 内置 `generate_image`，实测模型 `gemini-3.1-flash-image`）**：锚定 `master_beaver_v1` 与 `master_otter_v1` 作为风格参考，成功稳定产出全库 **68 / 68** 统一绘本风精品原画。整条拟合管线对生图渠道 100% 解耦，随时可无缝切入 ChatGPT Images 2.6（`gpt-image-2.6-sunburst`）或手绘稿。

### 2.2 官方内置图元库扩展实测（A4.1）
- 证据：`art_work/probes/verified-primitives.json`、`verified-primitives-sim.png`。
- **17 / 17** 候选图元在 Beyond Simulator 实测染色、旋转、非均匀拉伸、镜像与透明叠加零报错通过（基础 6 个 `100001..100006` + 11 个纯白可染色高表达图元 `100103, 100157, 100181, 100182, 100186, 106025, 106026, 106055, 106056, 106081, 106084`），同时实测验证 5/5 STH 单轴 3D 旋转剪切用例。
- 关键平台发现：`100002..100006` 禁止写 `imageType`；`100182` 及 `106xxx` 含 9-slice `m_Border`，必须强制使用 `Enum.ImageType.Basic`。
- **全库 68 项图元结构突破**：`100002` 圆/椭圆占比由旧版 **90.77% 降至 71.52%**（2,140 / 2,992），**28.48%（852 层）**为高表达曲面图元（`100181` 胶囊 17.85%、`100157` 柔圆方 7.35%、`100186` 半圆 1.70%、`106055` 水滴 0.84%、`106084` 弯弧 0.67%、`100182` 宽胶囊 0.07%），厚白边层数由 **453 降至 0**。

### 2.3 拟合路线、坐标精度与预算消融（A4.2–A4.3）
证据：`art_work/experiments/ablation_report.json`。

| 路线 / 配置（`beaver` 实测） | 层数 | Silhouette IoU | Bleed 外溢 | Weighted PSNR | Face ROI PSNR | 结论 |
|---|---:|---:|---:|---:|---:|---|
| **Route A（旧版 v4 手工）** | 35L | 74.16% | 25.37% | 12.21 dB | 8.39 dB | 淘汰 |
| **Route D（SVG 三角化转译）** | 40L | 91.47% | 4.47% | 17.63 dB | 10.65 dB | **证伪淘汰**：40L 下折纸尖角严重，-3.25 ~ -5.7 dB |
| **Route B1（仅 `100002` 椭圆拟合）** | 40L | 96.74% | 0.85% | 20.58 dB | 14.69 dB | 次优，曲面贴合弱于 B2 |
| **Route B2（17 扩展图元 + 配对描边 v6）** | **44L** | **96.59%** | **1.04%** | **21.03 dB** | **14.94 dB** | **胜出定型方案** |
| Route B2 预算对比（35 / 40 / 44 / 48L） | 35–48L | 95.75%→96.65% | ~1.0% | 20.67→21.22 dB | 14.71→15.27 dB | **44L 为画质/控件预算最优拐点**（48L 增益仅 +0.19 dB 且压缩控件余量） |

- **坐标精度**：由 `44×44` 整数升级为 `canvas = 100`（`[-50, 50]`）浮点坐标，`turtle_portrait_renderer.lua` 自动按 `scale * (44 / canvas)` 等比归一化，零破坏旧资产兼容。
- **离线光栅 vs Beyond Simulator 原生像素一致性**：6 只黄金样板实测 **MAE `0.77–1.15 RGB`（PSNR `36.11–39.22 dB`）**，像素级对齐。

---

## 交付件 3：黄金样板（6 只）与冷留出测试（Holdout Test）记录

- **6 只黄金样板**：`beaver, otter, duck, turtle, cat, giraffe`。
  - 第 1 轮 Gate 2 独立盲审（v5.3 非配对描边）被打回后，彻底重构为 **v6 配对描边结构化拟合**（每个有机部件同步铺设深色 `+2T` 描边底图元与彩色填充图元）。
  - 针对 Owner 在 Gate 2 审片提出的两个精准意见（“部分动物偶发漏眼”、“小猫做得一般般”），升级至 v6.4/v6.5（双路径深色+彩眼检测与 Z 顶层保底、长尾段数 `<=4` 封顶释放奶白口鼻与粉鼻头预算），目检复验全部闭环。
- **两轮盲测冷留出验证（零手工改图元、零针对调参）**：
  - **Holdout #1 `hedgehog`**：Gate 2 R2 独立盲审 **8.1 / 10**（Silhouette IoU `96.2%`），零手工修图。
  - **Holdout #2 `penguin`（完全未污染冷启动验证）**：原画生成 → 自动拟合（耗时 **`7.16 s`**，0 行手工修改）→ Silhouette IoU **`97.9%`**，Gate 2 R2 独立盲审 **7.4 / 10**，整轮盲审 10/10 全项通过（详见 [v5-gate2-blind-review.md](v5-gate2-blind-review.md)）。

---

## 交付件 4：全库 68 项动物/召唤物与 38 项食物/装备统一验收结果

- **统一图鉴**：[turtle-v5-atlas.png](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/media/turtle-v5-atlas.png)（106 项全部统一至深棕描边绘本风格，`Sticker Rim (#FFFDF5): 0 / 106`）。
- **全库 68 项拟合指标总览**（`art_work/rollout/all_68_summary.json`）：
  - 动物数量：**68 / 68**（60 普通动物 + 1 稀有 `sloth` + 7 召唤物），全部 `44L`、`canvas = 100`、`no_auto_rim = true`。
  - 平均 Silhouette IoU：**95.11%** | 平均 Bleed：**1.46%** | 平均 Weighted PSNR：**20.17 dB** | 平均 Face ROI PSNR：**13.83 dB**。
  - 漏眼审计：**0 / 68**（`missing_eye_count = 0`）。
  - 批次目检纠偏：首批全量后人工审片定位 6 只弱项（`tiger, leopard, monkey, flamingo, deer, bee`），经 v6.5 连通剪影不变量与条纹/深腔防溢出加固后全部通过目检。
- **38 项食物与装备风格统一**：清除 `src/autopets/art_turtle_items.lua` 全部 **143 层**旧厚白边（文件体积 `37.3 KB -> 31.6 KB`），`make_sticker_lookup` 审计确认全库 `106/106` 零白边注入。
- **Gate 3 独立最终盲审结论**（[v5-gate3-blind-review.md](v5-gate3-blind-review.md)）：
  - 匿名全库图鉴盲评：**新版 v5/v6 `8.5 / 10`（商业可发售） vs 旧版 v4 `5.4 / 10`（退回）**。
  - 7 组易混淆物种对（`rat/dirty_rat`、`cricket/zombie_cricket`、`fly/zombie_fly`、`duck/swan/chick`、`tiger/leopard/cat`、`dog/ox/horse`、`fish/dolphin/shark/whale`）：**7 / 7 PASS**。
  - P1 阻断项：**0**；非阻断 P2 微调建议 4 项（`spider` 腿部可更展开、`badger` 眼部对比、`turkey` 头部明度、`cricket` 触角高光）已如实记录，不阻断发售。

---

## 交付件 5：真实游戏尺寸前后对比截图（商店 / 编队 / 战斗 / 移动端 / 图鉴）

全部截图由 Beyond Simulator 在真实控件树与官方精灵缓存下实绘产出（位于 `docs/evidence/v5-gate3/`）：
- **商店与 5 宠编队（1600×900 前后对比）**：[gate3_compare_shop_1600x900.png](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/v5-gate3/gate3_compare_shop_1600x900.png)（商店卡片动物包围盒占比 `21.9% -> 35.7%`，统一无白边食物，通透 `Lv` 标签与清晰攻血徽章）。
- **5v5 黄金样板战斗（1600×900 前后对比）**：[gate3_compare_battle_1600x900.png](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/v5-gate3/gate3_compare_battle_1600x900.png)（战斗动物高度 `7.9% -> 11.5%` / 面积 **`2.16×`**，焦糖橘 `Atk` 徽章强化赤陶底色对比度，`PerkTag` 避让动物耳朵）。
- **5v5 非黄金全图鉴远征队实战（1600×900）**：[gate3_diverse_5v5_battle.png](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/v5-gate3/gate3_diverse_5v5_battle.png)（`penguin, hedgehog, tiger, peacock, shark` vs 镜像敌方 `dragon, whale, sloth, zombie_cricket, bus`）。
- **移动端 1280×720 商店与战斗前后对比**：[gate3_compare_mobile_1280x720.png](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/v5-gate3/gate3_compare_mobile_1280x720.png)（文字、经验圆点、攻血数字零裁切、零重叠）。
- **图鉴第 1 页 & 第 2 页（1600×900 前后对比）**：[gate3_compare_petpedia_beaver_otter.png](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/v5-gate3/gate3_compare_petpedia_beaver_otter.png)（全页 12 项相邻动物 100% 统一新风格，零新旧混搭）。

---

## 交付件 6：控件预算账本、运行期性能与包体体积变化

| 指标 | 旧版基线 (`9459f58`) | 平台上限 / 项目红线 | 新版冻结候选实测 | 状态 |
|---|---:|---:|---:|---|
| 单 UI 组控件总数 | 850 | 1,000 / `<= 920` | **915 / 1,000**（余量 85，置换移除 10 个冗余 `HpRim`） | PASS |
| 单容器最大直接子控件 | 36 | 60 / `<= 48` | **45 / 48**（44 图层 + 1 FlashOverlay） | PASS |
| 共享肖像池总层数 | 433L (`11×35+2×24`) | 差异化池配额 | **508L**（`6×44 + 4×40 + 1×36 + 2×24`） | PASS |
| `turtle_art_pkg` 脚本大小 | ~112 KB | 400 KB / `<= 320 KB` | **163,404 B（159.57 KB）** | PASS |
| `turtle_engine_pkg` 脚本大小 | ~291 KB | 400 KB / `<= 320 KB` | **297,881 B（290.90 KB）** | PASS |
| `turtle_client_pkg` + 入口 | ~127 KB | 400 KB / `<= 320 KB` | **102.05 KB + 28.38 KB** | PASS |
| 多脚本 Lua 总大小 | ~530 KB | `<= 800 KB` | **592,797 B（578.90 KB）** | PASS |
| 冻结候选 `.gil` 包体 | ~3.4 MB | 20 MiB / `<= 4 MiB` | **3,656,680 B（3.49 MiB）** | PASS |
| 10 单位 44L 满编动效（120 帧） | — | 仅写父容器 / `<16.67ms` | **2.81 写入/帧/单位**（`0` 层重建），**avg `2.36 ms` / p95 `5.66 ms` / max `11.66 ms`** | PASS |

---

## 交付件 7：单一冻结候选 GIL 与多维验证回执

- **冻结候选 GIL**：`build/super-auto-pets-v5-art-candidate.gil`
- **精确字节数**：`3,656,680 B`（`3.49 MiB`）
- **精确 SHA-256**：`6d78fb707beedead11bd24c7752fef2065da3b40b9239500cae3a21e20a8302f`
- **对应冻结代码 Commit**：`500438f4d9dc4cf4007fbe4e378ecfa3dc5750dd`（`feat/art-v5-breakthrough`）
- **自动化验证全绿**：
  - `sh scripts/check-turtle.sh --fast`：`SAP_TURTLE_RESULT=passed`（Lua 5.4 & Lua 5.3 全套逻辑与美术单测、11/11 原生布局测试、16 种子规则摘要字节一致 `447316b8` — **确认零规则/数值/协议改动**）。
  - `verify-turtle-native.mjs` 原生装配与 Lua 5.3/5.4 读回：`TURTLE_READBACK_OK modules=25 client=13 pets=60 rare=1 tokens=7 foods=27 perks=11 art=106`。
  - MCP `checkClientScripts`（直接校验冻结 GIL）：**`errors = 0, warnings = 0, totalProblems = 0`**。
  - `verify-turtle-v4-sim.mjs --gil build/super-auto-pets-v5-art-candidate.gil`（`MILIASTRA_ALLOW_LIVE_WRITE=0`）：**`ok: true`, `textDefects: []`, `assetWarnings: 0`**（覆盖竞技场 / 1v1 好友对战 / 8 人联机房间三模式 + 拖拽/换位/战斗播放/106 项图鉴）。

---

## 交付件 8：轻量可复用美术生产规约与资产追踪清单

- **生产规约**：[docs/ART_PIPELINE.md](../ART_PIPELINE.md)（包含 17 个已实测官方图元白名单与平台约束、统一风格提示词模板、单只/批量拟合与 Lua 发射 CLI、预算红线与验证命令）。
- **单份轻量资产清单**：[art_work/asset_manifest.json](../../art_work/asset_manifest.json)（记录全部 68 项动物/召唤物的设计稿 SHA-256、生图模型、拟合路线、图层数、量化指标、Lua 落点与 Gate 3 验收状态，未建设独立重型数据库）。

---

## 交付件 9：官方真机 / 客户端未实测项清单（严禁以模拟器冒充真机）

以下验证受限于当前无头云端虚拟机环境，**尚未在官方千星奇域编辑器及官方 PC/移动端真机客户端完成实测**，须由 Owner 在导入 `build/super-auto-pets-v5-art-candidate.gil` 后逐项签收：

| 编号 | 官方客户端待实测项 | 验收重点 | 当前状态 |
|---|---|---|---|
| **RC-1** | **官方编辑器导入与无损保存** | 导入 `build/super-auto-pets-v5-art-candidate.gil`（SHA-256 `6d78fb70...`），确认 915 控件、6 张联机节点图、22 个 `AP_*` 信号与 4 份 Lua 脚本无报错解析 | **待官方实测** |
| **RC-2** | **11 个扩展官方图元真机渲染一致性** | 在官方 PC 与手机端实测 `100103, 100157, 100181, 100182, 100186, 106025, 106026, 106055, 106056, 106081, 106084` 的 `Enum.ImageType.Basic` 比例缩放、染色与敌方水平镜像（确认无 9-slice 拉伸变形或发黑） | **待官方实测** |
| **RC-3** | **商店拖拽、换位、合并与召唤动效真机体验** | 实机执行拖拽买卖、编队换位、升级合并、阵亡召唤（`bus / bee / ram / zombie_cricket / zombie_fly`）与 5v5 战斗播放，核查帧率稳定性与无残影/图层截断 | **待官方实测** |
| **RC-4** | **移动端异形屏 / 刘海屏与多分辨率适配** | 在真实 iOS / Android 设备检查安全区、商店卡片触控热区、1280×720 及高刷屏下 `Lv` / `Atk` / `Hp` / `PerkTag` 清晰度 | **待官方实测** |
| **RC-5** | **多人联机（1v1 / 8 人房）端到端回归** | 验证多人匹配、回合同步与战斗表现一致（本次未改联机协议与规则，仅做真机烟雾确认） | **待官方实测** |
