extends "res://tests/base_test.gd"
## 传说牌：改写规则的效果，以及天灾季后的传说三选一。


func _t(parents: Array, facing: int) -> Growth.Target:
	var t := Growth.Target.new()
	t.parents.assign(parents)
	t.facing = facing
	return t


func _ctx(resonance := false) -> Pulse.Context:
	var c := Pulse.Context.for_season(1)
	c.maturity = false
	c.patterns = false
	c.resonance = resonance
	return c


func _bare_run(run_seed: int = 1) -> RunState:
	var s := RunState.create(run_seed)
	s.tree.land.clear()
	s.hand.clear()
	s.hand_fresh.clear()
	return s


func test_legends_change_rules_not_only_numbers() -> void:
	# 每个新流派至少一张传说，且都带一条规则改写（或嫁接 / 解印这类机制）
	for f in [&"gear", &"forge", &"star", &"coin", &"mirror", &"seal"]:
		var found := false
		for id in Cards.pool_ids():
			var d := Cards.get_def(id)
			if d.rarity >= 2 and d.family == ([f] as Array[StringName]):
				found = true
				check(d.burn_fresh or d.retro or d.link_all or d.partner_per > 0 or d.phantom_mirror > 0.0
					or d.graft_family != &"" or d.release_on_prune > 0.0 or d.compound, "%s 是规则型传说" % id)
		check(found, "%s 有传说" % f)


func test_phoenix_makes_pruned_cards_playable() -> void:
	var s := _bare_run()
	Growth.place(s.tree, &"forge_phoenix", Hex.DIRS[0], _t([Vector2i.ZERO], 0))
	var a := Growth.place(s.tree, &"stem", Hex.DIRS[1], _t([Vector2i.ZERO], 1))
	check(s.prune(a.key) >= 0, "prune")
	check_eq(s.hand, [&"stem"] as Array[StringName])
	check_eq(s.hand_fresh, [false] as Array[bool], "浴火：当回合可用")
	check(not s.targets_for_hand(0).is_empty(), "可以立即打出")


func test_retro_reverses_turns() -> void:
	var tree := TreeModel.create(5)
	Growth.place(tree, &"star_meteor", Hex.DIRS[1], _t([Vector2i.ZERO], 1))
	var c := _ctx()
	c.turns_total = 5
	c.turn = 1
	var before := Pulse.resolve(tree, c).total
	Growth.place(tree, &"star_retro", Hex.DIRS[3], _t([Vector2i.ZERO], 3))
	var t1 := Pulse.resolve(tree, c).total
	c.turn = 5
	var t5 := Pulse.resolve(tree, c).total
	check(t1 > before, "逆行让流星在第 1 回合爆发")
	check(t5 < t1, "逆行：最后一回合按第 1 回合算")


func test_perpetual_links_all_gears() -> void:
	var tree := TreeModel.create(5)
	Growth.place(tree, &"gear_cog", Hex.DIRS[0], _t([Vector2i.ZERO], 0))
	Growth.place(tree, &"gear_cog", Hex.DIRS[3], _t([Vector2i.ZERO], 3))  # 不相邻
	var before := Pulse.resolve(tree, _ctx()).total
	Growth.place(tree, &"gear_perpetual", Hex.DIRS[1], _t([Vector2i.ZERO], 1))
	var res := Pulse.resolve(tree, _ctx())
	check(res.link_all, "永动机生效")
	check(res.total > before, "不相邻的齿轮也联动")


func test_legend_pick_only_first_year() -> void:
	var s := _bare_run()
	s.year = 2
	s.phase = RunState.Phase.RELIC
	s.relic_options = [Cards.relic_ids()[0]] as Array[StringName]
	s.skip_relic()
	check_eq(s.phase, RunState.Phase.MARKET, "第 2 年天灾后没有传说之选")


func test_partner_counts_other_cards_as_coin() -> void:
	var tree := TreeModel.create(5)
	Growth.place(tree, &"coin_partner", Hex.DIRS[0], _t([Vector2i.ZERO], 0))
	for d in [1, 2, 3, 4]:
		Growth.place(tree, &"stem", Hex.DIRS[d], _t([Vector2i.ZERO], d))
	var d := Cards.get_def(&"coin_partner")
	check_eq(int(Pulse.family_counts(tree)[&"coin"]), 1 + mini(4 / d.partner_per, d.partner_cap))


