# 本轮汇报：cycle/2026-12-14-1

## 结论
- 11 张票全部通过关卡，并用 `--no-ff` 合进 `cycle/2026-12-14-1`，没有跳过任何票。全量测试 **165/165**（基线 136），没有 SCRIPT ERROR。
- **还不能算收尾，有两件事要你定：**
  1. **平衡没验收。** 本轮改了规则（新增落叶出口，bot 也会用）和数值（芽点价格 5→4），但 `calibrate.py real` 没跑成：console 版 exe 在本机报错 193，脚本里写死了这个 exe。用 balance_sim 代测：any 66.5%，流派极差 28pp，两项都超线（基线本来就超）。
  2. **「落叶」重名。** 新加的卡死出口规则和原有的修剪牌「落叶」同名，词条和按钮说的不是同一个东西。名字需要你拍板。
- 试玩：均分 4.0 → 4.5（样本小）。最大的问题还在：4/4 局仍然死于「没有空芽点」。提示和出口都做了，但模拟玩家觉得修剪亏，没有去用。

## 本轮做了什么
| 票 | 内容 | 状态 |
|---|---|---|
| playtest-tool-retry | playtest.py：解析失败带提示重试 2 次，再用正则兜底，仍失败就跳过该步；标出无效局；summary 一定会写出；加了 `--mock-bad-json` | 通过，已合并 |
| bud-counter-last-bud-warning | 左栏常驻「空芽点 N」；放下这张牌会让空芽点变 0 时，提示条切到警告档并给预览牌描红；新增 `RunState.free_buds_after` | 通过，已合并 |
| prune-advice-preview | `RunState.prune_advice()`（只读）；修剪候选格上浮「−脉动 / +芽」标签，标出推荐格；卡死时自动标「推荐修剪」；移栽提示显示空芽点 N→M | 通过，已合并 |
| stuck-relief-rule | 新规则「落叶」：手牌全打不出时，弃 1 张手牌，得 1 养分并多 1 次修剪（每季 1 次，不叠堆肥桶，原型模式下关闭）；加了按钮 [S]；bot 和 play_harness 已接入 | 通过，已合并（命名待定，见审查） |
| art-audit-tool | `game/tools/card_art/audit_art.py`：MiniMax 视觉审图加色彩直方图，默认只出报告；全量 176 张里 131 张判不合格 | 通过，已合并（阈值偏严） |
| art-redo-28-plus-3 | 看过 31 张，重画 12 张，剩 2 张有小瑕疵；删掉了孤立的 standee_seed | 通过，已合并 |
| auto-pulse-to-season-end | 「连续脉动到季末」按钮（`game/ui/auto_pulse.gd`），点第一次先列出还能走的出口；动效服从 reduce_motion | 通过，已合并（集成时补了落叶出口，c169482） |
| terms-and-tutorial-pages | 教程加「树长满了」一拍；结尾总结拆成 3 页；补了 6 个悬停词条和 4 个图鉴词条；help_text 分成 5 组 | 通过，已合并 |
| readability-pass | 主菜单小字加衬底；提示条分两档（HintLevel）；集市卡说明字号自适应，放不下时省略；悬停卡避开光标格 | 通过，已合并 |
| scion-card | 选的是方案 B：芽点价格 5→4，并在三处讲清「末端牌也能加芽点」，加了回归测试 | 通过，已合并 |
| juice-aim-branch-bud-pop | 叶形光标（四种状态）、拖牌时的瞄准枝条、剪后芽点冒出和「+N 芽」、预计分跳动 | 通过，已合并 |

**未通过 / 跳过：** 无。

## 测试和平衡（对比 baseline.md）
| 项 | 基线 | 本轮 |
|---|---|---|
| run_tests | 136/136 | **165/165** |
| any（200 局） | 66.5% | 66.5%（完全一致） |
| wood | 58.3% | 65% |
| gear | 50.0% | 60% |
| forge | 51.7% | 58% |
| star | 61.7% | 48%（−14pp） |
| coin | 38.3% | 45% |
| mirror | 51.7% | 57% |
| seal | 41.7% | 37% |
| 极差 | 23.4pp | **28pp** |

- 各流派都是 60 局，planner real，用 balance_sim 跑的，**不是 calibrate.py**。噪声不小。验收线是 35–55%、极差 ≤15pp，两项都没过。
- ui_smoke（1 easy）、tutorial_smoke 退出码都是 0；play_harness random 种子 11/22/33 都以 @@END 结束。详见 `docs/cycles/2026-12-14-1/test_report.md`。
- 从 terms-and-tutorial-pages 合入起，测试结尾多了「5 ObjectDB instances leaked」警告，来源是新测试 test_tutorial，测试本身都通过。

