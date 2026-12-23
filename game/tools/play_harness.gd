extends SceneTree
## 文本试玩接口：让外部程序（LLM 扮演的玩家）通过标准输入输出玩完整一局。
## godot --headless --path game -s tools/play_harness.gd -- <seed> <mode> [starter]
##   mode：stdin  每个决策点输出一行 "@@STATE <json>"，从标准输入读一个选项编号（或 "quit"）
##         bot    用规划者 Bot 自动玩（自检：结果应与 balance_sim 同种子一致），仍输出每步状态
##         random 每步随机选一个选项（自检：所有选项都能执行、不会卡死）
##   starter：启程者 id；省略时 stdin 模式第一步让玩家选，其他模式用 gardener。
##   第 4 个参数（bot 模式）：Bot 主流派，省略 = 不限（与 balance_sim 的 any 一致）。
## 结束时输出 "@@END <json>"。只用内存，不读写 user://。

const MAX_STEPS := 4000
const TOP_PLACEMENTS := 4
const TOP_PRUNES := 3

var s: RunState
var mode := "stdin"
var rng := RandomNumberGenerator.new()
var _pending: Array = []


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var run_seed := int(a[0]) if a.size() > 0 else 1
	mode = a[1] if a.size() > 1 else "stdin"
	var starter: StringName = StringName(a[2]) if a.size() > 2 else &""
	rng.seed = run_seed
	Cards.ensure_loaded()
	_emit("RULES", {"text": Rules.help_text()})
	if starter == &"":
		starter = _choose_starter() if mode == "stdin" else &"gardener"
	s = RunState.create(run_seed, starter)
	_pending = s.log_lines.duplicate()
	_pending.reverse()
	s.logged.connect(func(t): _pending.append(t))
	var bot := Bot.make(Bot.Policy.PLANNER, StringName(a[3]) if a.size() > 3 else &"")
	var steps := 0
	var quit_early := false
	while s.phase != RunState.Phase.LOST and s.phase != RunState.Phase.WON and steps < MAX_STEPS:
		steps += 1
		var opts := options()
		_emit("STATE", {"step": steps, "state": state(), "events": _new_log(), "options": opts.map(func(o): return o.text)})
		if mode == "bot":
			_bot_step(bot)
			continue
		var pick := -1
		if mode == "random":
			pick = rng.randi_range(0, opts.size() - 1)
		else:
			var line := OS.read_string_from_stdin(4096).strip_edges()
			if line == "quit" or line == "":
				quit_early = true
				break
			pick = clampi(int(line), 0, opts.size() - 1)
		execute(opts[pick])
	_emit("END", {"won": s.phase == RunState.Phase.WON, "lost": s.phase == RunState.Phase.LOST,
		"quit": quit_early, "year": s.year, "season": s.season, "score": s.score,
		"loss_reason": s.loss_reason, "stuck_total": s.stuck_total, "steps": steps, "events": _new_log(), "history": s.history})
	quit()


func _emit(tag: String, d: Dictionary) -> void:
	print("@@%s %s" % [tag, JSON.stringify(d)])


func _focus_of(starter: StringName) -> StringName:
	for f in Bot.STARTER_FOR:
		if Bot.STARTER_FOR[f] == starter:
			return f
	return &""


func _choose_starter() -> StringName:
	var ids := Cards.starter_ids()
	var texts: Array = []
	for id in ids:
		var st := Cards.starter(id)
		texts.append("选择启程者「%s」：%s" % [st.display_name, st.desc])
	_emit("STATE", {"step": 0, "state": {"phase": "选择启程者"}, "events": [], "options": texts})
	var line := OS.read_string_from_stdin(4096).strip_edges()
	return ids[clampi(int(line), 0, ids.size() - 1)]


func _new_log() -> Array:
	var out := _pending
	_pending = []
	return out


# ---------- 状态描述（给人看的，不是存档） ----------

func _card(id: StringName) -> String:
	var d := Cards.get_def(id)
	return "%s〔%s〕%s" % [d.display_name, d.tag_line(), d.desc]


