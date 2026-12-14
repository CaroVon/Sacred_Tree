# 待办（由流水线维护）

每轮的汇报会把遗留问题和新发现写回这里；架构师出设计票前会读它。

## 阻塞 / 欠账（优先）
- **环境**：`tools/godot/Godot_v4.7.2-stable_win64_console.exe` 在本机报 CreateProcess error 193。calibrate.py 和 playtest.py 写死了这个 exe，所以跑不了；临时办法是改用 `Godot_v4.7.2-stable_win64.exe --headless`。（2026-12-14-1）
- **平衡校准欠账**：2026-12-14-1 新增了落叶出口，芽点价格 5→4，但没跑 `calibrate.py real`。balance_sim 代测：any 66.5%；wood 65、gear 60、forge 58、mirror 57、star 48、coin 45、seal 37，极差 28pp。验收线没过（基线本来就超：any 66.5%、极差 23.4pp），需要另开平衡设计票。
- **命名待拍板**：卡死出口规则「落叶」和修剪牌「落叶」（leaf.tres）重名，要改规则的名字，改完同步 Rules、help_text、season.gd、run_state 日志、auto_pulse、glossary。

## 代码审查遗留（2026-12-14-1）
- `run_state.gd:438` 的 `_prune_sap` 应改用 `_prune_compost_extra()`。带堆肥桶、用完落叶后，推荐修剪显示的养分会多算；需补一条测试。
- 连续脉动期间（`_auto_running`）没挡修剪、移栽、落叶、选牌和点格，停下时给的原因会是错的。

## 体验问题（试玩）
- 树满死局仍是 4/4 局的死因：信息已经给够了，模拟玩家还是觉得修剪亏，没去用。需要设计票（卡死时的免费修剪、剪落叶的收益看得见、改判负条件等）。
- 难度先平后陡：第 1 年 87→220→550→1400，冬季那堵墙还在。
- 集市「加芽点」在「树的服务」页签，默认停在「牌与器物」页签，和提示条文案对不上。
- 右侧操作栏有一段重影淡灰文字（红色提示条的重复）；教学气泡压住了「下次脉动预计」框的上沿。
- 放牌预览和「预计 +X」两处数字口径不一致；新手还是分不清末梢和枯萎；教程结尾没讲树满后怎么办。
- 早期试玩报告（docs/playtest/2026-11-22）里还没处理的 [文案BUG]、[显示]、[BUG?] 条目。

## 工具
- playtest.py：explorer 人设超过 900s 总超时，被中断；newbie 和 optimizer 模型调用失败多次，被标成无效局。
- 测试结尾有「5 ObjectDB instances leaked」警告，来源是 tests/test_tutorial.gd。
- `game/tests/*.gd.uid`、`game/tools/play_harness.gd.uid` 还没跟踪，要决定是否入库。
- 仓库外有一个误生成的文件 `D:/dev/The`（2MB PNG，没有扩展名），可能是没加引号的路径造成的，需要确认后删除。

## 美术
- audit_art.py 全量判 131/176 不合格，主要是综合分阈值 0.45 太严。先抽查只因综合分不合格的图，再调阈值，然后才用 `--write-redo`。
- art-redo 剩 2 张有小瑕疵；部分新牌没有立牌，还在用流派徽记占位。

## 文档
- README 里的资产数量过时（写的是 24 张牌和 10 件器物，实际是 88 张牌和 32 件器物）。
