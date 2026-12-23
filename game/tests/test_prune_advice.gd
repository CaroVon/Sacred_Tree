extends "res://tests/base_test.gd"
## 修剪决策预览 RunState.prune_advice()：只读、客观数据、公开的推荐公式。


func _t(parents: Array, facing: int) -> Growth.Target:
	var t := Growth.Target.new()
	t.parents.assign(parents)
	t.facing = facing
	return t


## 半径 2 的小牌桌，树长满（没有空芽点），手里两张牌都打不出去：
##   树心 →(1,-1) 茎 →(2,-2) 茎（芽点朝外出界）
##   树心 →(-1,0) 花苞（无芽点）
##   树心 →(0,1)  落叶（无芽点，剪下给末梢 +3）
func _stuck_run() -> RunState:
	var s := RunState.create(5)
	s.tree = TreeModel.create(2)
	s.hand.clear()
	s.hand_fresh.clear()
	s.sap = 0
	Growth.place(s.tree, &"stem", Hex.DIRS[1], _t([Vector2i.ZERO], 1))
	Growth.place(s.tree, &"stem", Vector2i(2, -2), _t([Hex.DIRS[1]], 1))
	Growth.place(s.tree, &"bud", Hex.DIRS[3], _t([Vector2i.ZERO], 3))
	Growth.place(s.tree, &"leaf", Hex.DIRS[5], _t([Vector2i.ZERO], 5))
	s._add_hand(&"stem", false)
	s._add_hand(&"bud", false)
	return s


func _by_key(adv: Array) -> Dictionary:
	var by := {}
	for a in adv:
		by[a.k] = a
	return by


func test_prune_advice_fields() -> void:
	var s := _stuck_run()
	check_eq(s.free_buds(), 0)
	check(s.hand_stuck(), "constructed hand should be stuck")
	check_eq(s.preview().total, 10)
	var adv := s.prune_advice()
	check_eq(adv.size(), 4, "every non-seed card is a candidate")
	var by := _by_key(adv)
	# 字段值（固定局面）：[count, after, loss, gain, playable_next]
	var want := {
		Hex.DIRS[1]: [2, 3, 7, 2, 4],      # 整段 2 张：回手 2 张 + 原有 2 张
		Hex.DIRS[5]: [1, 14, -4, 1, 3],    # 落叶：剪下给剩下的末梢 +3，脉动反而涨
		Hex.DIRS[3]: [1, 9, 1, 1, 3],
		Vector2i(2, -2): [1, 7, 3, 1, 3],
	}
	for k in want:
		var a: Dictionary = by[k]
		var w: Array = want[k]
		check_eq([a.count, a.after, a.loss, a.gain, a.playable_next], w, str(k))
		check_eq(a.before, 10)
		check_eq(a.buds_before, 0)
		check_eq(a.buds_after, 1)
		check_eq(a.buds_freed, 1)
		check_eq(a.plays_next, Rules.plays_per_turn(s.season))
		# 脉动 A→B 与现有的 preview_prune 口径一致
		var pv := s.preview_prune(k)
		check_eq(a.after, pv.total, str(k))
		check_eq(a.count, pv.count, str(k))


func test_prune_advice_pick_caps_playable_then_loss() -> void:
	# 下回合最多打 3 张：四条都能打满；再比剪后能否长出分叉——牌桌边上的 (2,-2) 腾出的芽点长不出分叉，排最后；
	# 其余比 loss，落叶胜出
	var s := _stuck_run()
	var adv := s.prune_advice()
	var keys := adv.map(func(a): return a.k)
	check_eq(keys, [Hex.DIRS[5], Hex.DIRS[3], Hex.DIRS[1], Vector2i(2, -2)])
	check_eq(adv.map(func(a): return a.fork_room), [true, true, true, false])


func test_prune_advice_pick_prefers_playable() -> void:
	# 手里只剩 1 张：剪整段能回手 2 张（下回合 3 张能打），其余只有 2 张——即使损失更大也推荐整段
	var s := _stuck_run()
	s._remove_hand(0)
	var adv := s.prune_advice()
	check_eq(adv[0].k, Hex.DIRS[1])
	check_eq(adv[0].playable_next, 3)
	check_eq(adv[1].k, Hex.DIRS[5])
	check_eq(adv[1].playable_next, 2)


func test_prune_advice_is_read_only_and_matches_prune() -> void:
	var s := _stuck_run()
	var snap := JSON.stringify(s.to_dict())
	var adv := s.prune_advice()
	check_eq(JSON.stringify(s.to_dict()), snap, "prune_advice must not change state")
	var best: Dictionary = adv[0]
	var got := s.prune(best.k)
	check_eq(got, best.gain, "advice gain equals actual prune gain")
	check_eq(s.sap, best.gain)
	check_eq(s.free_buds(), best.buds_after)
	check_eq(s.preview().total, best.after)
	# 下回合：剪下的牌解锁后，手里能打的张数与预览一致
	var playable := 0
	for i in s.hand.size():
		s.hand_fresh[i] = false
		if s.can_play(i):
			playable += 1
	check_eq(playable, best.playable_next)


func test_prune_advice_empty_when_cannot_prune() -> void:
	var s := _stuck_run()
	s.prunes = 0
	check(s.prune_advice().is_empty(), "no prunes left -> no advice")
	check(RunState.create(5).prune_advice().is_empty(), "only the seed -> nothing to prune")


func test_prune_advice_gain_matches_prune_on_real_runs() -> void:
	# 真实开局打几手后，每个候选格的养分预览都要等于实际修剪所得
	for sd in [11, 23, 37, 58, 71]:
		var s := RunState.create(sd)
		for step in 3:
			for i in s.hand.size():
				var tg := s.targets_for_hand(i)
				if not tg.is_empty():
					s.place(i, tg.keys()[0])
					break
		for a in s.prune_advice():
			var s2 := RunState.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
			check_eq(s2.prune(a.k), a.gain, "seed %d cell %s" % [sd, a.k])
			check_eq(s2.free_buds(), a.buds_after, "buds seed %d cell %s" % [sd, a.k])
			check_eq(s2.preview().total, a.after, "pulse seed %d cell %s" % [sd, a.k])
			# 下回合：剪下的牌解锁、出牌次数恢复后，能打出的手牌张数与预览一致
			s2.plays = 1
			s2.phase = RunState.Phase.PLAY
			var playable := 0
			for i in s2.hand.size():
				s2.hand_fresh[i] = false
				if s2.can_play(i):
					playable += 1
			check_eq(playable, a.playable_next, "playable seed %d cell %s" % [sd, a.k])
