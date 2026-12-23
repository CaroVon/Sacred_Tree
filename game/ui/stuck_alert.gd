class_name StuckAlert
extends RefCounted
## 手牌卡死（没有空芽点）时顶部提示条的文案与分档。
## 同一季第一次卡死用琥珀色提示档，再次卡死才用红色警告档；新的一季重新计数。
## 「一次」= 从不卡变成卡，或者换了一个回合仍然卡着。

var _season_key: int = -1
var _last_turn: int = -1
var _was_stuck: bool = false
var count: int = 0  ## 本季已经出现过几次卡死


## 每次刷新提示时调用。返回本季第几次卡死（不卡时返回 0）。
func observe(season_key: int, turn: int, stuck: bool) -> int:
	if season_key != _season_key:
		_season_key = season_key
		count = 0
		_was_stuck = false
		_last_turn = -1
	if stuck and (not _was_stuck or turn != _last_turn):
		count += 1
	_was_stuck = stuck
	if stuck:
		_last_turn = turn
	return count if stuck else 0


## 第一次是提示（琥珀），第二次起是警告（红）。
static func is_warning(nth: int) -> bool:
	return nth >= 2


## 提示条只放一行推荐；其余出口放进悬停。
## live：推荐的修剪是卡死修剪（剪下的牌本回合可再打，见 RunState.stuck_prune_ready()）。
static func banner_text(has_advice: bool, live: bool = true) -> String:
	if has_advice:
		if live:
			return "没有空芽点了 → 推荐：修剪标出的枝（剪下的牌本回合可再打）"
		return "没有空芽点了 → 推荐：修剪标出的枝"
	return "没有空芽点了 → 把鼠标移到这里，看看还能怎么办"


## 悬停时的完整出口列表。
static func exits_tooltip(advice: Dictionary, can_prune: bool, can_transplant: bool, redraw_cost: int,
		shed_sap: int) -> String:
	var lines: Array[String] = ["手里的牌都打不出去：树上没有空芽点了。可以："]
	if not advice.is_empty():
		var when: String = "剪下的牌本回合就能再打" if advice.get("live", false) \
			else "下回合 %d 张手牌可打出" % advice.get("playable_next", 0)
		lines.append("· 修剪（推荐）：剪掉标出的「%s」，共 %d 张，空芽点 %d→%d，%s%s。" % [
			advice.get("name", "枝"), advice.count, advice.buds_before, advice.buds_after, when,
			"，剪后能长出分叉" if advice.get("fork_room", false) else ""])
	elif can_prune:
		lines.append("· 修剪：剪掉一段收益低的枝，腾出芽点。")
	if can_transplant:
		lines.append("· 移栽：把一段枝挪到别的方向，保留成熟度。")
	if redraw_cost > 0:
		lines.append("· 重抽：花 %d 养分换一手牌。" % redraw_cost)
	if shed_sap > 0:
		lines.append("· 疏枝（本季 1 次）：弃 1 张手牌换 %d 养分，再白得 1 次修剪。" % shed_sap)
	lines.append("· 集市：给牌加芽点（末端牌也能加），以后少卡。")
	return "\n".join(lines)
