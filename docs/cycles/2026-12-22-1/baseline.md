# 基线测试 2026-12-22-1（分支 cycle/2026-12-22-1）

- 测试：165 tests, 0 failed（含 test_parity 通过）。无 SCRIPT ERROR / Parse Error；仅有退出时资源泄漏的 ERROR（可忽略）。
- balance_sim 200 局 planner real any：133/200 = 66.5%（高于 35–55% 线）。
- calibrate.py real 60：
  - wood 65.0%、gear 60.0%、forge 58.3%、star 48.3%、coin 45.0%、mirror 56.7%、seal 36.7%
  - 平均 52.9%，最高-最低 28.3pp（超过 <=15pp 线）。wood/gear/forge/mirror 偏高，seal 偏低。
- play_harness random 种子 1/2/3：均以 @@END 结束，退出码 0，无脚本错误（均在第1年春季败）。
- 结论：功能基线通过，平衡验收不通过（流派差 28.3pp，any 66.5%），与待办中「本轮校准不合入」一致。
- 建议：压低 wood/gear/forge/mirror，抬高 seal；改数值请改 make_cards.py 后重跑。