func test_myriad_mirror_phantoms() -> void:
	var tree := TreeModel.create(5)
	Growth.place(tree, &"stem", Hex.DIRS[0], _t([Vector2i.ZERO], 0))
	Growth.place(tree, &"stem", Hex.DIRS[3], _t([Vector2i.ZERO], 3))  # 与上一张对称
	Growth.place(tree, &"fork", Hex.DIRS[1], _t([Vector2i.ZERO], 1))
	Growth.place(tree, &"mirror_myriad", Hex.DIRS[2], _t([Vector2i.ZERO], 2))
	var res := Pulse.resolve(tree, _ctx())
	var x := Cards.get_def(&"mirror_myriad").phantom_mirror
	var base := 0
	var extra := 0
	var ph := 0
	for t in res.contrib:
		base += int(res.contrib[t])
		if tree.at(-t) == null:
			extra += int(floor(int(res.contrib[t]) * x))
			ph += 1
	check(ph > 0, "有幻影")
	check_eq(res.phantoms, ph)
	check_eq(res.total, base + extra)


func test_legend_pick_after_calamity_relic() -> void:
	var s := _bare_run()
	s.phase = RunState.Phase.RELIC
	s.relic_options = [Cards.relic_ids()[0]] as Array[StringName]
	check(s.choose_relic(0), "choose relic")
	check_eq(s.phase, RunState.Phase.REWARD)
	check(s.legend_reward, "传说三选一")
	check_eq(s.reward_options.size(), Rules.LEGEND_CHOICES)
	for id in s.reward_options:
		check_eq(Cards.get_def(id).rarity, 2, "%s 是传说" % id)
	var saved := RunState.from_dict(s.to_dict())
	check(saved.legend_reward, "存档保留")
	var pick := s.reward_options[0]
	s.choose_reward(0)
	check_eq(s.phase, RunState.Phase.MARKET)
	check(not s.legend_reward, "已结束")
	check(s.discard.has(pick), "加入牌组")


func test_no_legend_pool_goes_to_market() -> void:
	var s := _bare_run()
	s.max_rarity = 1
	s.phase = RunState.Phase.RELIC
	s.relic_options = [Cards.relic_ids()[0]] as Array[StringName]
	s.skip_relic()
	check_eq(s.phase, RunState.Phase.MARKET)
	for id in s.card_pool():
		check(Cards.get_def(id).rarity <= 1, "禁用传说")


# ---------- 复利（封金匣） ----------

## 牌桌上只有一张封金匣，带 stored 存量、封存过 2 次。
func _compound_run(stored: int = 1000) -> RunState:
	var s := _bare_run()
	var n := Growth.place(s.tree, &"bridge_sealcoin", Hex.DIRS[0], _t([Vector2i.ZERO], 0))
	n.stored = stored
	n.sealed = 2
	return s


func test_sealcoin_is_legend() -> void:
	var d := Cards.get_def(&"bridge_sealcoin")
	check_eq(d.rarity, 2, "封金匣是传说")
	check(d.compound, "带复利")
	check(d.seal_self and d.pulse_sap == 1 and int(d.value) == 2 and d.category == CardDef.Category.END, "保留原效果")
	var cap := "%d" % Rules.COMPOUND_SAP_CAP
	var mx := "%d" % roundi(1.0 + Rules.COMPOUND_PER_SAP * Rules.COMPOUND_SAP_CAP)
	check(d.desc.contains("%s×养分" % str(Rules.COMPOUND_PER_SAP)) and d.desc.contains("最多算 " + cap) and d.desc.contains("×" + mx),
		"描述数值与 Rules 一致：%s" % d.desc)


## 复利倍率的期望值（按 Rules 常量算，常量可调）。
func _cm(sap: int) -> float:
	return 1.0 + Rules.COMPOUND_PER_SAP * mini(sap, Rules.COMPOUND_SAP_CAP)


func test_compound_mult_by_sap() -> void:
	var s := _compound_run()
	for pair in [[0, _cm(0)], [10, _cm(10)], [20, _cm(20)], [30, _cm(30)]]:
		s.sap = pair[0]
		check(is_equal_approx(s.compound_mult(), pair[1]), "养分 %d → ×%s（实际 ×%s）" % [pair[0], pair[1], s.compound_mult()])