func _pos(k: Vector2i) -> String:
	return "(%d,%d)" % [k.x, k.y]


func state() -> Dictionary:
	var ph: String = RunState.Phase.keys()[s.phase]
	var d := {
		"phase": ph, "season": s.season_label(), "turn": "%d/%d" % [s.turn, s.turns_this_season()],
		"score": s.score, "target": s.target(), "sap": s.sap, "plays_left": s.plays, "prunes_left": s.prunes,
		"deck_size": s.deck.size(), "discard_size": s.discard.size(),
		"relics": s.relics.map(func(r): return "%s：%s" % [Cards.relic(r).display_name, Cards.relic(r).desc]),
	}
	if s.is_calamity() and s.calamity != &"":
		var cd := Cards.calamity(s.calamity)
		d["calamity"] = "%s：%s" % [cd.display_name, cd.desc]
	else:
		d["season_trait"] = Rules.season_trait(s.season)
	if s.phase == RunState.Phase.PLAY or s.phase == RunState.Phase.DISCARD:
		var hand: Array = []
		for i in s.hand.size():
			hand.append(_card(s.hand[i]) + ("（刚剪下，下回合才能用）" if s.is_fresh(i) else ""))
		d["hand"] = hand
		var res := s.preview()
		d["next_pulse"] = res.total
		d["projected_season_total"] = s.projected_total()
		var nodes: Array = []
		for n: TreeNode in s.tree.nodes.values():
			if n.is_seed():
				continue
			var line := "%s %s" % [_pos(n.key), Cards.get_def(n.type).display_name]
			if not n.parents.is_empty():
				line += " ←%s" % ",".join(n.parents.map(func(p): return _pos(p)))
			if res.tips.has(n.key):
				line += " 末梢收获%d" % int(res.contrib.get(n.key, 0))
			if n.age > 0:
				line += " 成熟%d" % n.age
			if not n.marks.is_empty():
				line += " 年轮:" + ",".join(n.marks)
			nodes.append(line)
		d["tree"] = nodes
		d["free_buds"] = s.free_buds()
		if not res.patterns.is_empty():
			d["patterns"] = res.patterns.map(func(p): return p.label)
		if not res.resonance.is_empty():
			d["resonance"] = res.resonance
		var wp := s.wither_preview()
		if not wp.is_empty():
			d["winter_wither_preview"] = wp.map(func(k): return _pos(k))
	if s.phase == RunState.Phase.EVENT:
		var ev: Dictionary = RunEvents.LIST[s.event_id]
		d["event"] = "%s：%s" % [ev.title, ev.text]
	if s.phase == RunState.Phase.MARKET:
		d["deck"] = s.deck_counts().keys().map(func(t): return "%s×%d" % [Cards.get_def(t).display_name, s.deck_counts()[t]])
	return d


# ---------- 选项 ----------

