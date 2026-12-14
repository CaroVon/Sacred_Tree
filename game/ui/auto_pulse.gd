class_name AutoPulse
extends RefCounted
## 「连续脉动到季末」的判定（界面层）：什么时候提供、还剩哪些出口、预计得分、每回合之后要不要停。
## 不新增任何规则：真正的脉动永远是 RunState.end_turn()（界面里走 season.gd 的 _end_turn()）。
## 这里的函数都不改动传入的 RunState（预计得分在一份拷贝上算）。


## 本季还剩几次脉动（含本回合）。
static func remaining(run: RunState) -> int:
	return maxi(0, run.turns_this_season() - run.turn + 1)


## 手里没有任何一张牌能打出（还有出牌次数时；手牌为空也算）。
static func no_play(run: RunState) -> bool:
	if run.phase != RunState.Phase.PLAY or run.plays <= 0:
		return false
	for i in run.hand.size():
		if run.can_play(i):
			return false
	return true


## 是否在印章旁提供「连续脉动到季末」：手牌全部打不出，且本季至少还剩 2 次脉动。
static func offered(run: RunState) -> bool:
	return no_play(run) and remaining(run) >= 2


## 脉动之前还能做的事（出口）。有出口时先提示，玩家确认后才连续脉动。
static func exits(run: RunState) -> Array[String]:
	var out: Array[String] = []
	if run.can_harvest():
		out.append("提前收获")
	if run.can_prune():
		out.append("修剪（剪下的牌下回合可打%s）" % ("，落叶类还会加成下次脉动" if _has_prune_bonus(run) else ""))
	if run.can_transplant():
		out.append("移栽换个方向")
	if run.can_redraw():
		out.append("花 %d 养分重抽" % Rules.REDRAW_COST)
	if run.can_shed():
		out.append("疏枝（本季 1 次）：弃 1 张手牌换 %d 养分，再白得 1 次修剪" % Rules.SHED_SAP)
	return out


static func _has_prune_bonus(run: RunState) -> bool:
	for n: TreeNode in run.tree.nodes.values():
		if not n.is_seed() and n.def().prune_tip_bonus > 0:
			return true
	return false


## 预计每回合得分（不出牌、不修剪，一直脉动到季末）。在拷贝上跑，不影响本局。
static func forecast(run: RunState) -> Array[int]:
	var out: Array[int] = []
	var c := RunState.from_dict(run.to_dict())
	c.ignore_targets = true
	for i in remaining(run):
		if c.phase != RunState.Phase.PLAY:
			break
		var r := c.end_turn()
		if r == null:
			break
		out.append(r.total)
	return out


## 预计分的文字：每回合相同时「+X×N」，否则给总数。
static func forecast_text(totals: Array[int]) -> String:
	if totals.is_empty():
		return ""
	if same(totals):
		return "+%s×%d" % [Pulse.big(totals[0]), totals.size()]
	var sum := 0
	for v in totals:
		sum = mini(sum + v, Pulse.SCORE_CAP)
	return "共 +%s（%d 回合）" % [Pulse.big(sum), totals.size()]


static func same(totals: Array[int]) -> bool:
	for v in totals:
		if v != totals[0]:
			return false
	return true


## 每次脉动前记下的状态，用来判断脉动后要不要停。
static func snapshot(run: RunState) -> Dictionary:
	return {"reached": run.score + run.pending_release() >= run.target(), "tree": tree_sig(run.tree), "season": run.season, "year": run.year}


static func tree_sig(t: TreeModel) -> String:
	var parts: Array[String] = []
	for n: TreeNode in t.sorted():
		parts.append("%d,%d:%s:%d" % [n.key.x, n.key.y, n.type, n.facing])
	return "|".join(parts)


## 一次脉动之后：返回停下的原因（空串 = 继续）。季末返回 END。
const END := "季末"


static func stop_reason(run: RunState, before: Dictionary) -> String:
	if run.phase == RunState.Phase.DISCARD:
		return "手牌超过上限，先弃牌。"
	if run.phase != RunState.Phase.PLAY or run.season != int(before.season) or run.year != int(before.year):
		return END
	if not bool(before.reached) and run.score + run.pending_release() >= run.target():
		return "达标了：可以提前收获换养分，也可以继续脉动。"
	if tree_sig(run.tree) != String(before.tree):
		return "牌桌变了（天灾或事件），先看看再继续。"
	if Rules.is_winter(run.season) and run.turn == run.turns_this_season() and not run.wither_preview().is_empty():
		return "冬季最后一回合：标出的末梢会在季末枯萎，移栽或刻「坚韧」可以保住。"
	if not no_play(run):
		return "有牌可以打了。"
	return ""


## 无头驱动（测试用）：用 pulse 回调代替界面里的 _end_turn，逻辑与界面循环相同；返回停下的原因。
static func drive(run: RunState, pulse: Callable) -> String:
	while true:
		forecast(run)  # 界面每回合都会刷新预计分：确认它不改动本局
		var before := snapshot(run)
		pulse.call()
		var why := stop_reason(run, before)
		if why != "":
			return why
	return END
