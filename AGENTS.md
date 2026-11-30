# 小动物自走棋

- 项目方向见 [产品](docs/PRODUCT.md)，模块接口见 [架构](docs/ARCHITECTURE.md)，验收分层见 [QA](docs/QA.md)。
- 使用 Backlog.md 1.53.0 管理任务、依赖、状态和里程碑。先运行 `backlog instructions overview`，按操作读取对应指引。用 CLI 修改 Backlog。
- 每个执行者使用独立 worktree、短分支和明确文件所有权。PR 指向 `develop`，记录 Work-Item、测试和待验项。当前 PR SHA 的必要 CI 与独立评审均通过后再集成。由未参与该变更实现的子 Agent 评审，并在 PR 记录评审者、完整 SHA、验证和结论。仓库原生保护以 GitHub 的有效配置为准。
- 千星验证使用隔离副本。正式存档、发布和 Owner 桌面需要单独授权。

## SPDD 设计规约

- 按需在 `docs/specs/` 维护 Canvas，详见 [SPDD 治理规约](docs/specs/workflow/spdd-governance.md)。
- 修改已有模块前，查找并按需阅读相关规约，结合真实源码制定方案。
- Lite 默认不新建 Canvas。Standard / Full 有长期设计知识时创建或更新 Canvas。
- 需求或设计变化先明确意图，重大变化先取得必要确认。完成后按语义变化同步相关规约。
- 代码说明实际实现，规约记录已批准的设计意图。发现冲突时，先核实原因再处置。
- 独立评审按需核查相关规约、源码和验证证据的一致性。