func options() -> Array:
	var out: Array = []
	match s.phase:
		RunState.Phase.PLAY:
			if s.can_harvest():
				out.append({"text": "提前收获：本季已达标，立刻结束本季（+%d 养分）" % s.harvest_sap(), "do": "harvest"})
			out.append_array(_placements())
			out.append_array(_prunes())
			if s.can_redraw():
				out.append({"text": "花 %d 养分重抽手牌" % Rules.REDRAW_COST, "do": "redraw"})
			if s.can_shed():
				for i in s.hand.size():
					out.append({"text": "疏枝（每季限 1 次）：弃掉%s，+%d 养分，本回合多 1 次修剪" % [Cards.get_def(s.hand[i]).display_name, Rules.SHED_SAP], "do": "shed", "i": i})
			out.append({"text": end_turn_text(s), "do": "end_turn"})
		RunState.Phase.DISCARD:
			for i in s.hand.size():
				out.append({"text": "手牌超出上限，弃掉：%s" % Cards.get_def(s.hand[i]).display_name, "do": "discard", "i": i})
		RunState.Phase.EVENT:
			var opts: Array = RunEvents.LIST[s.event_id].options
			for i in opts.size():
				var why := RunEvents.blocked(s, s.event_id, i)
				if why == "":
					out.append({"text": opts[i].label, "do": "event", "i": i})
			if out.is_empty():
				out.append({"text": opts[opts.size() - 1].label, "do": "event", "i": opts.size() - 1})
		RunState.Phase.REWARD:
			var pre := "传说之选：" if s.legend_reward else "选一张牌加入牌组："
			for i in s.reward_options.size():
				out.append({"text": pre + _card(s.reward_options[i]), "do": "reward", "i": i})
			out.append({"text": "跳过，不拿牌", "do": "skip_reward"})
		RunState.Phase.RELIC:
			for i in s.relic_options.size():
				var r := Cards.relic(s.relic_options[i])
				if not s.relics_full():
					out.append({"text": "拿器物「%s」：%s" % [r.display_name, r.desc], "do": "relic", "i": i, "r": -1})
				else:
					for j in s.relics.size():
						out.append({"text": "拿器物「%s」（%s），换掉「%s」" % [r.display_name, r.desc, Cards.relic(s.relics[j]).display_name], "do": "relic", "i": i, "r": j})
			out.append({"text": "跳过，不拿器物", "do": "skip_relic"})
		RunState.Phase.MARKET:
			for i in s.market_cards.size():
				var id := s.market_cards[i]
				if s.sap >= s.card_price(id):
					out.append({"text": "买牌（%d 养分）：%s" % [s.card_price(id), _card(id)], "do": "buy_card", "i": i})
			for i in s.market_relics.size():
				var id := s.market_relics[i]
				if s.sap >= s.relic_price(id) and not s.relics_full():
					out.append({"text": "买器物（%d 养分）：%s——%s" % [s.relic_price(id), Cards.relic(id).display_name, Cards.relic(id).desc], "do": "buy_relic", "i": i})
			var rp := s.service_price(Rules.REMOVE_CARD_PRICE)
			if s.sap >= rp:
				for t in s.deck_counts():
					out.append({"text": "花 %d 养分从牌组删去一张：%s" % [rp, Cards.get_def(t).display_name], "do": "remove", "t": t})
			for t in s.deck_counts():
				if s.can_refine(t):
					out.append({"text": "花 %d 养分精炼：%s" % [s.service_price(Rules.REFINE_PRICE), Cards.get_def(t).display_name], "do": "refine", "t": t})
			out.append({"text": "离开集市（剩 %d 养分）" % s.sap, "do": "leave"})
	return out


## 「下次脉动」变化：总分在前，差值标 +N（与 season.gd 的 pulse_change_text 同一写法）。
static func pulse_change_text(before: int, after: int) -> String:
	var d := after - before
	return "%d→%d（%s）" % [before, after, "±0" if d == 0 else ("%+d" % d)]


## 结束回合选项：写明这次脉动的分数就是「下次脉动」那个数，以及它会让本季累计从多少变成多少。
## 季内还有下一回合时，再写出下一回合开头（不出牌）的下次脉动：脉动后末梢成熟、养分和回合加成变化，
## 分数会和这次不同——这是放牌预览「A→B」之后又看到更大的数的来源，标出来免得对不上。
static func end_turn_text(st: RunState) -> String:
	var p := st.preview().total
	var txt := "结束回合（脉动：本次得 %d 分，就是 next_pulse；本季累计 %d→%d" % [p, st.score, mini(st.score + p, Pulse.SCORE_CAP)]
	var nxt := next_turn_pulse(st)
	if nxt >= 0:
		txt += "；脉动后树会成熟，下回合开头的下次脉动 %s" % pulse_change_text(p, nxt)
	return txt + "）"