## 代码审查（结论：不批准，问题都没修）
1. **[major] 「落叶」重名**（`game/ui/glossary.gd:30`）：新规则和修剪牌 `leaf.tres` 同名。玩家悬停「落叶」看到的是牌的说明，和按钮的作用对不上；auto_pulse 的出口说明里，同一行同时用了这两个意思。→ 你定新名字以后，统一改 Rules、help_text、season.gd、run_state 日志、auto_pulse 和 glossary。
2. **[major] 改了规则和数值却没重新校准**（违反硬性规则 2）→ 要么修好 exe 再跑 `calibrate.py real 120`，要么由你确认延后。
3. **[minor] 推荐修剪的养分算多了**（`game/core/run_state.gd:438`）：`_prune_sap` 用的是 `compost_extra()`，应该用 `_prune_compost_extra()`。带堆肥桶、刚用完落叶、只剩送的那次修剪时，标签上的「养分 +X」会比实际多。
4. **[minor] 连续脉动期间没拦操作**（`game/scenes/season/season.gd:1202`）：循环中途可以按 P 去修剪，停下来时给的原因会是错的（「牌桌变了（天灾或事件）」）。→ `_auto_running` 为真时，挡掉修剪、移栽、落叶、选牌和点格。

## 试玩对比（改前 → 改后）
| | 改前 | 改后 |
|---|---|---|
| 有效样本 | 3 局（newbie 5、impatient 3、optimizer 4） | 4 局（casual 6、impatient 3、newbie 5、optimizer 4；newbie 和 optimizer 标为无效局，数据仅供参考） |
| 均分 | 4.0 | 4.5 |
| 第 1 年就输 | 3/3 | 4/4 |
| 死于没有空芽点 | 2/3 | **4/4** |

改后 Top 问题：
1. 【仍在】树满死局。提示、推荐修剪、落叶按钮都在，但模拟玩家认为修剪是「掉几十点脉动换 1 养分」，仍然空转。impatient 原话：「树一长满就变成连续点二十多次『结束回合』」。
2. 【仍在】难度断崖 87→220→550→1400。casual 冬季打出 2154 分，是被卡死的，不是分数不够。
3. 【新】提示条说「集市可以加芽点」，但入口在「树的服务」页签，集市默认停在「牌与器物」页签。
4. 【新，视觉】右侧操作栏叠了一段重影的淡灰文字，是红色提示条的重复；教学气泡压住了「下次脉动预计」框的上沿。
5. 【仍在】放牌预览和「预计 +X」两处数字口径不一致（44→52 对 +55）；新手还是分不清末梢和枯萎。

已改善：提示条醒目了；主菜单小字读得清了；集市卡不再溢出；悬停卡不再挡住牌桌中心；教程结尾拆短了。

工具问题：explorer 跑到 900s 总超时被中断，没有数据；第一次 5 局因为 exe 报错 193 全部无效，改用临时副本才跑通。

## 关键截图
- `docs/cycles/2026-12-14-1/shots/bud_warn.png`（封死警告）
- `docs/cycles/2026-12-14-1/shots/prune_advice_prune.png`、`prune_advice_prune_hover.png`（修剪推荐）
- `docs/cycles/2026-12-14-1/shots/readability_before_*.jpg` / `readability_after_*.jpg`（可读性前后对照）
- `docs/cycles/2026-12-14-1/shots/juice-aim-branch-bud-pop/`（瞄准枝条、芽点冒出、光标）
- `docs/cycles/2026-12-14-1/shots_art_redo/board.png`、`market.png`（重画后的美术）
- 改后试玩截图在临时目录 `C:/Users/ZYF/AppData/Local/Temp/st2/`，没有入库，重影问题看这里的 season.png 和 season_hint_stuck.png。

## 成本（汇总 usage.jsonl，共 833 条）
| provider / model | 调用次数 | 输入 tokens | 输出 tokens | 用途 |
|---|---|---|---|---|
| deepseek / deepseek-flash | 650 | 1,291,105 | 313,380 | 试玩 635 次，问卷 14 次，scion 文案 1 次 |
| minimax / MiniMax-M4 | 182 | 225,326 | 115,632 | audit_art 审图 |
| opencode / kimi-k3 | 1 | 未记录 | 未记录 | 设计票异构评审（1 次，远低于上限） |

MiniMax 重画 12 张图的 image-01 调用没有记进 usage.jsonl。Claude 自身的用量也不在这份账单里。

## 下一轮建议
1. **先修环境**：console exe 报错 193，修好或让 calibrate.py / playtest.py 能指定 exe（或自动退回非 console 版）。然后跑 `calibrate.py real 120`，还清本轮的平衡欠账。
2. **给落叶规则改名**（问你），顺手修审查的两个 minor。
3. **树满死局换个打法**：信息已经给够了，模拟玩家还是不剪，说明修剪的代价感太重。可以考虑卡死时的免费修剪、剪落叶的收益看得见，或改判负条件（这些是设计票，需要你拍板）。
4. **平衡设计票**：any 66.5% 和流派极差是基线就有的问题，只能靠目标梯度和流派收益调，不动乘法叠加和藤。同时处理第 1 年冬季那堵墙。
5. 小修：集市「加芽点」的入口（默认页签或直接跳转）；右侧栏重影文字；教学气泡的遮挡；两处预计分口径统一。
6. 美术：抽查只因综合分判死的图，下调 audit_art 阈值后再用 `--write-redo`。
