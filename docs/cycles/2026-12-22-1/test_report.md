# 测试报告 cycle/2026-12-22-1

结论：不通过（平衡验收未达标）

- 单元测试：202 个，0 失败；无 SCRIPT ERROR / Parse Error（仅退出时的资源泄漏警告）
- ui_smoke 1 easy：退出码 0，无脚本错误
- play_harness random 种子 1/2/3：均以 @@END 结束，无崩溃
- balance_sim 200 局 any：125/200 = 62.5%（验收线 35-55%，偏高）
- calibrate real 60：平均 56.4%，最高-最低 18.3pp（验收线 ≤15pp）
  - wood 65.0 / gear 58.3 / forge 53.3 / star 58.3 / coin 55.0 / mirror 58.3 / seal 46.7
  - 偏高：wood（65.0）；偏低：seal（46.7）。forge 在 1-天灾 即止步 9 局。

调优建议：整体下调约 5-8pp（目标梯度略升，不压制乘法叠加）；wood 收紧，seal 增强。
未做 diff 逐行审查。
