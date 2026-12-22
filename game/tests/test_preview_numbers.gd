extends "res://tests/base_test.gd"
## 放牌预览和「下次脉动预计」口径一致（票 preview-number-unify）：
## 悬停/文本接口里「下次脉动 A → B」的 B == 放下后的 preview().total == 结束回合实得的分。

const SEASON := preload("res://scenes/season/season.gd")
const HARNESS := preload("res://tools/play_harness.gd")


func _set_hand(s: RunState, cards: Array) -> void:
	s.hand.clear()
	s.hand_fresh.clear()
	for c in cards:
		s.hand.append(StringName(c))
		s.hand_fresh.append(false)


## 第 i 张手牌任选一个能放的格子（取第一个）。
func _first_target(s: RunState, i: int) -> Vector2i:
	for k in s.targets_for_hand(i):
		return k
	return Vector2i(-999, -999)


## 驼队放下时花 3 养分，银行 +3×当前养分：旧预览按扣费前的养分算，放下后的「下次脉动预计」会更低。
func test_play_cost_card_preview_matches_after_place() -> void:
	var s := RunState.create(5)
	s.plays = 5
	s.sap = 12
	_set_hand(s, [&"coin_bank"])
	var k0 := _first_target(s, 0)
	check(s.place(0, k0), "银行应能放下")
	_set_hand(s, [&"coin_caravan"])
	check(s.targets_for_hand(0).size() > 0, "驼队应有可放位置")
	var checked := 0
	for k in s.targets_for_hand(0).keys():
		var pv := s.preview_place(0, k)
		var ex := s.explained_place(0, k)
		check(ex != null)
		check_eq(ex.total, pv, "explained_place 与 preview_place 同一个数")
		var c := RunState.from_dict(s.to_dict())
		var before := c.preview().total
		check(c.place(0, k))
		check_eq(c.preview().total, pv, "预览 %d→%d，放下后下次脉动预计应同为 %d" % [before, pv, pv])
		check_eq(c.end_turn().total, pv, "结束回合实得 == 预览")
		checked += 1
	check(checked > 0)
	# 银行在树上时，扣不扣 3 养分确实会让数字不同：保证这条测试测到了出牌费
	var t := s.tree_after_place(0, _first_target(s, 0))
	check(Pulse.resolve(t, s.ctx()).total != s.preview_place(0, _first_target(s, 0)), "不扣费的旧算法应与新预览不同")


## 规划者 bot 打几局：每一次放牌，预览的 B 都等于放下后的「下次脉动预计」；每次结束回合实得也等于它。
func test_bot_games_preview_equals_next_pulse() -> void:
	var placements := 0
	for fam in [&"", &"coin", &"gear"]:
		var b := Bot.make(Bot.Policy.PLANNER, fam)
		var s := RunState.create(17, Bot.STARTER_FOR.get(fam, &"gardener"))
		s.ignore_targets = true
		var guard := 0
		while s.phase != RunState.Phase.LOST and s.phase != RunState.Phase.WON and s.year <= 1 and guard < 400:
			guard += 1
			match s.phase:
				RunState.Phase.PLAY:
					for _n in 10:
						if s.plays <= 0:
							break
						var best: Dictionary = b._best_placement(s)
						if best.is_empty() or s.preview_place(best.i, best.k) < 0:
							break
						var pv := s.preview_place(best.i, best.k)
						check_eq(s.explained_place(best.i, best.k).total, pv)
						s.place(best.i, best.k)
						check_eq(s.preview().total, pv, "放下 %s 后" % s.tree.at(best.k).type)
						placements += 1
					if s.phase == RunState.Phase.PLAY:
						var want := s.preview().total
						check_eq(s.end_turn().total, want, "结束回合实得 == 下次脉动预计")
				RunState.Phase.DISCARD: b._discard(s)
				RunState.Phase.EVENT: b._choose_event(s)
				RunState.Phase.REWARD: b._choose_reward(s)
				RunState.Phase.RELIC: b._choose_relic(s)
				RunState.Phase.MARKET:
					b._shop(s)
					s.leave_market()
	check(placements > 20, "放牌次数太少：%d" % placements)


## 文案：总分在前，差值标 +N；界面和文本接口同一写法。
func test_pulse_change_text() -> void:
	check_eq(SEASON.pulse_change_text(44, 52), "44 → 52（+8）")
	check_eq(SEASON.pulse_change_text(44, 52, false), "52（+8）")
	check_eq(SEASON.pulse_change_text(52, 44, false), "44（−8）")
	check_eq(SEASON.pulse_change_text(5, 5), "5 → 5（±0）")
	check_eq(HARNESS.pulse_change_text(44, 52), "44→52（+8）")
	check_eq(HARNESS.pulse_change_text(52, 44), "52→44（-8）")


## 回合之间故意不同：脉动后末梢成熟，下一回合开头的下次脉动会变。文本接口把它单独标出来，
## 差值正好等于标出来的那一项（下回合开头实际的 preview().total − 这次脉动实得）。
func test_between_turns_difference_is_labelled() -> void:
	var s := RunState.create(3)
	var labelled := 0
	for t in Rules.TURNS - 1:
		var b := Bot.make(Bot.Policy.GREEDY)
		b.play_turn(s)
		if s.phase != RunState.Phase.PLAY:
			break
		var p := s.preview().total
		var nxt := HARNESS.next_turn_pulse(s)
		check_eq(s.preview().total, p, "next_turn_pulse 不能改动局面")
		var txt := HARNESS.end_turn_text(s)
		var got := s.end_turn().total
		check_eq(got, p, "结束回合实得 == next_pulse")
		if s.phase != RunState.Phase.PLAY:
			break
		check_eq(nxt, s.preview().total, "标出来的下回合开头分数 == 实际")
		check(txt.contains("下次脉动 " + HARNESS.pulse_change_text(p, nxt)), txt)
		check_eq(SEASON.new_turn_text(p, nxt), "新回合 · 下次脉动 " + SEASON.pulse_change_text(p, nxt))
		if nxt != p:
			labelled += 1
	check(labelled > 0, "这局应至少有一回合因成熟而变化")
	# 季末最后一回合不写下回合
	s.turn = s.turns_this_season()
	if s.phase == RunState.Phase.PLAY:
		check_eq(HARNESS.next_turn_pulse(s), -1)


## 文本接口的「结束回合」不再写「预计 +X」（易被当成放牌增量），而是写明本次得分 = next_pulse 和本季累计变化。
func test_harness_end_turn_text() -> void:
	var s := RunState.create(9)
	s.score = 40
	var p := s.preview().total
	var txt := HARNESS.end_turn_text(s)
	check(txt.contains("本次得 %d 分" % p), txt)
	check(txt.contains("%d→%d" % [40, 40 + p]), txt)
	check(not txt.contains("预计 +"), txt)
