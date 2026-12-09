---
id: TASK-67
title: Turtle Pack · 首发原生动物缺陷收口
status: In Progress
assignee: []
created_date: '2026-12-05 02:11'
updated_date: '2026-12-09 05:40'
labels:
  - art
  - qa
  - delivery-verify
  - epic-visual-quality
milestone: m-5
dependencies: []
references:
  - docs/ART_PIPELINE.md
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/143'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/145'
  - 'https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/pull/207'
type: bug
ordinal: 52000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
按 Standard REASONS Canvas 从生产 Lua 收口六项 Owner 美术反馈，保留原生图元和现有肖像池。完整七维见任务正文。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 六项反馈逐项以固定背景变量、Alpha、消融和独立复审给出结论。
- [x] #2 双档隔离 GIL 与 Beyond Simulator 验证通过，官方客户端状态单独记录。
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 对账（develop fcfa9f0）：#143 a1f5dce 六原生资产双独审、两候选、模拟器及原 AC1/2 已通过；#145 确认 ID；#207 进一步重制水獭。Canvas 明示官方证据与原始记录中的同包复验仍欠，保留现有 AC，补真实缺证。
<!-- SECTION:NOTES:END -->

## REASONS Canvas · Standard

Design-Version: v3.0.0

### R — Requirements

修复水獭头部与耳部漏缝、尾爪尖折和嘴角，企鹅头冠、翼、腹及脚边，脏老鼠面部与尾部，蛇嘴与身体接合。猛犸象依据原稿精修物种结构。火鸡复核正常红色肉垂，仅修确证的下颈折角。覆盖适用的大厅、商店、阵容、战斗、图鉴和召唤物预览。

### E — Entities

生产 Lua 是历史水獭、脏老鼠和蛇的依据。企鹅、猛犸象和火鸡保留已归档原稿和锚点，校准后的拟合数据、清单哈希和生产 Lua 同步复核。最终 GIL、Beyond Simulator 和官方客户端各有证据。

### A — Approach

固定尺寸和朝向对照草地、浅米色、深色、棋盘及覆盖掩码。用逐层消融定位局部。统一修正离线非对称图元的镜像变换。离线回归重现头部孔洞、尾部孤岛和反射偏差。

### S — Structure

动物定义限于现有分阶 Lua，拟合与溯源沿用 `art_work`，视觉防复发进入现有 Python QA，长期验收规则更新在 `docs/ART_PIPELINE.md`。

### O — Operations

基线 `3adc427fae06a113948a26f6edf7368146ccc432`。Gate 1 独立复审确认以生产图层为主因，允许局部修复。全库 68 项筛查及 8 项定向抽查发现蚂蚁触角、蚊子后足、牛尾端的小型连接缝，实显小于或约一个设计像素，列入后续观察。Gate 2 核对同一候选图、回读、模拟器和双档预算，通过后按 SPDD 同仓 PR 集成。官方客户端由 Owner 复验。

### N — Norms

两档 UI 994 / 996，净新增 0，肖像最多 44 层，直接子控件最多 48，单脚本和总 Lua 分别低于 320000 B 和 800000 B。维持共享肖像池、父容器动画和差量写入。

### S — Safeguards

沿用原生图元。隔离构建 `MILIASTRA_ALLOW_LIVE_WRITE=0`。历史资产缺失的原稿和哈希按原状态保留，官方客户端结果和正式上线由 Owner 确认。

## 两道独立复审

基线 `3adc427fae06a113948a26f6edf7368146ccc432` 经实际隔离 GIL 复跑。相同几何在草地绿、浅米色、深色、棋盘和 Alpha 上保留相同覆盖。水獭漏底在草地更显眼。生产槽位实际容量检查未发现截断，Beyond 大厅复现了原有的水獭头部漏缝和左向企鹅尖折。Owner 原实测截图及原导入包身份待回填。

