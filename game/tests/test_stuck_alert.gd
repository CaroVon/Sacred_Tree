extends "res://tests/base_test.gd"
## 卡死提示条：一行推荐、悬停看全部出口、同一季第一次琥珀第二次红色。

const Season := preload("res://scenes/season/season.gd")


func test_first_stuck_in_season_is_caution_then_warning() -> void:
	var a := StuckAlert.new()
	check_eq(a.observe(11, 1, false), 0, "not stuck")
	var n1 := a.observe(11, 2, true)
	check_eq(n1, 1, "first stuck this season")
	check(not StuckAlert.is_warning(n1), "first time is the amber caution")
	check_eq(a.observe(11, 2, true), 1, "repeated refresh in the same turn does not count again")
	check_eq(a.observe(11, 2, false), 0, "pruned: no longer stuck")
	var n2 := a.observe(11, 2, true)
	check_eq(n2, 2, "stuck again in the same season")
	check(StuckAlert.is_warning(n2), "second time is the red warning")
	check_eq(a.observe(11, 3, true), 3, "still stuck on a new turn counts as another time")
	# 新的一季重新计数
	var n3 := a.observe(12, 1, true)
	check_eq(n3, 1, "new season resets")
	check(not StuckAlert.is_warning(n3))


func test_banner_is_one_short_line() -> void:
	for has in [true, false]:
		var t := StuckAlert.banner_text(has)
		check(not t.contains("\n"), "single line")
		check(t.length() <= 36, "short enough for one line at 820px: %d" % t.length())
	check(StuckAlert.banner_text(true).contains("修剪"), "recommends pruning")
	check(not StuckAlert.banner_text(true).contains("疏枝"), "other exits live in the tooltip")


func test_tooltip_lists_all_exits() -> void:
	var adv := {"name": "落叶", "count": 1, "buds_before": 0, "buds_after": 1, "playable_next": 3}
	var tip := StuckAlert.exits_tooltip(adv, true, true, 2, 3)
	for w in ["修剪", "落叶", "移栽", "重抽", "疏枝", "集市"]:
		check(tip.contains(w), "tooltip mentions " + w)
	var bare := StuckAlert.exits_tooltip({}, false, false, 0, 0)
	check(not bare.contains("移栽") and not bare.contains("疏枝") and not bare.contains("重抽"), "unavailable exits are hidden")
	check(bare.contains("集市"), "market exit always listed")


func test_hint_levels_have_distinct_colors() -> void:
	var normal: Color = Season.hint_bg_color(Season.HintLevel.NORMAL)
	var caution: Color = Season.hint_bg_color(Season.HintLevel.CAUTION)
	var warn: Color = Season.hint_bg_color(Season.HintLevel.WARN)
	check(caution != warn and caution != normal, "three distinct tiers")
	# 琥珀偏黄（绿通道高），红色档偏红（绿通道低）
	check(caution.g > warn.g + 0.2, "caution is amber, warning is red")
	check(caution.r > caution.b and warn.r > warn.b)
