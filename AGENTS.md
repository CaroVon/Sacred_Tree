# 神树 · 给 opencode / 其他 agent 的说明

本项目的完整约定在 `CLAUDE.md`（命令、结构、硬性规则），请先读它。要点：
- Godot 4.7.2 项目在 `game/`；`game/core/` 是纯规则层。
- 改牌和器物数值要改 `game/tools/cards/make_*.py` 再重跑，不要手改 `.tres`。
- 不压制分数的乘法叠加；不要用太中式的命名；所有动效服从 `Game.reduce_motion`。
- 你通常是被外包去做一个小而明确的任务：只输出任务要求的东西（diff、文本或 JSON），不要擅自扩大改动范围，也不要提交 git。
