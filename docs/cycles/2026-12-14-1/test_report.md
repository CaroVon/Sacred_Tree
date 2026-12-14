# 验收报告 cycle/2026-12-14-1（tester）

结论：代码层面通过（测试、UI 冒烟、试玩均无错）；数值验收线未达，但 any 通关率与本轮基线一致，判为既有问题而非本轮回归。

环境：tools/godot 的 console.exe 在本机报 CreateProcess 193，改用 Godot_v4.7.2-stable_win64.exe --headless 运行（calibrate.py 写死 console.exe，故改为直接并行跑 balance_sim）。

## 单元测试
165 个测试，0 失败。输出中只有「1 resources still in use at exit」（资源泄漏警告，豁免），无 SCRIPT ERROR / Parse Error。

## 平衡（planner real，1 局=三年）
| 口径 | 局数 | 通关 |
|---|---|---|
| any | 200 | 133 = 66.5%（基线 66.5%，完全相同） |
| wood | 60 | 65% |
| gear | 60 | 60% |
| forge | 60 | 58% |
| mirror | 60 | 57% |
| star | 60 | 48% |
| coin | 60 | 45% |
| seal | 60 | 37% |

对照验收线（35–55%，极差 ≤15pp）：wood、gear、forge、mirror 超 55%；极差 wood 65 - seal 37 = 28pp，超 15pp。
与基线（baseline.md）逐流派对比：wood 58→65、gear 50→60、forge 52→58、mirror 52→57、star 62→48、coin 38→45、seal 42→37。any 完全一致，但流派分布有位移（star -14pp、gear +10pp）。60 局样本误差约 ±6pp，部分是噪声，star 和 gear 的位移值得留意。

## UI 冒烟
ui_smoke -- 1 easy（SHENTREE_SAVE_DIR 指向临时目录）：退出码 0，打完整局（seed 100 WON，第 3 年天灾季），无报错。

## play_harness random（种子 11 / 22 / 33）
三局均以 @@END 结束，退出码 0，无脚本错误。三局均在第 1 年春季输掉（85/87、43/87、85/87），random 本来就弱，只验证不崩。

## 读 diff
- core 改动：落叶（shed）、PORT_PRICE 5→4、Pulse.Context.relief、bot 落叶出口、Rules.help_text。
- 存档兼容：to_dict / from_dict 新增 shed_used、shed_prune，from_dict 用 d.get 带默认值，旧存档可读。
- 未发现空引用或越界问题（仅读 diff，未逐行审 UI 的 reduce_motion）。

## 数值建议
1. seal 偏低（37%）、wood 偏高（65%），极差 28pp，建议下一轮用 calibrate real 150 局确认后再调，优先抬 seal、压 wood 的目标梯度以外的流派收益，不要碰乘法叠加和藤。
2. star 掉了 14pp，若不是噪声，检查落叶或 PORT_PRICE 降价是否改变了 star 的节奏。
3. any 66.5% 高于 55% 上线：这是 baseline 就有的问题，需要设计票处理，不在本分支修。
