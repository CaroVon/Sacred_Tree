# 本轮汇报 2026-12-22-1

## 结论
- 11 张票全部做完、全部合进 `cycle/2026-12-22-1`，没有跳过。全量测试 202 个，0 失败。
- **平衡验收没过（硬性规则 2）**：calibrate real 60 的平均通关率 56.4%，流派差 18.3pp；balance_sim any 是 62.5%。比基线好（流派差 28.3 → 18.3pp），但还没达标。**本分支在校准票完成之前不能合进 main。**
- 界面上的显示问题基本修完：地块图例、集市价格、卡死提示条、右栏重影、手牌扇形，复测都确认改好了。
- 玩家的头号死因还是早期卡死（空芽点 0）。复测只有 2/5 局有效，样本不够。
- 要你处理：DeepSeek 和 MiniMax 都返回 402（余额不足），需要充值。这次试玩改走 opencode-go，生图票本轮没有做。

## 本轮做了什么
| 票 | 内容 | 状态 |
|---|---|---|
| sync-make-cards-372da71 | make_cards.py 同步 372da71 手改的 .tres，新增 `--check`（只比对、不写盘） | 已合并，165/165 |
| sealcoin-legend | 封金匣升为传说（稀有度 2、6 养分），新增「复利」：牌在场时释放 ×(1+0.1×养分，最多算 20)；make_cards 加 `--only`；收获改成先释放再加养分，实际释放等于预览 | 已合并，175/175，**改了规则，需校准** |
| tree-full-no-loss-prune | 手牌全部打不出时，每回合第 1 次修剪剪下的牌本回合就能再打；修剪推荐优先「剪完能打满」「能长分叉」；bot 跟着改 | 已合并，174/174，**改了规则，需校准** |
| auto-pulse-ghost-label | 去掉右栏的重复灰字；连续脉动的说明改成衬纸，放进正常布局；教学气泡不再压住「下次脉动预计」 | 已合并 |
| stuck-banner-condense | 卡死提示条缩成一行推荐，其余出口放进悬停；同一季第一次卡死显示琥珀色，再次卡死显示红色 | 已合并（集成时已和上一票的 live/fork_room 文案合在一起） |
| market-price-legibility | 集市每张牌下面加独立价签（18px，对比度 12.2:1）；买不起时价签字变土红色，牌面不再调淡 | 已合并 |
| playtest-provider-preflight | playtest.py 开跑前先预检额度（402 退出码 2）；delegate.py 区分额度错误和临时错误，额度错误不重试；查清截图工具不出图的原因（--headless 不出帧、相对路径） | 已合并，test_agents 12/12 |
| land-legend-and-glossary-fix | 年地图的地块说明改成一行色块图例；名词解释里地块、印记两条改成从数据生成，删掉过时的「繁茂」 | 已合并 |
| early-report-leftovers | 悬停和图鉴里的大数改用 Pulse.big()；修正「接上后不再计分」的文案；补上 22 件器物的图标；未解锁流派加说明；新手指导 8 条逐条核对 | 已合并，核对表见 `early_report_leftovers.md` |
| preview-number-unify | 放牌预览改用扣掉出牌费后的养分（原来高估，例如 60 实际只有 51）；悬停、浮字、右栏三处数字一致；新回合因末梢成熟引起的数字跳变会单独提示 | 已合并 |
| hand-fan-readability | 手牌扇形上移，每张至少露出 40%；牌名常显（约 17.5px）；reduce_motion 时不播过渡动画 | 已合并，202/202 |

## 未通过或跳过的票
- **legend-gap-calibration**：拆成两半。2a（封金匣升为传说）就是上表的 sealcoin-legend，已完成。2b（calibrate real 120，有传说和无传说两种模式都跑）没做，你已拍板放到单独的票。
- **art-redo-remaining-19**（重画 19 张 REDO 图）：没进本轮的实现列表。MiniMax 现在返回 402，本轮也没法生图。
- 没有票在测试关卡被打回。

## 测试与平衡（和 baseline.md 对比）
| 项目 | 基线 | 本轮集成后 | 验收线 |
|---|---|---|---|
| 单元测试 | 165 / 0 失败 | **202 / 0 失败** | 全过 |
| balance_sim any（200 局） | 66.5% | 62.5% | 35–55% ✗ |
| calibrate 平均 | 52.9% | 56.4% | — |
| 流派差 | 28.3pp | **18.3pp** | ≤15pp ✗ |
| wood | 65.0 | 65.0 | |
| gear | 60.0 | 58.3 | |
| forge | 58.3 | 53.3 | |
| star | 48.3 | 58.3 | |
| coin | 45.0 | 55.0 | |
| mirror | 56.7 | 58.3 | |
| seal | 36.7 | 46.7 | |

- 输出里没有 SCRIPT ERROR 或 Parse Error。ui_smoke（1 easy）通关，play_harness 种子 1/2/3 都以 @@END 结束。
- 卡死修剪和复利把 seal、coin、star 抬了约 10pp，流派差缩小了，但平均通关率涨了 3.5pp。
- 现在 wood 65.0% 偏高，seal 46.7% 是最低。forge 有 9/60 局停在第 1 年天灾。
- 每份数据只有 60 局，噪声约 ±6pp。