func test_compound_scales_pending_release() -> void:
	var s := _compound_run()
	s.sap = 0
	var base := s.pending_release()
	check(base > 0, "有存量")
	s.sap = 10
	check(absi(s.pending_release() - int(floor(base * _cm(10)))) <= 1, "养分 10：释放 ×%s" % _cm(10))
	s.sap = Rules.COMPOUND_SAP_CAP + 5
	check(absi(s.pending_release() - int(floor(base * _cm(Rules.COMPOUND_SAP_CAP)))) <= 1, "养分超过上限按上限算：×%s" % _cm(Rules.COMPOUND_SAP_CAP))


func test_compound_needs_sealcoin_on_board() -> void:
	var s := _bare_run()
	var n := Growth.place(s.tree, &"seal_wax", Hex.DIRS[0], _t([Vector2i.ZERO], 0))
	n.stored = 1000
	n.sealed = 2
	s.sap = 20
	check_eq(s.compound_mult(), 1.0, "没有封金匣：×1")
	var before := s.pending_release()
	s.sap = 0
	check_eq(s.pending_release(), before, "养分不影响释放")


func test_compound_off_under_prototype_rules() -> void:
	check(not Pulse.Context.prototype(1).compound)
	check(Pulse.Context.for_season(1).compound)
	var s := _compound_run()
	s.sap = 20
	check_eq(s.compound_mult(Pulse.Context.prototype(1)), 1.0, "原型规则下不生效")
	check(is_equal_approx(s.compound_mult(), _cm(20)))


func test_compound_stacks_with_break() -> void:
	var s := _compound_run()
	s.sap = 0
	var brk := Growth.place(s.tree, &"seal_break", Hex.DIRS[2], _t([Vector2i.ZERO], 2))
	var base := s.pending_release(1.0)  # 放下解印后再取基数（封印共鸣会变）
	check_eq(s._break_mult(), Rules.BREAK_PASSIVE_MULT)
	var with_break := s.pending_release()
	check(absi(with_break - int(floor(base * Rules.BREAK_PASSIVE_MULT))) <= 1, "解印被动 ×%s" % Rules.BREAK_PASSIVE_MULT)
	s.sap = 20
	check(absi(s.pending_release() - int(floor(base * Rules.BREAK_PASSIVE_MULT * _cm(20)))) <= 1, "与解印相乘")
	# 剪掉解印：立即释放 ×release_on_prune，再乘复利（按释放那一刻的养分）
	var x := Cards.get_def(&"seal_break").release_on_prune
	var expect := s.pending_release(x)
	check(absi(expect - int(floor(base * x * _cm(20)))) <= 1, "解印的修剪释放也乘复利")
	var score0 := s.score
	check(s.prune(brk.key) >= 0, "prune")
	check_eq(s.score - score0, expect)
	check_eq(s.tree.at(Hex.DIRS[0]).stored, 0, "已释放")


func test_compound_harvest_matches_preview() -> void:
	var s := _compound_run()
	s.sap = 10
	var pend := s.pending_release()
	s.score = s.target()
	var score0 := s.score
	check(s.can_harvest())
	check(s.harvest(), "harvest")
	check_eq(s.last_release, pend, "提前收获的释放与预计一致（先释放再加收获的养分）")
	check(s.score >= score0 + pend or s.score == Pulse.SCORE_CAP)


func test_compound_season_end_release() -> void:
	var s := _compound_run()
	s.sap = 20
	s.turn = s.turns_this_season()
	s.end_turn()
	# 最后一回合脉动后季末释放：用脉动结算后的养分
	check(s.last_release > 0, "季末释放")


func test_legend_pool_two_for_coin_and_seal() -> void:
	for starter_allowed in [[], [&"wood", &"coin", &"seal"]]:
		var s := RunState.create(1, &"trader", starter_allowed)
		var pool := s.legend_pool()
		for f in [&"coin", &"seal"]:
			var n := 0
			for id in pool:
				if Cards.get_def(id).has_family(f):
					n += 1
			check_eq(n, 2, "%s 流派有 2 张传说（允许 %s）" % [f, starter_allowed])


func test_compound_survives_save() -> void:
	var s := _compound_run()
	s.sap = 15
	var r := RunState.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	check(is_equal_approx(r.compound_mult(), s.compound_mult()), "读档后复利一致")
	check_eq(r.pending_release(), s.pending_release())
