---
id: TASK-67
title: Turtle Pack · 首发原生动物缺陷收口
status: In Progress
assignee: []
created_date: '2026-12-05 02:11'
labels:
  - art
  - qa
dependencies: []
references:
  - docs/ART_PIPELINE.md
type: bug
ordinal: 52000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
按 Standard REASONS Canvas 从生产 Lua 收口六项 Owner 美术反馈，保留原生图元和现有肖像池。完整七维见任务正文。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 六项反馈逐项以固定背景变量、Alpha、消融和独立复审给出结论。
- [ ] #2 双档隔离 GIL 与 Beyond Simulator 验证通过，官方客户端状态单独记录。
<!-- AC:END -->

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
