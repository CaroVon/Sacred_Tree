# 基线测试（cycle/2026-12-14-1，未改代码）

- 单元测试：136 tests, 0 failed（含 test_parity::test_matches_prototype 通过）；输出无 SCRIPT ERROR / Parse Error / ERROR:
- balance_sim planner real any 200 局：通关 133/200 = 66.5%（超出 35–55% 验收线）
- 各流派 60 局：wood 58.3%、gear 50.0%、forge 51.7%、star 61.7%、coin 38.3%、mirror 51.7%、seal 41.7%
  - 极差 star 61.7 - coin 38.3 = 23.4pp（超出 15pp 线）；wood、star 超 55%
- play_harness random 种子 1/2/3：均以 @@END 结束，进程退出码 0，无报错（均在第1年春季败北，属随机策略正常）
- 未做 ui_smoke、diff 审查（基线，无改动）
