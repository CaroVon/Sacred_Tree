extends "res://tests/base_test.gd"
## 卡死修剪：手牌全部打不出时（与疏枝同口径 hand_stuck()）的修剪，剪下的牌不标「刚剪下」，本回合就能再打；
## 每回合限 1 次；非卡死时照旧标 fresh；原型规则下关闭；与解印、落叶的交互；存档兼容；修剪推荐的分叉优先。


func _t(parents: Array, facing: int) -> Growth.Target:
	var t := Growth.Target.new()
	t.parents.assign(parents)
	t.facing = facing
	return t


## 树心三个芽点上各放一张 first[i]（默认果，末端无芽点）：手里的茎、分叉都打不出去。
func _stuck_run(first: Array = [&"fruit", &"fruit", &"fruit"]) -> RunState:
	var s := RunState.create(1)
	s.tree.land.clear()
	for i in Growth.SEED_PORTS.size():
		var d: int = Growth.SEED_PORTS[i]
		Growth.place(s.tree, first[i], Hex.DIRS[d], _t([Vector2i.ZERO], d))
	s.hand.assign([&"stem", &"fork"])
	s.hand_fresh.assign([false, false])
	s.sap = 0
	return s


func _k(i: int) -> Vector2i:
	return Hex.DIRS[Growth.SEED_PORTS[i]]


func test_stuck_prune_card_playable_this_turn() -> void:
	var s := _stuck_run()
	check(s.hand_stuck(), "constructed hand is stuck")
	check(s.stuck_prune_ready())
	var plays0 := s.plays
	check(s.prune(_k(0)) >= 0)
	check_eq(s.hand.back(), &"fruit")
	check(not s.is_fresh(s.hand.size() - 1), "card pruned while stuck is not fresh")
	check(s.stuck_prune_used)
	check(not s.stuck_prune_ready(), "used up for this turn")
	check(s.can_play(s.hand.size() - 1), "pruned card can be replayed this turn")
	check(s.place(s.hand.size() - 1, _k(0)), "replay it on the freed bud")
	check_eq(s.plays, plays0 - 1)


func test_stuck_prune_off_under_prototype_rules() -> void:
	var s := _stuck_run()
	check(s.stuck_prune_ready(Pulse.Context.for_season(1)), "on under normal rules")
	check(not s.stuck_prune_ready(Pulse.Context.prototype(1)), "off under prototype rules")


func test_prune_when_not_stuck_stays_fresh() -> void:
	var s := RunState.create(1)
	s.tree.land.clear()
	Growth.place(s.tree, &"stem", _k(0), _t([Vector2i.ZERO], Growth.SEED_PORTS[0]))
	s.hand.assign([&"stem"])
	s.hand_fresh.assign([false])
	check(not s.hand_stuck(), "free buds left")
	check(not s.stuck_prune_ready())
	check(s.prune(_k(0)) >= 0)
	check(s.is_fresh(s.hand.size() - 1), "normal prune: back next turn")
	check(not s.stuck_prune_used)
	# 手牌为空不算卡死
	var e := _stuck_run()
	e.hand.clear()
	e.hand_fresh.clear()
	check(not e.stuck_prune_ready(), "empty hand is not stuck")
	# 出牌次数用完不算卡死
	var p := _stuck_run()
	p.plays = 0
	check(not p.stuck_prune_ready(), "no plays left is not stuck")
	check(p.prune(_k(0)) >= 0)
	check(p.is_fresh(p.hand.size() - 1))


func test_stuck_prune_once_per_turn() -> void:
	var s := _stuck_run()
	s.prunes = 2
	check(s.prune(_k(0)) >= 0)
	var i := s.hand.size() - 1
	check(not s.is_fresh(i))
	check(s.place(i, _k(0)), "fill the tree again")
	check(s.hand_stuck(), "stuck again in the same turn")
	check(not s.stuck_prune_ready(), "second stuck prune refused this turn")
	check(s.prune(_k(1)) >= 0)
	check(s.is_fresh(s.hand.size() - 1), "second prune in the same turn is fresh")
	# 下一回合重置
	s.end_turn()
	check(not s.stuck_prune_used, "resets next turn")
	# 新的一季也重置
	s.stuck_prune_used = true
	s._start_season()
	check(not s.stuck_prune_used, "resets at season start")