| 资产 | Gate 1 定因 | Gate 2 工程结果 |
| --- | --- | --- |
| 水獭 | 第 9、11 层形成面耳间的封闭孔，另有尾尖、前爪及脚部配对中的尖折 | 调整局部描边和填充。400² 的头部封闭孔由 43 像素变为 0。尾弯的开放空间保留。 |
| 企鹅 | 原稿头顶和翼缘平顺。拟合层交界形成顶凹、破翼、腹侧尖片及脚边斜条 | 对原稿校准头冠、翼腹和脚部层。轮廓 IoU 由 0.9574 到 0.9810，QA 通过。 |
| 脏老鼠 | 第 27 层单层消融移除 197 像素粉色飞片。右眼、鼻吻交界另有 27 像素封闭孔，尾节描边和填充分离 | 删除飞片并收口面部及尾节，新肖像一处连续主体。专用召唤预览回读实际绘制 43 层。 |
| 蛇 | 生产第 5、10、17、22 层叠出嘴右角块，颈部及盘身有不自然的搭接 | 收圆吻部与颈部并整理盘身接合，保留舌部和嘴线。 |
| 猛犸象 | 已记录原稿具有长鼻、双弯象牙、肩背毛发和落地足，生产拟合压扁了这些结构 | 结构精修沿用 44 层。加权 PSNR 18.93 到 21.83，轮廓 IoU 0.9532 到 0.9151，bleed 0.0156 到 0.0069。原门禁通过，并独立目视复核结构。 |
| 火鸡 | 红色肉垂与原稿物种特征相符。问题限于下颈两层的局部凸折 | 保留红色及头部表达，仅校准第 11、24 层。原门禁通过。 |

Gate 1 批准局部施工。以生产 Lua 复查全部 68 项，多背景重点复查海龟、大鼠、象、公鸡、河狸、鳄鱼、龙、鲸。小幅触角、后腿、尾穗贴合问题留作美术 Backlog，当前圈定的严重异常集中在反馈资产。确认共享问题位于离线镜像，非对称图元需在旋转后反射世界 X。未触及生产渲染器。Gate 2 独立复核了前景、Lua、溯源、准备和战斗时槽位容量，以及两档 GIL 与 Beyond 记录。工程通过的美术提交为 `a68b4e367f5b080b284c5508c799c95bb3f0e598`，树为 `9e4a6ad0dbd82b7c13a9bbb7f7eb0c1ed23ba754`。

- [固定多背景与手机设计尺寸](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/task-67-portraits-1280x720.webp)
- [PC 设计尺寸与双朝向](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/task-67-portraits-1600x900.webp)
- [68 项影响面拼图](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/task-67-roster-68.webp)
- [基线与候选同位置 Beyond GIL 截帧](https://github.com/Primostone-Battlegrounds/Super-Auto-Pets/blob/dae147f2008ddc78652aec5ea51193f8be994725/docs/evidence/task-67-gil-portraits.webp)

工程复验由 `python3 tests/art/test_art_pipeline_qa.py`、`sh scripts/check.sh`、`tests/native/verify-turtle-native.mjs` 的 `--solo` 与 `--with-friend` 两档及 `scripts/verify-turtle-v4-sim.mjs` 执行。两档 UI 994 / 996，直接子控件 45，肖像最多 44 层。总 Lua 分别为 721057 / 789843 B，均比同档基线增加 29 B。两档最大单脚本分别为 267980 / 270502 B。

## Owner 官方客户端复验

用 `develop` 同一次 Game delivery 提供的 GIL 和构建回执，在获授权隔离副本导入。记录 GIL SHA-256、启动日志 buildId、客户端版本、设备和截图。手机先拍绿色大厅水獭和左向企鹅，再拍同资产图鉴格与详情。打开大鼠详情和脏老鼠召唤预览，核对小尺寸眼鼻、尾节及飞片。核对蛇嘴和舌头、猛犸象鼻牙和落地足、火鸡颈与肉垂。通过商店、阵容到战斗确认角色和召唤物朝向、换位与复用。PC 重跑重点视图与首发模式的完整操作。原版同版轨迹验收与官方 PC、手机、首发模式范围的交付门禁仍需完成。好友 1v1 是可选构建，纳入发布时另做官方多人验收。
