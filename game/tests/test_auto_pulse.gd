extends "res://tests/base_test.gd"
## 连续脉动到季末（AutoPulse）：只是循环调用结束回合——固定种子下，连续脉动与逐回合手动脉动的季末结果完全一致。


## 用贪心 bot 把一局推进到第 y 年第 se 季的开头（不因未达标失败），再把手牌、牌库、弃牌全部移出，
## 造出「手牌全部打不出、也抽不到新牌」的局面。两次调用得到完全相同的局面。
func _stuck_run(run_seed: int, y: int, se: int) -> RunState:
	var b := Bot.make(Bot.Policy.GREEDY)
	var s := RunState.create(run_seed)
	s.ignore_targets = true
	var guard := 0
	while not (s.phase == RunState.Phase.PLAY and s.year == y and s.season == se and s.turn == 1):
		guard += 1
		if guard > 400:
			break
		match s.phase:
			RunState.Phase.PLAY:
				b.play_turn(s)
				if s.phase == RunState.Phase.PLAY:
					s.end_turn()
			RunState.Phase.DISCARD:
				b._discard(s)
			RunState.Phase.EVENT:
				b._choose_event(s)
			RunState.Phase.REWARD:
				b._choose_reward(s)
			RunState.Phase.RELIC:
				b._choose_relic(s)
			RunState.Phase.MARKET:
				b._shop(s)
				s.leave_market()
	s.exhausted.append_array(s.hand)
	s.exhausted.append_array(s.deck)
	s.exhausted.append_array(s.discard)
	s.hand.clear()
	s.hand_fresh.clear()
	s.deck.clear()
	s.discard.clear()
	s.ignore_targets = false
	return s


func _same_result(a: RunState, m: RunState, label: String) -> void:
	check_eq(a.phase, m.phase, label + " phase")
	check_eq(a.score, m.score, label + " score")
	check_eq(a.sap, m.sap, label + " sap")
	check_eq(a.heat, m.heat, label + " heat")
	check_eq(a.year, m.year, label + " year")
	check_eq(a.season, m.season, label + " season")
	check_eq(a.log_lines, m.log_lines, label + " log")
	check_eq(a.history, m.history, label + " history")
	check_eq(a.rng.state, m.rng.state, label + " rng")
	check_eq(AutoPulse.tree_sig(a.tree), AutoPulse.tree_sig(m.tree), label + " tree")


func test_auto_pulse_matches_manual_pulses() -> void:
	var cases := [[3, 1, 1], [7, 1, 2], [11, 1, 3], [5, 1, Rules.CALAMITY_STAGE], [9, 2, 1]]
	var drove := 0
	for c in cases:
		var label := "seed %d y%d s%d" % c
		var auto := _stuck_run(c[0], c[1], c[2])
		var manual := _stuck_run(c[0], c[1], c[2])
		check_eq(auto.to_dict(), manual.to_dict(), label + " same start")
		check(AutoPulse.offered(auto), label + " offered when nothing is playable")
		var guard := 0
		while auto.phase == RunState.Phase.PLAY and guard < 20:
			guard += 1
			if AutoPulse.offered(auto):
				drove += 1
				var why := AutoPulse.drive(auto, func(): auto.end_turn())
				check(why != "", label + " drive returns a reason")
			else:
				auto.end_turn()
		guard = 0
		while manual.phase == RunState.Phase.PLAY and guard < 20:
			guard += 1
			manual.end_turn()
		check(auto.phase != RunState.Phase.PLAY, label + " reached season end")
		_same_result(auto, manual, label)
	check(drove >= cases.size(), "auto pulse used in every case")


func test_forecast_is_exact_and_pure() -> void:
	var s := _stuck_run(3, 1, 2)
	var before := s.to_dict()
	var f := AutoPulse.forecast(s)
	check_eq(s.to_dict(), before, "forecast leaves the run untouched")
	check_eq(f.size(), AutoPulse.remaining(s), "one forecast per remaining pulse")
	var real: Array[int] = []
	while s.phase == RunState.Phase.PLAY:
		real.append(s.end_turn().total)
	check_eq(f, real, "no draws, no plays: forecast equals the actual pulses")


func test_offer_and_exits() -> void:
	var s := RunState.create(1)
	check(not AutoPulse.offered(s), "turn 1 with a playable hand: not offered")
	var st := _stuck_run(1, 1, 1)
	check(AutoPulse.offered(st), "stuck: offered")
	var ex := AutoPulse.exits(st)
	check(st.tree.size() <= 1 or ex.size() > 0, "prune / transplant listed as exits while available")
	st.prunes = 0
	st.transplants = 0
	st.sap = 0
	check(AutoPulse.exits(st).is_empty() or st.can_harvest(), "no exits left")
	st.turn = st.turns_this_season()
	check(not AutoPulse.offered(st), "last turn: plain pulse, no button")


func test_forecast_text() -> void:
	check_eq(AutoPulse.forecast_text([210, 210, 210] as Array[int]), "+210×3")
	check(AutoPulse.forecast_text([10, 20] as Array[int]).contains("30"), "different totals: show the sum")


func test_stop_when_target_reached() -> void:
	var s := _stuck_run(3, 1, 1)
	s.score = s.target() - 1
	var why := AutoPulse.drive(s, func(): s.end_turn())
	if s.phase == RunState.Phase.PLAY:
		check(why.begins_with("达标"), "stops on reaching the target: " + why)
