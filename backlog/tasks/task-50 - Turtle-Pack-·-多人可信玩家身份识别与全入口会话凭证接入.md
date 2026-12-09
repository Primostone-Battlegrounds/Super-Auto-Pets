---
id: TASK-50
title: Turtle Pack · 多人可信玩家身份识别与全入口会话凭证接入
status: In Progress
assignee: []
created_date: '2026-12-01 19:39'
updated_date: '2026-12-09 05:40'
labels: []
dependencies:
  - TASK-48
  - TASK-49
ordinal: 41000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Design-Version: v2.0.0

攻克千星奇域多人环境下客户端 Lua `ServerSignal` 仅携带关卡实体来源（`signalSourceEntity == stage`）的身份识别问题：
- 服务端 `_GSTS_AP_GameLobby` 基于在场可信玩家实体为每位玩家分配永久槽位 `AP_AuthSlot`（`1..15`）并独立签发 62-bit 随机能力凭证 `(AP_TokA, AP_TokB)`、会话 `AP_SessionEpoch` 及有效期 `AP_TokExp`（全部存于服务端私有 `sync=false` 自定义变量），通过原生定向信号 `client:AP_SessionToken(targetPlayer, ...)` 仅投递给目标玩家。
- 新增统一鉴权上行入口 `AP_AuthAction`，由 `_GSTS_AP_GameLobby` 校验 `(tokA, tokB, epoch, expiry)` 后将可信发起者统一接入全部 5 个入口：
  - `AP_AudioBgm` 与 `AP_StageExit` 直接对已认证玩家实体执行（零跨图跳数，多人硬拦截 `AP_StageExit`）；
  - `AP_GameChooseMode`、`AP_DuelRequest`、`AP_RoomRequest` 通过服务端私有 `AP_AuthTicket`（永不下发、永不打印日志）无状态打包 `(authTicket, authSlot, origParam)` 转发，消除异步信号队列与同帧多玩家并发下的竞态与串号风险，同时拦截负数内部指令、负数机器人票据与越界标志注入。
- 保留已通过的单人直玩回退路径、原有 16 信号向后兼容性及全套席位隔离/防重放机制。
- 补齐多玩家离线并发与身份隔离回归测试（`tests/native/multiplayer-session-auth.test.mjs`）、GIL 引脚编译回读验证、隔离空白 GIL 原生实验工件及可复用技术规范（`docs/specs/platform/turtle-native-multiplayer-auth.md`）；明确标注官方客户端实机与双真人实测待验项。
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-09 范围对账：#79 8c7fd5d 旧多人凭证及相关原生回归已合，官方多人待验。现产品只维护单人直玩隔离，保留共用回退能力及历史规格。 原联机范围退出版本；TASK-51 依赖该卡，暂缓归档；共用路径由 TASK-48/73 承接，确认反向依赖接续后才可归档。
<!-- SECTION:NOTES:END -->
