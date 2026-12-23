# 神树 · 项目约定（给所有 agent）

Godot 4.7.2 卡牌肉鸽，项目在 `game/`，引擎在 `tools/godot/`（不在 git 里；worktree 里没有它，就用主仓库的绝对路径 `D:/dev/The tree/tools/godot/`）。
详细说明见 `game/README.md`；设计原文 `shentree_design.html`；JS 原型 `shentree_prototype.html`（parity 测试的基准）。

## 命令（仓库根目录）
```sh
G="D:/dev/The tree/tools/godot/Godot_v4.7.2-stable_win64_console.exe"   # 路径有空格，调用时一律写 "$G"
"$G" --headless --path game --import                         # 新增 class_name 后必须先跑
"$G" --headless --path game -s tests/run_tests.gd [-- 过滤]   # 136+ 个测试，失败时退出码 1
python game/tools/cards/make_cards.py --check                # .tres 与脚本不一致时列出差异、退出 1（不写盘）
"$G" --headless --path game -s tools/balance_sim.gd -- 200 planner real 1 <流派|any>
PYTHONIOENCODING=utf-8 python game/tools/calibrate.py real 60          # 七流派并行校准
SHENTREE_SAVE_DIR=<临时目录> "$G" --headless --path game -s tools/ui_smoke.gd -- 1 easy
"$G" --headless --path game -s tools/play_harness.gd -- <种子> stdin|bot|random       # 文本试玩接口
# 截图类：必须有窗口（不加 --headless），输出路径用绝对路径（--path game 会把工作目录切到 game/）
SHENTREE_SAVE_DIR=<临时目录> "$G" --path game -s tools/shot.gd -- season "<绝对路径>/out.png" 3 5
SHENTREE_SAVE_DIR=<临时目录> "$G" --path game -s tools/readability_shots.gd -- "<绝对路径目录>"   # 12 张，约 35 秒
SHENTREE_SAVE_DIR=<临时目录> "$G" --path game -s tools/tutorial_smoke.gd -- "<绝对路径目录>"      # 打印 TUTORIAL OK，约 36 张
SHENTREE_SAVE_DIR=<临时目录> "$G" --headless --path game -s tools/tutorial_smoke.gd              # 只检查不截图可以无头
python tools/agents/playtest.py --runs 5 --out docs/cycles/<轮次>/playtest --cycle docs/cycles/<轮次>   # LLM 模拟玩家（先自动预检额度）
python tools/agents/test_agents.py                                                 # playtest/delegate 离线测试（模拟 402、连接重置）
python tools/agents/delegate.py --to deepseek --task 任务.md --files ... --out ...  # 外包给便宜模型
```
- **跑 ui_smoke / 截图 / tutorial_smoke / readability_shots 一律设 `SHENTREE_SAVE_DIR` 到临时目录**，否则会覆盖玩家存档。
- 截图工具没出图的两个老坑：加了 `--headless`（`frame_post_draw` 永远不来，脚本卡死）；目录给了相对路径（落到 `game/` 下，目录不存在就存不上）。现在两个工具碰到这两种情况会直接报错退出（退出码 1）。
- `playtest.py` 开跑前发一个最小请求预检（tag `play:preflight`，记进 usage.jsonl、计入 `OPENCODE_PLAYTEST_CAP`）：402/401/余额不足/上限已满 → 退出码 2，其他预检失败 → 3。连接重置每次调用最多重试 2 次（指数退避）。
- Godot 遇到脚本错误时退出码也可能是 0：检查输出里有没有 `SCRIPT ERROR` / `Parse Error`。

## 结构
- `game/core/` 纯规则（RefCounted/Resource，无 UI、无 autoload），可无头运行。`Rules` 管全部数值与目标，`RunState` 是一局状态，`Pulse` 计分，`Growth` 生长修剪，`RunEvents` 局间事件，`core/sim/bot.gd` 平衡 AI。
- `game/ui/` 绘制组件（`board3d/` 3D 牌桌），`game/scenes/` 各场景，`game/autoload/` 有 `Game`（存档、切场景）与 `Events`（信号总线）。
- 牌和器物数据由 `game/tools/cards/make_cards.py`、`make_relics.py` 生成 `.tres`：**改数值改脚本再重跑，别手改 .tres**。牌描述里的数值用 `{字段}` 占位。
- 美术：`game/tools/card_art/generate_*.py`（MiniMax image-01，key 在 `~/.local/share/opencode/auth.json`）。`generate_art.py --force` 不带 `--only` 会重画全部牌面，**禁止**。

## 硬性规则（用户拍板，不得擅自改）
1. 分数指数爆炸是有意设计：**不压制乘法叠加**，难度只靠目标梯度；藤不削弱。
2. 平衡验收：每个主流派规划者 bot 通关 35–55%，流派差 ≤15pp（`calibrate.py real`）。改了规则或数值就要重新验收。
3. `Pulse.Context.prototype()` 模式必须与网页原型逐步一致（`test_parity`）。
4. 命名不要太中式：不用宗门、符箓、羁绊、星官之类；用启程者、共鸣、齿轮、熔炉、星辰、商会、镜像、封印。生图提示词禁止宗教符号与中式建筑（希腊神殿风）。
5. 所有动效服从 `Game.reduce_motion`；目标机是 Intel Iris Xe 集显，1600×900 约 60 FPS。
6. 新机制、新流派、数值大改、牌型定义改动 → 先写设计票交总调度，由用户拍板后再实现。
7. 不往 main 提交；每轮在 `cycle/<日期>-<n>` 分支上工作。

## 多 agent 流水线
- 角色定义在 `.claude/agents/`，一轮的编排在 `.claude/workflows/`。每轮产物写进 `docs/cycles/<轮次>/`，待办在 `docs/cycles/backlog.md`。
- 模型分工：Claude 负责代码、分析、设计、审查，是主力；DeepSeek（`delegate.py --to deepseek`）做打补丁、文案、批量机械改动等推理不重的活，产出必须由 Claude 审过；MiniMax 主要生图；opencode-go 灵活补位，**每轮有调用上限**（`OPENCODE_CAP`），只在需要异构第二意见时用。
- 给用户的选择题一律用中文。