## 代码审查
结论是批准，有两条 minor：
1. `game/core/sim/bot.gd:657` 和约 693 行：bot 估算修剪能得多少养分时用的是 `compost_extra()`，规则里用的是 `_prune_compost_extra()`。疏枝送的那次修剪本来没有堆肥桶加成，bot 会多算，可能剪错位置，校准数据会略有偏差，但规则本身没错。修法：把它改成公开方法，bot 也用同一个。**建议在校准前修掉。**
2. `game/core/run_state.gd:776`：复利、卡死修剪、疏枝、芽点价格 5→4 都还没通过七流派校准。合进 main 之前必须先完成校准票。

测试关卡还记了两条：
- 卡死计数（`stuck_alert.observe`）没写进存档。中途读档后，第二次卡死又会显示琥珀色。只影响颜色。
- 集市价签买不起时的虚线框偏淡，目前主要靠字色区分。

## 试玩对比
| | 基线 | 改后 |
|---|---|---|
| 有效局 | 0/5（DeepSeek 402） | 2/5（newbie 评分 3，impatient 评分 4） |
| 死因 | — | 两局都死于卡死判负，不是分数不够（newbie 第 1 年第 4 季 1135/1400；impatient 第 1 年第 1 季 68/87） |

基线 Top 问题现在的情况：
1. 右栏灰字重影：已解决
2. 集市价格看不清：已解决
3. 卡死提示太长、早期卡死：提示缩成一行了，**早期卡死还在**
4. 地块说明太密：已解决
5. 模拟试玩链路不通：已修通，但 3 局中途模型调用失败

改后 Top 5：
1. 早期卡死（空芽点 0）还是死因，新手看不懂提示。注意：文本试玩看不到提示条。
2. 修剪、疏枝、移栽的后果不直观，玩家想知道剪一次能赚回多少。
3. 试玩样本不够，casual、explorer、optimizer 要补跑。
4. 有两处疑似和实际行为不一致，可能是模型理解错了，要核实：「剪下的牌本回合可再打」；impatient 说重复修剪同一位置，每次都是 11→13。
5. 名词还是难懂：藤嫁接、末梢和末端混用、流出。

## 关键截图
- 改前和改后的整体画面：`docs/cycles/2026-12-22-1/shots/{season,map,market,menu}.png` 和 `docs/cycles/2026-12-22-1/shots_after/{season,map,market,menu}.png`，可读性图在 `shots_after/read/`
- 卡死提示条：`shots/stuck_banner_1_amber.png`、`shots/stuck_banner_2_red.png`
- 右栏重影和教学气泡：`shots/auto_label_before.png`、`auto_label_after.png`、`auto_label_after_armed.png`、`auto_label_tutorial_bubble_before_after.png`
- 集市价签：`shots_market_price/{before,after}_{sap30,sap5}.png`
- 地块图例：`shots/map_land_legend.png`；手牌扇形：`shots/season_hand_fan.png`
- 预览口径：`shots/preview-number-unify/`

## 成本账单（usage.jsonl，171 条）
| provider / model | 调用次数 | 失败 | 累计耗时 | token |
|---|---|---|---|---|
| opencode / opencode-go/deepseek-v4.1-flash | 170（试玩 168：改后复测，含 1 次预检；盘点 2） | 3 | 约 2280 s | 没记录 |
| opencode / opencode-go/kimi-k3 | 1（异构评审） | 0 | 49 s | 没记录 |
| deepseek（直连）、minimax | 0（都返回 402） | — | — | — |

- opencode 返回的结果里没有 token 字段，所有条目的 prompt_tokens 和 completion_tokens 都是 null，所以 token 量没法统计。下一轮要在 delegate.py 里补上估算（比如按字符数折算）。
- Claude 子 agent 的用量不写进 usage.jsonl，所以不在这张表里。

## 下一轮建议
1. **校准票（阻塞合入 main）**：先修 bot 堆肥桶口径那条 minor，再跑 calibrate real 120（有传说和无传说两种模式）。方向是只靠目标梯度把整体压低约 5–8pp，收紧 wood，抬高 seal，不压乘法叠加。数值都改在 make_cards.py 里，改完跑 `--check`。
2. **早期卡死设计票（需拍板）**：比如第 1 年第 1 季不因卡死判负、放宽卡死判负的回合数、首次卡死免费给一次腾挪。改完要重新校准。
3. 修剪、疏枝、移栽按钮加一行后果摘要（例如「脉动 −7，+1 养分」），并核实「本回合可再打」和「11→13」这两处。
4. playtest.py 加每局超时，中途被中断也要写 summary；补跑 casual、explorer、optimizer。
5. 充值 DeepSeek 和 MiniMax 后，做 art-redo-remaining-19 和封金匣的传说立牌。
5. 清理：本轮测试留下的 worktree 目录 C:/Users/ZYF/AppData/Local/Temp/claude/s/754682279366/scratchpad/wt 删不掉（Permission denied），需要手动删除。