func test_stuck_prune_with_seal_break() -> void:
	# 解印在树心芽点 0，它的芽点上接一张果；另一张果上有封存
	var s := _stuck_run()
	var k0 := _k(0)
	Growth.remove_set(s.tree, {k0: true})
	var d0: int = Growth.SEED_PORTS[0]
	Growth.place(s.tree, &"seal_break", k0, _t([Vector2i.ZERO], d0))
	Growth.place(s.tree, &"fruit", k0 + Hex.DIRS[d0], _t([k0], d0))
	s.tree.at(_k(1)).stored = 10
	s.tree.at(_k(1)).sealed = 1
	check(s.hand_stuck(), "seal_break's only bud is taken")
	var want := s.pending_release(Cards.get_def(&"seal_break").release_on_prune)
	check(want > 0)
	var score0 := s.score
	check(s.prune(k0) >= 0)
	check_eq(s.score, score0 + want, "seal_break still releases on a stuck prune")
	check_eq(s.tree.at(_k(1)).stored, 0)
	var bi := s.hand.find(&"seal_break")
	check(bi >= 0)
	check(not s.is_fresh(bi), "seal_break back live")
	check(not s.is_fresh(s.hand.size() - 1), "whole pruned branch is live")
	check(s.can_play(bi), "seal_break can be replayed this turn")
	# 再放回去、再剪：仍会释放（此时已无封存），但这次剪下的牌要等下回合
	check(s.place(bi, k0))
	s.prunes = 1
	check(s.prune(k0) >= 0)
	check(s.is_fresh(s.hand.find(&"seal_break")), "only one live prune per turn")


func test_stuck_prune_with_leaf_tip_bonus() -> void:
	var s := _stuck_run([&"leaf", &"fruit", &"fruit"])
	var bonus := Cards.get_def(&"leaf").prune_tip_bonus
	check(bonus > 0)
	check(s.hand_stuck())
	s.prunes = 2
	check(s.prune(_k(0)) >= 0)
	check_eq(s.next_tip_bonus, bonus)
	var li := s.hand.find(&"leaf")
	check(not s.is_fresh(li), "leaf back live")
	check(s.place(li, _k(0)), "replay the leaf this turn")
	check(s.hand_stuck())
	check(s.prune(_k(0)) >= 0)
	check_eq(s.next_tip_bonus, 2 * bonus, "tip bonus stacks per prune")
	check(s.is_fresh(s.hand.find(&"leaf")), "but the leaf is fresh the second time")
	s.end_turn()
	check_eq(s.next_tip_bonus, 0, "bonus spent on the pulse")


func test_stuck_prune_save_roundtrip_and_old_save() -> void:
	var s := _stuck_run()
	check(s.prune(_k(0)) >= 0)
	var d := JSON.parse_string(JSON.stringify(s.to_dict())) as Dictionary
	var s2 := RunState.from_dict(d)
	check(s2.stuck_prune_used)
	check_eq(s2.hand_fresh, s.hand_fresh)
	d.erase("stuck_prune_used")
	var s3 := RunState.from_dict(d)
	check(not s3.stuck_prune_used, "old save: not used")


func test_prune_advice_live_flag() -> void:
	var s := _stuck_run()
	for a: Dictionary in s.prune_advice():
		check(a.live, "stuck: advice says pruned cards are live")
	check(s.prune(_k(0)) >= 0)
	check(s.place(s.hand.size() - 1, _k(0)))
	for a: Dictionary in s.prune_advice():
		check(not a.live, "after the live prune is used: not live")


func test_prune_advice_prefers_fork_room() -> void:
	# 半径 2：一条直链 树心→茎→花苞 顶到牌桌边（剪掉链尖的花苞脉动不降，但腾出的芽点长不出分叉）；
	# 另两个芽点各一张紧挨树心的果（剪掉后芽点两侧都空，能长出分叉）。
	var s := RunState.create(1)
	s.tree = TreeModel.create(2)
	s.tree.land.clear()
	s.sap = 0
	var d0: int = Growth.SEED_PORTS[0]
	var a := Hex.DIRS[d0]
	Growth.place(s.tree, &"stem", a, _t([Vector2i.ZERO], d0))
	Growth.place(s.tree, &"bud", a * 2, _t([a], d0))
	for i in [1, 2]:
		var d: int = Growth.SEED_PORTS[i]
		Growth.place(s.tree, &"fruit", Hex.DIRS[d], _t([Vector2i.ZERO], d))
	s.hand.assign([&"stem", &"stem", &"stem"])
	s.hand_fresh.assign([false, false, false])
	check(s.hand_stuck())
	var adv := s.prune_advice()
	var by := {}
	for x: Dictionary in adv:
		by[x.k] = x
	check(not by[a * 2].fork_room, "pruning the chain tip at the edge leaves no room to fork")
	check(by[_k(1)].fork_room, "pruning next to the seed leaves room to fork")
	# 剪链尖损失更小，但能长出分叉的排在前面（两者都能打满）
	check(int(by[a * 2].loss) < int(by[_k(1)].loss))
	check(adv[0].fork_room, "recommended prune leaves room to fork")