## 结束这一回合后、下一回合开头（还没出牌）的下次脉动；本季已是最后一回合或不再是出牌阶段时返回 -1。不改动传入的局面。
static func next_turn_pulse(st: RunState) -> int:
	if st.phase != RunState.Phase.PLAY or st.turn >= st.turns_this_season():
		return -1
	var c := RunState.from_dict(st.to_dict())
	c.ignore_targets = true
	if c.end_turn() == null or c.phase != RunState.Phase.PLAY:
		return -1
	return c.preview().total


func _placements() -> Array:
	var out: Array = []
	var seen := {}
	var now := s.preview().total
	for i in s.hand.size():
		var type := s.hand[i]
		if seen.has(type):
			continue
		seen[type] = true
		var tg := s.targets_for_hand(i)
		var cands: Array = []
		for k in tg:
			cands.append({"k": k, "v": s.preview_place(i, k)})
		cands.sort_custom(func(x, y): return x.v > y.v)
		for c in cands.slice(0, TOP_PLACEMENTS):
			var info: Growth.Target = tg[c.k]
			var parent := ""
			if info != null and not info.parents.is_empty():
				parent = "，接在" + "+".join(info.parents.map(func(pk): return _pos(pk) + ("树心" if pk == TreeModel.SEED_KEY else Cards.get_def(s.tree.at(pk).type).display_name))) + "后"
			out.append({"text": "放「%s」到%s%s：下次脉动 %s（共 %d 个可放位置）" % [Cards.get_def(type).display_name, _pos(c.k), parent, pulse_change_text(now, c.v), cands.size()],
				"do": "place", "i": i, "k": c.k})
	return out


func _prunes() -> Array:
	if not s.can_prune():
		return []
	var cands: Array = []
	for n: TreeNode in s.tree.nodes.values():
		if n.is_seed():
			continue
		var p := s.preview_prune(n.key)
		if p.is_empty() or int(p.count) > 3:
			continue
		cands.append({"k": n.key, "p": p})
	cands.sort_custom(func(x, y): return int(x.p.total) + int(x.p.gain) > int(y.p.total) + int(y.p.gain))
	var out: Array = []
	var when := "树长满了：剪下的牌本回合就能再打（每回合 1 次）" if s.stuck_prune_ready() else "下回合可再打"
	for c in cands.slice(0, TOP_PRUNES):
		out.append({"text": "修剪%s「%s」（共 %d 张回手牌，%s，+%d 养分，脉动变为 %d）" % [_pos(c.k), Cards.get_def(s.tree.at(c.k).type).display_name, int(c.p.count), when, int(c.p.gain), int(c.p.total)],
			"do": "prune", "k": c.k})
	return out


func execute(o: Dictionary) -> void:
	match o.do:
		"harvest": s.harvest()
		"place": s.place(o.i, o.k)
		"prune": s.prune(o.k)
		"redraw": s.redraw()
		"shed": s.shed(o.i)
		"end_turn": s.end_turn()
		"discard": s.discard_card(o.i)
		"event": s.choose_event(o.i)
		"reward": s.choose_reward(o.i)
		"skip_reward": s.skip_reward()
		"relic": s.choose_relic(o.i, o.r)
		"skip_relic": s.skip_relic()
		"buy_card": s.buy_card(o.i)
		"buy_relic": s.buy_relic(o.i)
		"remove": s.remove_card(o.t)
		"refine": s.refine(o.t)
		"leave": s.leave_market()


# ---------- Bot 自检 ----------
## 与 Bot.run_game 的主循环一致（不含统计），用来确认接口层没有改变规则结果。
func _bot_step(bot: Bot) -> void:
	match s.phase:
		RunState.Phase.PLAY:
			if s.can_harvest():
				s.harvest()
				return
			bot.play_turn(s)
			if s.phase == RunState.Phase.DISCARD:
				return
			s.end_turn()
		RunState.Phase.DISCARD:
			bot._discard(s)
		RunState.Phase.EVENT:
			bot._choose_event(s)
		RunState.Phase.REWARD:
			bot._choose_reward(s)
		RunState.Phase.RELIC:
			bot._choose_relic(s)
		RunState.Phase.MARKET:
			bot._shop(s)
			s.leave_market()
