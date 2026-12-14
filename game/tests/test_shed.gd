extends "res://tests/base_test.gd"
## 落叶：手牌全部打不出时弃 1 张换养分 + 本回合 1 次免费修剪；每季限 1 次；不和堆肥桶叠加；原型规则下不生效。


func _t(parents: Array, facing: int) -> Growth.Target:
	var t := Growth.Target.new()
	t.parents.assign(parents)
	t.facing = facing
	return t


## 树心六个芽点全长满果（末端，没有芽点）：手里的茎、分叉都打不出去。
func _stuck_run(run_seed: int = 1) -> RunState:
	var s := RunState.create(run_seed)
	s.tree.land.clear()
	for d in Growth.SEED_PORTS:
		Growth.place(s.tree, &"fruit", Hex.DIRS[d], _t([Vector2i.ZERO], d))
	s.hand.assign([&"stem", &"fork"])
	s.hand_fresh.assign([false, false])
	s.sap = 0
	return s


func test_shed_requires_stuck_hand() -> void:
	var s := RunState.create(1)
	s.tree.land.clear()
	s.hand.assign([&"stem"])
	s.hand_fresh.assign([false])
	check(not s.hand_stuck(), "fresh tree has buds")
	check(not s.can_shed(), "cannot shed while a card is playable")
	check(not s.shed(0), "shed refused while not stuck")
	var st := _stuck_run()
	check(st.can_shed(), "stuck hand may shed")
	st.plays = 0
	check(not st.can_shed(), "no plays left means not stuck")


func test_shed_off_under_prototype_rules() -> void:
	var s := _stuck_run()
	check(s.can_shed(Pulse.Context.for_season(1)), "on under normal rules")
	check(not s.can_shed(Pulse.Context.prototype(1)), "off under prototype rules")
	check(not Pulse.Context.prototype(1).relief)


func test_shed_effect() -> void:
	var s := _stuck_run()
	var deck0 := s.discard.size()
	var prunes0 := s.prunes
	check(s.shed(1))
	check_eq(s.hand, [&"stem"] as Array[StringName])
	check_eq(s.discard.size(), deck0 + 1)
	check_eq(s.discard.back(), &"fork")
	check_eq(s.sap, Rules.SHED_SAP)
	check_eq(s.prunes, prunes0 + 1, "one extra prune this turn")
	check(s.shed_used)


func test_shed_once_per_season() -> void:
	var s := _stuck_run()
	check(s.shed(0))
	check(s.hand_stuck(), "still stuck after shedding")
	check(not s.can_shed(), "second shed in the same season refused")
	check(not s.shed(0))
	# 下一回合同一季仍然不行
	s.end_turn()
	s.hand.assign([&"stem", &"fork"])
	s.hand_fresh.assign([false, false])
	check(s.hand_stuck())
	check(not s.can_shed(), "limit holds across turns of the season")
	check(not s.shed_prune, "free prune does not carry over to the next turn")
	# 新的一季重置
	s._start_season()
	s.hand.assign([&"stem", &"fork"])
	s.hand_fresh.assign([false, false])
	check(s.hand_stuck())
	check(s.can_shed(), "resets at season start")


func test_shed_prune_does_not_stack_with_compost() -> void:
	var s := _stuck_run()
	s.relics.append(&"compost")
	s.prunes = 0
	check(s.shed(0))
	var k: Vector2i = Hex.DIRS[Growth.SEED_PORTS[0]]
	var set := Growth.subtree(s.tree, k)
	var plain := Growth.prune_gain(s.tree, set, 0)
	check_eq(int(s.preview_prune(k).gain), plain, "preview: no compost on the shed prune")
	for a: Dictionary in s.prune_advice():
		if a.k == k:
			check_eq(int(a.gain), plain, "prune_advice: no compost on the shed prune")
	var sap0 := s.sap
	check_eq(s.prune(k), plain, "shed prune ignores compost")
	check_eq(s.sap, sap0 + plain)
	check(not s.shed_prune)


func test_normal_prune_keeps_compost_after_shed() -> void:
	var s := _stuck_run()
	s.relics.append(&"compost")
	s.prunes = 1
	check(s.shed(0))
	check_eq(s.prunes, 2)
	var k1: Vector2i = Hex.DIRS[Growth.SEED_PORTS[0]]
	var k2: Vector2i = Hex.DIRS[Growth.SEED_PORTS[1]]
	var g1 := Growth.prune_gain(s.tree, Growth.subtree(s.tree, k1), 1)
	var g2 := Growth.prune_gain(s.tree, Growth.subtree(s.tree, k2), 0)
	check_eq(s.prune(k1), g1, "own prune keeps the compost bonus")
	check_eq(s.prune(k2), g2, "the shed prune (last one) has no compost bonus")
	check_eq(s.prunes, 0)


func test_shed_sap_unlocks_costed_card() -> void:
	# 商会：商队要 3 养分才能打出；养分不足也算卡死，落叶的 1 养分可以补上缺口
	var s := RunState.create(1)
	s.tree.land.clear()
	s.hand.assign([&"coin_caravan", &"coin_caravan"])
	s.hand_fresh.assign([false, false])
	s.sap = Cards.get_def(&"coin_caravan").play_cost - Rules.SHED_SAP
	var spent0 := s.spent_total
	check(s.hand_stuck(), "short of sap counts as stuck")
	check(s.shed(0))
	check_eq(s.spent_total, spent0, "shed sap is not market spending")
	check(s.can_play(0), "shed sap pays for the caravan")
	check(not s.can_shed(), "no longer stuck")


func test_shed_save_roundtrip_and_old_save() -> void:
	var s := _stuck_run()
	check(s.shed(0))
	var d := JSON.parse_string(JSON.stringify(s.to_dict())) as Dictionary
	var s2 := RunState.from_dict(d)
	check(s2.shed_used)
	check(s2.shed_prune)
	# 旧存档没有这两个字段：按未用过处理
	d.erase("shed_used")
	d.erase("shed_prune")
	var s3 := RunState.from_dict(d)
	check(not s3.shed_used)
	check(not s3.shed_prune)
	check_eq(s3.hand, s.hand)


func test_bot_sheds_when_stuck() -> void:
	var s := _stuck_run()
	s.prunes = 0
	check(not s.can_prune() and not s.can_redraw(), "no prune or redraw available")
	var bot := Bot.make(Bot.Policy.PLANNER)
	bot.play_turn(s)
	check(s.shed_used, "bot used shed")
	check_eq(s.prunes, 0, "bot spent the free prune")
