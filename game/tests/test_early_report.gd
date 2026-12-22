extends "res://tests/base_test.gd"
## 早期试玩报告（docs/playtest/2026-11-22）遗留的显示 bug：大数写法、悬停文案、器物图标、启程者说明。

const SEASON := preload("res://scenes/season/season.gd")
const MENU := preload("res://scenes/menu/menu.gd")


func _t(parents: Array, facing: int) -> Growth.Target:
	var t := Growth.Target.new()
	t.parents.assign(parents)
	t.facing = facing
	return t


func _no_raw_big(s: String, tag: String) -> void:
	var re := RegEx.create_from_string("\\d{9,}")
	check(re.search(s) == null, "%s: 出现 9 位以上原始整数：%s" % [tag, s])


## 构造第 3 年量级（≥1e8）的输出 / 收获，悬停卡片的流出与收获一行都走 Pulse.big()。
func test_hover_flow_text_uses_big_numbers() -> void:
	var tree := TreeModel.create(4)
	Growth.place(tree, &"stem", Vector2i(1, -1), _t([Vector2i.ZERO], 1))
	Growth.place(tree, &"fruit", Vector2i(2, -2), _t([Vector2i(1, -1)], 1))
	var res := Pulse.resolve(tree, Pulse.Context.for_season(1))
	var big := 578552256
	res.out[Vector2i.ZERO] = big
	res.out[Vector2i(1, -1)] = big
	res.contrib[Vector2i(2, -2)] = big * 3
	var seed_s := Board3D.hover_flow_text(tree.at(Vector2i.ZERO), res)
	var stem_s := Board3D.hover_flow_text(tree.at(Vector2i(1, -1)), res)
	var tip_s := Board3D.hover_flow_text(tree.at(Vector2i(2, -2)), res)
	check_eq(seed_s, "每次脉动输出 " + Pulse.big(big))
	check_eq(stem_s, "流出 " + Pulse.big(big))
	check_eq(tip_s, "末梢收获 " + Pulse.big(big * 3))
	for s in [seed_s, stem_s, tip_s]:
		_no_raw_big(s, "hover")
	# 小数仍是原样整数
	res.out[Vector2i(1, -1)] = 42
	check_eq(Board3D.hover_flow_text(tree.at(Vector2i(1, -1)), res), "流出 42")


## 放牌预览里「被接上的末梢」那一句：不再出现「不再是末梢：树心 −1」这种黑话。
func test_lost_tips_text_plain_words() -> void:
	var one: Array[String] = ["树心 −1"]
	check_eq(SEASON.lost_tips_text(one), "接上后它不再计分（不再是末梢）：树心 −1")
	var two: Array[String] = ["果 −" + Pulse.big(300000000), "花 −5"]
	var s: String = SEASON.lost_tips_text(two)
	check(s.begins_with("接上后它们不再计分（不再是末梢）："), s)
	_no_raw_big(s, "lost")


## 每件器物都有图标：抠图版 → 原图 → 流派徽记兜底。星象仪不再在器物三选一里空白。
func test_every_relic_has_icon() -> void:
	check_eq(CardArt.relic_art(&"orrery"), &"relic_cut_orrery")
	for rid in Cards.relic_ids():
		check(CardArt.has(CardArt.relic_art(rid)), "器物 %s 没有图标" % rid)


## 启程者卡片：未解锁的流派说清楚「起手自带照常能用，奖励里不出现」。
func test_starter_locked_family_note() -> void:
	var none := func(f): return f == &"wood"
	var all := func(_f): return true
	var note: String = MENU.locked_family_note([&"star", &"mirror"], func(f): return f != &"mirror")
	check(note.contains("镜像未解锁") and note.contains("照常能用"), note)
	check(not note.contains("星辰"), note)
	check_eq(MENU.locked_family_note([&"star", &"mirror"], all), "")
	check(MENU.locked_family_note([&"gear", &"forge"], none).contains("齿轮、熔炉未解锁"))
