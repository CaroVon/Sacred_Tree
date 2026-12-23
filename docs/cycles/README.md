# 迭代轮次

每轮一个目录 `docs/cycles/<日期>-<n>/`，对应分支 `cycle/<日期>-<n>`。
- 前半 `shentree-plan`：playtest.md（基线试玩）、baseline.md（测试基线）、art_audit.md、design.md（设计票）
- 后半 `shentree-build`：test_report.md、playtest_after.md、report.md（汇报）、usage.jsonl（模型调用账单）
总调度（Claude 主会话）在两段之间用中文选择题请作者拍板，作者看过 report.md 后决定是否合进 main。
