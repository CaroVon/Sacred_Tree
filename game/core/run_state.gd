class_name RunState
extends RefCounted
## 一局游戏的完整状态与所有玩家行动。不依赖任何节点，可在无头模式下驱动（测试、平衡模拟）。
## 流程：每年 春→夏→秋→冬→天灾季；每季达标（或提前收获）后选牌→集市→下一季；
## 天灾季达标后选器物→集市→下一年（牌桌外扩一圈）。

enum Phase { PLAY, REWARD, RELIC, MARKET, LOST, WON, DISCARD, EVENT }

const SAVE_VERSION := 3

signal changed
signal logged(text: String)

var rng := RandomNumberGenerator.new()
var seed_value: int = 0
## 启程者与本局允许出现的流派（空 = 全部）。
var starter: StringName = &"gardener"
var families_allowed: Array[StringName] = []
var year: int = 1
var season: int = 1
var turn: int = 1
var score: int = 0
var sap: int = 0
var tree: TreeModel
var deck: Array[StringName] = []
var discard: Array[StringName] = []
var hand: Array[StringName] = []
## 与 hand 平行：为真表示这张牌是本回合剪下/退回的，下回合才能打出（卡死时的修剪例外，见 stuck_prune_ready()）。
var hand_fresh: Array[bool] = []
## 燃尽的牌：本季移出，季初回到牌组。
var exhausted: Array[StringName] = []
var plays: int = Rules.PLAYS
var prunes: int = Rules.PRUNES
var transplants: int = Rules.TRANSPLANTS
var phase: Phase = Phase.PLAY
var reward_options: Array[StringName] = []
## 当前的选牌是天灾季后的「传说三选一」。
var legend_reward: bool = false
var relic_options: Array[StringName] = []
var relics: Array[StringName] = []
## 本年的天灾，以及已经出现过的天灾（尽量不重复）。
var calamity: StringName = &""
var seen_calamities: Array[StringName] = []
## 集市里本次可买的牌、器物（买走后从列表中移除）。
var market_cards: Array[StringName] = []
var market_relics: Array[StringName] = []
## 落叶等效果：下次脉动所有末梢的加成。
var next_tip_bonus: int = 0
## 熔炉流派：火候（整局累积）、累计燃烧牌数、下次脉动的总分倍率（余烬）。
var heat: int = 0
var burned_total: int = 0
var next_total_mult: float = 1.0
## 商会流派：本局在集市累计花费的养分（账本）。
var spent_total: int = 0
## 局间事件：当前事件、本局遇到过的事件、刚选完的结果（界面显示用）。
var event_id: StringName = &""
var seen_events: Array[StringName] = []
var event_result: Array[String] = []
## 事件留下的效果：下次集市的价格倍率、下一季第一回合额外的移栽次数。
var market_discount: float = 1.0
var bonus_transplants: int = 0
## 最近一次封存释放的总量（界面演出用，不存档）。
var last_release: int = 0
## 平衡模拟用：不因未达标而失败（不存档）。
var ignore_targets: bool = false
## 卡池允许的最高稀有度（模拟用：1 = 禁用传说），不存档。
var max_rarity: int = 2
## 天灾后的传说之选（模拟用开关），不存档。
var legend_pick: bool = true
## 卡池里禁用的牌（模拟用），不存档。
var banned: Array[StringName] = []
## 本季天灾已经从牌桌上移走的牌数（上限 Rules.CALAMITY_REMOVE_CAP）。
var calamity_removed: int = 0
## 本季被天灾送回手牌的张数：手牌上限临时放宽这么多，不会因为天灾被迫弃牌。
var calamity_hand_bonus: int = 0
## 每季记录：{y, s, score, target}；最高一次脉动；贡献最高的末梢；本季无牌可打的回合数。
var history: Array = []
var best_pulse: Dictionary = {}
var best_tip: Dictionary = {}
var stuck_turns: int = 0
## 疏枝（卡死时的出口）：本季是否已用过；本回合是否还留着疏枝给的那次修剪（它没有堆肥桶加成）。
var shed_used: bool = false
var shed_prune: bool = false
## 卡死修剪：本回合是否已用过「卡死时剪下的牌本回合可再打」（每回合限 1 次）。
var stuck_prune_used: bool = false
## 本局累计无牌可打的回合数（复盘用）与上一季的超额档位（界面显示）。
var stuck_total: int = 0
var last_overkill: int = 0
## 输掉时的原因（复盘用）。
var loss_reason: String = ""
## 最近一次天灾移走/打乱的格子（界面闪红用，不存档）。
var last_calamity_hit: Array = []
var last_pulse: Pulse.Result
var log_lines: Array[String] = []


## run_seed < 0 随机；starter_id 选启程者；allowed 为已解锁的流派（空 = 全部，测试与模拟用）。
static func create(run_seed: int = -1, starter_id: StringName = &"gardener", allowed: Array = []) -> RunState:
	var s := RunState.new()
	if run_seed < 0:
		s.rng.randomize()
		run_seed = s.rng.randi()
	s.seed_value = run_seed
	s.rng.seed = run_seed
	s.starter = starter_id
	for f in allowed:
		s.families_allowed.append(StringName(f))
	s.tree = TreeModel.create(Rules.radius_for_year(1))
	Land.scatter(s.tree, s.rng, Rules.START_LAND)
	Land.scatter(s.tree, s.rng, {Land.SPECIALS[s.rng.randi_range(0, Land.SPECIALS.size() - 1)]: 1}, 3)
	var st := Cards.starter(starter_id)
	var start_deck: Dictionary = st.deck if st and not st.deck.is_empty() else Rules.START_DECK
	for t in start_deck:
		for i in int(start_deck[t]):
			s.deck.append(StringName(t))
	if st and st.relic != &"" and Cards.relic(st.relic):
		s.relics.append(st.relic)
	s.shuffle(s.deck)
	s._pick_calamity()
	s._reset_turn()
	s.draw()
	s.add_log("神树之种落地。第一年春季开始。")
	return s


# ---------- 查询 ----------

func has_relic(id: StringName) -> bool:
	return relics.has(id)


func ctx() -> Pulse.Context:
	var c := Pulse.Context.for_season(season, year)
	if is_calamity() and calamity == &"eclipse":
		c.maturity = false
		c.eclipse = true
	if is_calamity() and calamity == &"drought":
		c.seed_out = maxi(1, c.seed_out / 2)
	c.seed_extra_port = has_relic(&"root")
	if has_relic(&"ruler"):
		c.long_depth -= 1
	if has_relic(&"beehive"):
		c.aura_extra += 2
	if has_relic(&"knife"):
		c.graft_mult *= 1.5
	if has_relic(&"dew") and turn == 1:
		c.total_mult *= 2.0
	c.tip_bonus = next_tip_bonus
	c.total_mult *= next_total_mult
	c.turn = turn
	c.turns_total = turns_this_season()
	c.sap = sap
	c.heat = heat
	c.burned_total = burned_total
	c.relic_count = relics.size()
	c.spent = spent_total
	for f in CardDef.FAMILY_NAMES:
		if has_relic(StringName("badge_" + String(f))):
			c.res_discount[f] = 1
	c.link_extra = 1 if has_relic(&"oilcan") else 0
	c.star_turn_bonus = 1 if has_relic(&"orrery") else 0
	c.pairs_any = has_relic(&"twofaced")
	c.mirror_extra = 0.05 if has_relic(&"silvering") else 0.0
	return c


## 某流派当前的共鸣层数（含徽章减免）。
func res_tier(f: StringName) -> int:
	var cnt := int(Pulse.family_counts(tree).get(f, 0))
	if cnt > 0 and has_relic(StringName("badge_" + String(f))):
		cnt += 1
	return Pulse.resonance_tier(cnt)


func preview() -> Pulse.Result:
	return Pulse.resolve(tree, ctx())


## 带逐步算式的预览（界面解释用）。
func explained(t: TreeModel = null) -> Pulse.Result:
	var c := ctx()
	c.explain = true
	return Pulse.resolve(t if t else tree, c)


## 打出第 i 张手牌之后的计分上下文：和 place() 一样先扣掉出牌费（养分会影响 sap_add / sap_mul / pulse_cost 的牌）。
## 放牌预览都用它，这样「下次脉动 A → B」里的 B 就是放下后右栏「下次脉动预计」和结束回合实得的分数。
func ctx_after_play(i: int) -> Pulse.Context:
	var c := ctx()
	if i >= 0 and i < hand.size():
		c.sap = sap - Cards.get_def(hand[i]).play_cost
	return c


## 放下第 i 张手牌到 k 之后的带算式预览（界面解释用）；不能放返回 null。
func explained_place(i: int, k: Vector2i) -> Pulse.Result:
	var t := tree_after_place(i, k)
	if t == null:
		return null
	var c := ctx_after_play(i)
	c.explain = true
	return Pulse.resolve(t, c)


## 放下第 i 张手牌到 k 之后的树（不修改当前状态）；不能放返回 null。
func tree_after_place(i: int, k: Vector2i) -> TreeModel:
	var info: Growth.Target = targets_for_hand(i).get(k)
	if info == null:
		return null
	var t := tree.copy()
	Growth.place(t, hand[i], k, info)
	return t


func target() -> int:
	var t := Rules.target(season, year)
	if is_calamity() and has_relic(&"almanac"):
		t = int(t * 0.8)
	return t


func turns_this_season() -> int:
	return Rules.turns(season) + (1 if has_relic(&"hourglass") and not is_calamity() else 0)


func is_calamity() -> bool:
	return Rules.is_calamity(season)


func season_label() -> String:
	return "第%d年 · %s%s" % [year, Rules.season_name(season), "" if is_calamity() else "季"]


func hand_limit() -> int:
	return _base_hand_limit() + calamity_hand_bonus


func _base_hand_limit() -> int:
	return Rules.hand_size(season) + (1 if has_relic(&"basket") else 0)


func prunes_per_turn() -> int:
	return Rules.PRUNES + (1 if has_relic(&"shears") else 0)


func plays_this_turn() -> int:
	var p := Rules.plays_per_turn(season)
	if has_relic(&"chime") and turn == turns_this_season():
		p += 1
	return p


func compost_extra() -> int:
	return 1 if has_relic(&"compost") else 0


func is_fresh(i: int) -> bool:
	return i >= 0 and i < hand_fresh.size() and hand_fresh[i]


func targets_for_hand(i: int) -> Dictionary:
	if i < 0 or i >= hand.size() or plays <= 0 or phase != Phase.PLAY or is_fresh(i):
		return {}
	if sap < Cards.get_def(hand[i]).play_cost:
		return {}
	return Growth.targets_for(tree, hand[i], ctx())


func can_play(i: int) -> bool:
	return not targets_for_hand(i).is_empty()


func can_prune() -> bool:
	return phase == Phase.PLAY and prunes > 0 and tree.size() > 1


## 疏枝：手牌全部打不出时，可弃 1 张手牌换 1 养分，并获得本回合 1 次免费修剪；每季限 1 次。
## c 为计分规则（默认当前规则）；原型规则（Pulse.Context.prototype）下不生效。
func can_shed(c: Pulse.Context = null) -> bool:
	if c == null:
		c = ctx()
	return c.relief and not shed_used and hand_stuck()


## 疏枝：弃掉第 i 张手牌（进弃牌堆），+Rules.SHED_SAP 养分，本回合修剪次数 +1。
func shed(i: int) -> bool:
	if i < 0 or i >= hand.size() or not can_shed():
		return false
	var t := _remove_hand(i)
	discard.append(t)
	sap += Rules.SHED_SAP
	prunes += 1
	shed_used = true
	shed_prune = true
	add_log("疏枝：弃掉%s，得 %d 养分，本回合多 1 次修剪" % [Cards.get_def(t).display_name, Rules.SHED_SAP])
	changed.emit()
	return true


## 卡死修剪：手牌全部打不出时（与疏枝同口径：hand_stuck()）的这次修剪，剪下的牌不标「刚剪下」，
## 本回合就能重新打出；每回合限 1 次（防止故意封死芽点白拿一次重排）。原型规则下不生效。
func stuck_prune_ready(c: Pulse.Context = null) -> bool:
	if c == null:
		c = ctx()
	return c.relief and not stuck_prune_used and hand_stuck()


## 这次修剪是否用的是疏枝给的那次（按最后一次算）：它没有堆肥桶加成，疏枝不和堆肥桶叠加。
func _prune_compost_extra() -> int:
	if shed_prune and prunes <= 1:
		return 0
	return compost_extra()


func can_redraw() -> bool:
	return phase == Phase.PLAY and sap >= Rules.REDRAW_COST and hand_fresh.has(false)


func can_harvest() -> bool:
	return phase == Phase.PLAY and score + pending_release() >= target()


## 提前收获能拿到的养分。
func harvest_sap() -> int:
	return (turns_this_season() - turn + 1) * Rules.HARVEST_SAP_PER_TURN


func can_transplant() -> bool:
	return phase == Phase.PLAY and transplants > 0 and tree.size() > 1


## 移栽 k（连同子枝）的可选落点：新格 -> Growth.Move。
func transplant_targets(k: Vector2i) -> Dictionary:
	if not can_transplant():
		return {}
	return Growth.transplant_targets(tree, k, ctx())


func tree_after_transplant(k: Vector2i, to: Vector2i) -> TreeModel:
	var mv: Growth.Move = transplant_targets(k).get(to)
	if mv == null:
		return null
	var t := tree.copy()
	Growth.transplant(t, k, mv)
	return t


## 假装放下第 i 张手牌，返回下次脉动的总分（已扣出牌费，与放下后的 preview().total 一致）；不能放返回 -1。
func preview_place(i: int, k: Vector2i) -> int:
	var info: Growth.Target = targets_for_hand(i).get(k)
	if info == null:
		return -1
	var t := tree.copy()
	Growth.place(t, hand[i], k, info)
	return Pulse.resolve(t, ctx_after_play(i)).total


## 返回 {count, gain, total}；不能剪返回空字典。
func preview_prune(k: Vector2i) -> Dictionary:
	if not can_prune() or k == TreeModel.SEED_KEY or not tree.has(k):
		return {}
	var set := Growth.subtree(tree, k)
	var t := tree.copy()
	Growth.remove_set(t, set)
	var c := ctx()
	c.tip_bonus += Growth.prune_tip_bonus(tree, set)
	return {"count": set.size(), "gain": Growth.prune_gain(tree, set, _prune_compost_extra()), "total": Pulse.resolve(t, c).total}


## 修剪决策预览：每个现在能剪的格子一条，只给客观数据（不修改状态）。
## 每条：{k 格子, count 剪掉张数, before/after 下次脉动 A→B, loss = before − after（负数表示剪了反而涨）,
##        gain 得到的养分（与 prune() 实得一致）, buds_before/buds_after 空芽点, buds_freed = after − before,
##        playable_next 下回合手里能打出的张数（现有手牌 + 剪下回手的牌，按剪后的牌桌和剪后的养分算；不含新抽的牌）,
##        plays_next 下回合的出牌次数, live 剪下的牌本回合就能再打（卡死修剪，见 stuck_prune_ready()）,
##        fork_room 剪后能长出分叉（某个空芽点放一张「分叉」，两个芽点都有地方长：治直链不留分叉）}。
## 排序（公开的推荐公式）：min(playable_next, plays_next) 多的在前（能打满就不再多算）→ 能长出分叉的在前
##   → loss 小的在前 → gain 多的在前 → 坐标 (x, y) 小的在前。
## 第一条就是推荐格。不能剪时返回空数组。
func prune_advice() -> Array:
	var out: Array = []
	if not can_prune():
		return out
	var c := ctx()
	var before := Pulse.resolve(tree, c).total
	var pr := preview()
	var buds_before := free_buds()
	var plays_next := Rules.plays_per_turn(season)
	var live := stuck_prune_ready(c)
	var fork_def := Cards.get_def(&"fork")
	for n: TreeNode in tree.nodes.values():
		if n.is_seed():
			continue
		var set := Growth.subtree(tree, n.key)
		var tip := Growth.prune_tip_bonus(tree, set)
		var c2 := ctx()
		c2.tip_bonus += tip
		# 与 prune() 一致：剪下时的流出按加上落叶加成后的预览来折算
		var gain := _prune_sap(set, pr if tip == 0 else Pulse.resolve(tree, c2))
		var t := tree.copy()
		Growth.remove_set(t, set)
		var res_after := Pulse.resolve(t, c2)
		var after := res_after.total
		var cards: Array[StringName] = hand.duplicate()
		for x in set:
			if not tree.at(x).def().exhaust_on_prune:
				cards.append(tree.at(x).type)
		var sap_after := sap + gain
		var can_by_type := {}
		var playable := 0
		for ty in cards:
			if not can_by_type.has(ty):
				var d := Cards.get_def(ty)
				can_by_type[ty] = sap_after >= d.play_cost and _fits(t, d, c2, res_after)
			if can_by_type[ty]:
				playable += 1
		var buds_after := _grow_cells(t, Cards.get_def(&"stem"), c2).size()
		out.append({"k": n.key, "count": set.size(), "before": before, "after": after, "loss": before - after,
			"gain": gain, "buds_before": buds_before, "buds_after": buds_after,
			"buds_freed": buds_after - buds_before, "playable_next": playable, "plays_next": plays_next,
			"live": live, "fork_room": _fork_room(t, fork_def, c2)})
	out.sort_custom(_advice_better)
	return out


## 某张牌在树 t 上是否有能放的格子（与 Growth.targets_for(...) 非空等价，但非嫁接牌不必重算脉动）。
## pulse 为 t 的脉动结果（嫁接牌判断父牌要用）。
static func _fits(t: TreeModel, d: CardDef, c: Pulse.Context, pulse: Pulse.Result) -> bool:
	if not d.is_graft():
		return not _grow_cells(t, d, c).is_empty()
	for cell in Hex.all_cells(t.radius):
		if not Growth.can_grow_on(t, cell):
			continue
		var ps := 0
		for nb in Hex.neighbors(cell):
			if Growth.graft_parent_ok(t, d, nb, pulse):
				ps += 1
		if ps >= d.graft_min:
			return true
	return false


## 非嫁接牌在树 t 上能放的格子集合（与 Growth.targets_for 的键相同）。
static func _grow_cells(t: TreeModel, d: CardDef, c: Pulse.Context) -> Dictionary:
	var out := {}
	for n: TreeNode in t.nodes.values():
		if d.min_depth > 0 and n.depth + 1 < d.min_depth:
			continue
		for dir in Growth.ports_of(n, c):
			var cell: Vector2i = n.key + Hex.DIRS[dir]
			if Growth.can_grow_on(t, cell):
				out[cell] = true
	return out


## 树 t 上是否有空芽点能放下 fork_def（分叉），并且它的芽点至少有 2 个指向能长牌的空格。
static func _fork_room(t: TreeModel, fork_def: CardDef, c: Pulse.Context) -> bool:
	for n: TreeNode in t.nodes.values():
		for dir in Growth.ports_of(n, c):
			var cell: Vector2i = n.key + Hex.DIRS[dir]
			if not Growth.can_grow_on(t, cell):
				continue
			var room := 0
			for p in fork_def.ports:
				var nb: Vector2i = cell + Hex.DIRS[(dir + p + 6) % 6]
				if Growth.can_grow_on(t, nb):
					room += 1
			if room >= 2:
				return true
	return false


static func _advice_better(a: Dictionary, b: Dictionary) -> bool:
	var pa := mini(a.playable_next, a.plays_next)
	var pb := mini(b.playable_next, b.plays_next)
	if pa != pb:
		return pa > pb
	if a.fork_room != b.fork_room:
		return a.fork_room
	if a.loss != b.loss:
		return a.loss < b.loss
	if a.gain != b.gain:
		return a.gain > b.gain
	var ka: Vector2i = a.k
	var kb: Vector2i = b.k
	return ka.x < kb.x if ka.x != kb.x else ka.y < kb.y


## 剪掉 set 实得的养分（基础 + 堆肥桶 + 剪下时按流出折算的部分）；pr 为剪之前的脉动预览。
func _prune_sap(set: Dictionary, pr: Pulse.Result) -> int:
	var gain := Growth.prune_gain(tree, set, _prune_compost_extra())
	for x in set:
		gain += mini(int(floor(int(pr.out.get(x, 0)) * tree.at(x).def().prune_out_sap)), Rules.PRUNE_OUT_SAP_CAP)
	return gain


## 任意一棵树上空着的芽点数（与 free_buds() 同一口径）。
func free_buds_of(t: TreeModel) -> int:
	return Growth.targets_for(t, &"stem", ctx()).size()


# ---------- 回合内行动 ----------

func draw() -> void:
	while hand.size() < hand_limit():
		if deck.is_empty():
			if discard.is_empty():
				break
			deck = discard
			discard = []
			shuffle(deck)
		_add_hand(deck.pop_back(), false)


func _add_hand(t: StringName, fresh: bool) -> void:
	hand.append(t)
	hand_fresh.append(fresh)


func _remove_hand(i: int) -> StringName:
	var t := hand[i]
	hand.remove_at(i)
	hand_fresh.remove_at(i)
	return t


## 手牌超过上限时进入弃牌阶段。
func _check_overflow() -> void:
	if phase == Phase.PLAY and hand.size() > hand_limit():
		phase = Phase.DISCARD
		add_log("手牌超过上限 %d，请弃掉 %d 张" % [hand_limit(), hand.size() - hand_limit()])


func overflow() -> int:
	return maxi(0, hand.size() - hand_limit())


## 弃牌阶段：弃掉第 i 张手牌；降到上限后回到出牌。
func discard_card(i: int) -> bool:
	if phase != Phase.DISCARD or i < 0 or i >= hand.size():
		return false
	var t := _remove_hand(i)
	discard.append(t)
	add_log("弃掉%s" % Cards.get_def(t).display_name)
	if hand.size() <= hand_limit():
		phase = Phase.PLAY
	changed.emit()
	return true


func place(i: int, k: Vector2i) -> bool:
	var info: Growth.Target = targets_for_hand(i).get(k)
	if info == null:
		return false
	var type := hand[i]
	var before := preview().total
	Growth.place(tree, type, k, info)
	_remove_hand(i)
	plays -= 1
	sap -= Cards.get_def(type).play_cost
	add_log("放下%s：脉动预计 %d → %d" % [Cards.get_def(type).display_name, before, preview().total])
	changed.emit()
	return true


## 剪掉一张牌和它后面的所有枝，返回得到的养分；失败返回 -1。
## 剪下的牌直接回到手牌（下回合才能打出；卡死时的修剪本回合就能再打，每回合 1 次），
## 燃尽的牌本季移出；超过手牌上限则进入弃牌阶段。
func prune(k: Vector2i) -> int:
	if not can_prune() or k == TreeModel.SEED_KEY or not tree.has(k):
		return -1
	# 先判卡死（剪之前的手牌与牌桌）
	var live := stuck_prune_ready()
	var set := Growth.subtree(tree, k)
	var gain := Growth.prune_gain(tree, set, _prune_compost_extra())
	if shed_prune and prunes <= 1:
		shed_prune = false
	next_tip_bonus += Growth.prune_tip_bonus(tree, set)
	var pr := preview()
	var release_x := 0.0
	for x in set:
		var d := tree.at(x).def()
		gain += mini(int(floor(int(pr.out.get(x, 0)) * d.prune_out_sap)), Rules.PRUNE_OUT_SAP_CAP)
		release_x = maxf(release_x, d.release_on_prune)
	if release_x > 0.0:
		var got := release_seals(release_x)
		if got > 0:
			add_log("解印：立即释放封存 %d" % got)
	_remove_to_hand(set, live)
	sap += gain
	prunes -= 1
	if live:
		stuck_prune_used = true
		add_log("修剪 %d 张，得 %d 养分；树长满时剪下的牌本回合就能再打" % [set.size(), gain])
	else:
		add_log("修剪 %d 张，得 %d 养分；剪下的牌回到手牌（下回合可用）" % [set.size(), gain])
	_check_overflow()
	changed.emit()
	return gain


## 移栽：把 k 连同子枝挪到 to。
func transplant(k: Vector2i, to: Vector2i) -> bool:
	var mv: Growth.Move = transplant_targets(k).get(to)
	if mv == null:
		return false
	var nm := Cards.get_def(tree.at(k).type).display_name
	var n := Growth.subtree(tree, k).size()
	Growth.transplant(tree, k, mv)
	transplants -= 1
	add_log("移栽%s（共 %d 张）" % [nm, n])
	changed.emit()
	return true


## 提前收获：本季已达标，直接结束本季，剩余回合折算养分。
func harvest() -> bool:
	if not can_harvest():
		return false
	var gain := harvest_sap()
	if has_relic(&"timebox"):
		var left := turns_this_season() - turn + 1
		for n: TreeNode in tree.nodes.values():
			if n.stored > 0:
				n.sealed += left
	add_log("提前收获：剩余 %d 回合，得 %d 养分" % [turns_this_season() - turn + 1, gain])
	# 先释放再加养分：复利按释放那一刻的养分算，与收获前看到的预计释放一致
	release_seals()
	sap += gain
	if Rules.is_winter(season):
		wither(Rules.WINTER_WITHER)
	_end_season()
	changed.emit()
	return true


## 重抽：弃掉所有可用的手牌（刚剪下的保留），重新补满。
func redraw() -> bool:
	if not can_redraw():
		return false
	sap -= Rules.REDRAW_COST
	for i in range(hand.size() - 1, -1, -1):
		if not hand_fresh[i]:
			discard.append(_remove_hand(i))
	draw()
	add_log("花 %d 养分重抽手牌" % Rules.REDRAW_COST)
	changed.emit()
	return true


## 结束回合并脉动，返回本次脉动结果。
func end_turn() -> Pulse.Result:
	if phase != Phase.PLAY:
		return null
	if hand_stuck():
		stuck_turns += 1
		stuck_total += 1
	var res := preview()
	last_pulse = res
	score = mini(score + res.total, Pulse.SCORE_CAP)
	next_tip_bonus = 0
	next_total_mult = 1.0
	sap -= mini(sap, res.sap_cost)
	sap += res.sap_gain
	if res.interest > 0.0:
		sap += mini(int(floor(sap * res.interest)), 5 * res.interest_cards)
	heat += res.heat_gain
	if has_relic(&"piggy"):
		sap += mini(3, sap / 5)
	for k in res.stores:
		var sn := tree.at(k)
		if sn:
			sn.stored += int(res.stores[k])
			sn.sealed += 1
	_altars(res)
	for n: TreeNode in tree.nodes.values():
		n.age += 1
	add_log("%s第 %d 回合脉动：%d 个末梢，得 %s" % [season_label(), turn, res.tip_list.size(), Pulse.big(res.total)])
	_track_pulse(res)
	if has_relic(&"windkey"):
		for n: TreeNode in tree.nodes.values():
			n.age += 1
	if not res.patterns.is_empty():
		add_log("牌型：" + "、".join(res.patterns.map(func(p): return p.label)))
	if is_calamity() and calamity == &"pests":
		_pests()
	if is_calamity() and calamity == &"wildfire":
		_wildfire()
	if is_calamity() and calamity == &"gale":
		_gale()
	turn += 1
	if turn > turns_this_season():
		release_seals()
		if Rules.is_winter(season):
			wither(Rules.WINTER_WITHER)
		_end_season()
	else:
		for i in hand_fresh.size():
			hand_fresh[i] = false
		_reset_turn()
		draw()
		_check_overflow()
	changed.emit()
	return res


func _track_pulse(res: Pulse.Result) -> void:
	if best_pulse.is_empty() or res.total > int(best_pulse.total):
		best_pulse = {"total": res.total, "y": year, "s": season}
	for k in res.contrib:
		var v := int(res.contrib[k])
		var n := tree.at(k)
		if n and not n.is_seed() and (best_tip.is_empty() or v > int(best_tip.value)):
			best_tip = {"type": String(n.type), "value": v, "y": year, "s": season}


func _reset_turn() -> void:
	plays = plays_this_turn()
	prunes = prunes_per_turn()
	transplants = Rules.TRANSPLANTS + (1 if has_relic(&"cart") else 0)
	shed_prune = false
	stuck_prune_used = false


# ---------- 冬季与天灾 ----------

func _vulnerable_tips() -> Array[TreeNode]:
	var out: Array[TreeNode] = []
	for t in tree.tips():
		if not t.is_seed() and not is_tough_at(t):
			out.append(t)
	return out


## 坚韧：年轮、天生坚韧、耐火砖下的熔炉牌，或挨着护符。
func is_tough_at(n: TreeNode) -> bool:
	if n.is_tough():
		return true
	if not n.is_seed() and has_relic(&"firebrick") and n.def().has_family(&"forge"):
		return true
	for nb in Hex.neighbors(n.key):
		var m := tree.at(nb)
		if m and not m.is_seed() and m.def().aura_tough:
			return true
	return false


## 现在释放会得到多少（不修改状态）。
func pending_release(extra_mult: float = -1.0) -> int:
	if extra_mult < 0.0:
		extra_mult = _break_mult()
	extra_mult *= compound_mult()
	var bonus: float = Pulse.SEAL_RES[res_tier(&"seal")] + (0.25 if has_relic(&"signet") else 0.0)
	var total := 0
	for n: TreeNode in tree.nodes.values():
		if n.stored <= 0:
			continue
		var rate := n.def().seal_rate + bonus
		for nb in Hex.neighbors(n.key):
			var m := tree.at(nb)
			if m and not m.is_seed():
				rate += m.def().release_adj_bonus
		total += int(floor(n.stored * (1.0 + rate * n.sealed) * extra_mult))
	return total


## 释放牌桌上全部封存：存量 ×(1 + 每次封存的倍率 × 次数)，计入本季累计。返回释放量。
## 解印在牌桌上时，季末的普通释放也再乘这个倍率。
func _break_mult() -> float:
	for n: TreeNode in tree.nodes.values():
		if not n.is_seed() and n.def().release_on_prune > 0.0:
			return Rules.BREAK_PASSIVE_MULT
	return 1.0


## 复利（封金匣在牌桌上）：所有封存释放 ×(1 + COMPOUND_PER_SAP × min(当前养分, COMPOUND_SAP_CAP))。
## 与解印的倍率相乘；c 为计分规则（默认当前规则），原型规则下不生效。
func compound_mult(c: Pulse.Context = null) -> float:
	var on_board := false
	for n: TreeNode in tree.nodes.values():
		if not n.is_seed() and n.def().compound:
			on_board = true
			break
	if not on_board:
		return 1.0
	if c == null:
		c = ctx()
	if not c.compound:
		return 1.0
	return 1.0 + Rules.COMPOUND_PER_SAP * mini(maxi(sap, 0), Rules.COMPOUND_SAP_CAP)


func release_seals(extra_mult: float = -1.0) -> int:
	var total := pending_release(extra_mult)
	for n: TreeNode in tree.nodes.values():
		n.stored = 0
		n.sealed = 0
	if total > 0:
		score = mini(score + total, Pulse.SCORE_CAP)
		add_log("封存释放：+%s" % Pulse.big(total))
	last_release = total
	return total


## 献祭台：每次脉动后烧掉相邻收获最低的末梢（坚韧的除外），回到弃牌堆。
func _altars(res: Pulse.Result) -> void:
	var burned := {}
	for n: TreeNode in tree.sorted():
		if n.is_seed() or not n.def().burn_adjacent or not tree.has(n.key):
			continue
		var best := Vector2i.ZERO
		var best_v := 1 << 60
		var found := false
		for nb in Hex.neighbors(n.key):
			var m := tree.at(nb)
			if m == null or m.is_seed() or is_tough_at(m) or burned.has(nb) or not m.children.is_empty():
				continue
			var v: int = res.contrib.get(nb, 0)
			if v < best_v:
				best_v = v
				best = nb
				found = true
		if found:
			burned[best] = true
			add_log("献祭台烧掉了%s" % Cards.get_def(tree.at(best).type).display_name)
			_remove_to_discard({best: true})


## 冬季末：最老的 n 个末梢枯萎（离开牌桌，回到弃牌堆）。坚韧的牌不受影响。返回枯萎的格子。
func wither(n: int) -> Array[Vector2i]:
	var gone: Array[Vector2i] = []
	for t in _vulnerable_tips().slice(0, n):
		gone.append(t.key)
	if gone.is_empty():
		return gone
	var set := {}
	for k in gone:
		set[k] = true
	_remove_to_discard(set)
	add_log("寒冬：%d 个最老的末梢枯萎" % gone.size())
	return gone


## 本季天灾还能移走几张牌。
func calamity_budget() -> int:
	return maxi(0, Rules.CALAMITY_REMOVE_CAP - calamity_removed)


## 虫害：脉动后随机咬掉一个末梢。
func _pests() -> void:
	var tips := _vulnerable_tips()
	if tips.is_empty() or calamity_budget() <= 0:
		return
	calamity_removed += 1
	var t := tips[rng.randi_range(0, tips.size() - 1)]
	var name := Cards.get_def(t.type).display_name
	calamity_hand_bonus += 1
	last_calamity_hit = [t.key]
	_remove_to_hand({t.key: true})
	add_log("虫害：咬掉了%s（回到手牌）" % name)


## 山火：脉动后烧掉最老的一个末梢（回到弃牌堆，算燃料）。
func _wildfire() -> void:
	var tips := _vulnerable_tips()
	if tips.is_empty() or calamity_budget() <= 0:
		return
	calamity_removed += 1
	var name := Cards.get_def(tips[0].type).display_name
	_remove_to_discard({tips[0].key: true})
	add_log("山火：烧掉了%s" % name)


## 大风：脉动后一个随机末梢被吹到别的芽点；无处可去就吹回手牌。
func _gale() -> void:
	var tips := _vulnerable_tips()
	if tips.is_empty():
		return
	var t := tips[rng.randi_range(0, tips.size() - 1)]
	var name := Cards.get_def(t.type).display_name
	var tg := Growth.transplant_targets(tree, t.key, ctx())
	if tg.is_empty():
		if calamity_budget() <= 0:
			return
		calamity_removed += 1
		calamity_hand_bonus += 1
		last_calamity_hit = [t.key]
		_remove_to_hand({t.key: true})
		add_log("大风：把%s吹回了手牌" % name)
		return
	var keys := tg.keys()
	keys.sort()
	var to: Vector2i = keys[rng.randi_range(0, keys.size() - 1)]
	Growth.transplant(tree, t.key, tg[to])
	add_log("大风：把%s吹到了别处" % name)


## 洪水：天灾季开始时，泉眼旁的空平地一半变成泉眼。
func _flood() -> void:
	var cand: Array[Vector2i] = []
	for c in tree.land.keys():
		if tree.land[c] != Land.Type.SPRING:
			continue
		for nb in Hex.neighbors(c):
			if Hex.in_board(nb, tree.radius) and not tree.has(nb) and tree.land_at(nb) == Land.Type.PLAIN and not cand.has(nb):
				cand.append(nb)
	shuffle(cand)
	var n := cand.size() / 2
	for i in n:
		tree.land[cand[i]] = Land.Type.SPRING
	add_log("洪水：%d 块地被泉水淹没" % n)


## 雷击：劈断最长的一条枝（最深末梢往上共 3 张）。整段中有坚韧的牌则换下一条。
func _lightning() -> void:
	var tips: Array[TreeNode] = []
	for t in tree.tips():
		if not t.is_seed():
			tips.append(t)
	tips.sort_custom(func(a, b): return a.depth > b.depth if a.depth != b.depth else a.order < b.order)
	for t in tips:
		var cut := t
		while cut.depth > maxi(1, t.depth - (Rules.LIGHTNING_CUT - 1)) and not cut.parents.is_empty():
			cut = tree.at(cut.parents[0])
		var set := Growth.subtree(tree, cut.key)
		if set.size() > calamity_budget():
			set = Growth.subtree(tree, t.key)
		if set.size() > calamity_budget():
			continue
		var safe := true
		for x in set:
			if is_tough_at(tree.at(x)):
				safe = false
		if safe:
			calamity_removed += set.size()
			calamity_hand_bonus += set.size()
			_remove_to_hand(set)
			add_log("雷击：劈断了 %d 张牌（回到手牌，下回合可用）" % set.size())
			last_calamity_hit = set.keys()
			return


func _remove_to_discard(set: Dictionary) -> void:
	_burn(set)
	for x in set:
		discard.append(tree.at(x).type)
	Growth.remove_set(tree, set)


## 牌离开牌桌 = 燃料：火候 +1/张（加上牌自身的额外火候与熔炉共鸣），并记下余烬的总分倍率。
func _burn(set: Dictionary) -> void:
	if set.is_empty():
		return
	# 封印牌离开牌桌：存量立即按 ×1 释放，不会白白丢掉
	var spill := 0
	for x in set:
		spill += tree.at(x).stored
	if spill > 0:
		score = mini(score + spill, Pulse.SCORE_CAP)
		add_log("封存随牌离开牌桌，立即释放 %s" % Pulse.big(spill))
	var tier := res_tier(&"forge")
	for x in set:
		var d := tree.at(x).def()
		heat += 1 + d.heat_on_burn + tier + (turn if d.heat_on_burn_turn else 0)
		if tree.at(x).marks.has(&"fireproof"):
			heat += 3
		if tree.land_at(x) == Land.Type.LAVA:
			heat += 3
		next_total_mult += d.burn_total_mult
	burned_total += set.size()
	# 铸币炉：牌桌上（未被烧掉的）每张，每烧一张牌得养分
	var mint := 0
	for n: TreeNode in tree.nodes.values():
		if not n.is_seed() and not set.has(n.key):
			mint += n.def().sap_on_burn
	sap += mint * set.size()


## 离开牌桌的牌回到手牌（标记为下回合可用；牌桌上有凤凰羽、或 live 为真（卡死修剪）时当回合可用）；
## 燃尽的牌本季移出。
func _remove_to_hand(set: Dictionary, live: bool = false) -> void:
	var list: Array[TreeNode] = []
	for x in set:
		list.append(tree.at(x))
	list.sort_custom(func(a: TreeNode, b: TreeNode): return a.order < b.order)
	var fresh := not live and not phoenix_on_board()
	_burn(set)
	for n in list:
		if n.def().exhaust_on_prune:
			exhausted.append(n.type)
		else:
			_add_hand(n.type, fresh)
	Growth.remove_set(tree, set)


## 浴火：牌桌上有凤凰羽这类牌。
func phoenix_on_board() -> bool:
	for n: TreeNode in tree.nodes.values():
		if not n.is_seed() and n.def().burn_fresh:
			return true
	return false


func _pick_calamity() -> void:
	var all := Cards.calamity_ids()
	var fresh: Array[StringName] = []
	for c in all:
		if not seen_calamities.has(c):
			fresh.append(c)
	if fresh.is_empty():
		fresh = all
	calamity = fresh[rng.randi_range(0, fresh.size() - 1)]
	seen_calamities.append(calamity)


# ---------- 季末、奖励、器物 ----------

func _end_season() -> void:
	history.append({"y": year, "s": season, "score": score, "target": target()})
	if score < target() and not ignore_targets:
		phase = Phase.LOST
		loss_reason = _loss_reason()
		add_log("本季累计 %s，未达到目标 %s。" % [Pulse.big(score), Pulse.big(target())])
		return
	last_overkill = 0
	if target() > 0:
		var ratio := float(score) / float(target())
		while last_overkill < Rules.OVERKILL_MAX_TIERS and ratio >= pow(10.0, last_overkill + 1):
			last_overkill += 1
		if last_overkill > 0:
			sap += Rules.OVERKILL_SAP * last_overkill
			add_log("超额 ×%d：多得 %d 养分" % [int(pow(10, last_overkill)), Rules.OVERKILL_SAP * last_overkill])
	if is_calamity():
		sap += Rules.CALAMITY_CLEAR_SAP
		add_log("度过了%s，得 %d 养分" % [Cards.calamity(calamity).display_name, Rules.CALAMITY_CLEAR_SAP])
		if year == Rules.YEARS:
			phase = Phase.WON
			add_log("三年过去，神树成年。")
			return
		phase = Phase.RELIC
		var pool := _relic_pool()
		shuffle(pool)
		relic_options.assign(pool.slice(0, Rules.RELIC_CHOICES))
		if relic_options.is_empty():
			_after_relic()
		return
	sap += Rules.SEASON_CLEAR_SAP
	phase = Phase.REWARD
	var cards := reward_pool()
	var n := Rules.REWARD_CHOICES + (1 if has_relic(&"seedbag") else 0)
	reward_options.assign(roll_cards(cards, n))
	_ensure_branch_reward(cards)
	if has_relic(&"compass"):
		shuffle(cards)
		_compass_reward(cards)


# ---------- 构筑：卡池、抽选引导、精炼 ----------

## 本局可出现的牌：所有流派都已解锁的牌（木总是可用）。
func card_pool() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in Cards.pool_ids():
		var d := Cards.get_def(id)
		if family_allowed(d) and d.rarity <= max_rarity and not banned.has(id):
			out.append(id)
	return out


## 季末选牌的卡池：去掉故意很弱的「修剪材料」牌（枯枝一类），不浪费选项。
func reward_pool() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in card_pool():
		if Cards.get_def(id).category != CardDef.Category.PRUNE:
			out.append(id)
	return out


## 能长出至少 2 个芽点的牌（分叉、三叉、侧枝……）。
static func is_branching(id: StringName) -> bool:
	var d := Cards.get_def(id)
	return d != null and d.ports.size() >= 2


## 空芽点不够时，保证选牌里至少有一张能分枝的牌。
func _ensure_branch_reward(pool: Array[StringName]) -> void:
	if reward_options.is_empty() or free_buds() >= Rules.LOW_BUDS:
		return
	for o in reward_options:
		if is_branching(o):
			return
	var cand: Array[StringName] = []
	for id in pool:
		if is_branching(id) and not reward_options.has(id):
			cand.append(id)
	if not cand.is_empty():
		reward_options[reward_options.size() - 1] = cand[rng.randi_range(0, cand.size() - 1)]


## 输掉的原因（给复盘页）。
func _loss_reason() -> String:
	var gap := target() - score
	if stuck_turns >= 2:
		return "本季累计有 %d 个回合（不一定连续）一张牌都打不出去（没有空芽点）。树长满时，可以修剪、移栽，或在集市给牌加芽点（末端牌也能加芽点）。" % stuck_turns
	if gap <= target() / 10:
		return "本季累计只差 %s（%d%%）。提前一回合再搭一个嫁接点，或者用养分重抽，可能就过了。" % [Pulse.big(gap), int(round(100.0 * gap / maxf(1.0, target())))]
	if Rules.is_calamity(season):
		return "天灾季只有 %d 个回合，目标却不低于冬季。下次在冬季给核心牌刻「坚韧」，或者留一个能当回合补救的嫁接点。" % turns_this_season()
	return "这一季的目标比上一季高了很多，树的成长没跟上。下一局试着更早搭出第二、第三个嫁接点。"


func family_allowed(d: CardDef) -> bool:
	if families_allowed.is_empty():
		return true
	for f in d.families():
		if f != &"wood" and not families_allowed.has(f):
			return false
	return true


## 牌组里牌数最多的新流派（最多 k 个）。牌桌上的牌也算（牌桌跨季保留，大部分流派牌都在树上）。
func top_families(k: int = 2) -> Array[StringName]:
	var counts := {}
	var dc := owned_counts()
	for t in dc:
		for f in Cards.get_def(t).family:
			if f != &"wood":
				counts[f] = int(counts.get(f, 0)) + int(dc[t])
	var keys: Array = counts.keys()
	keys.sort_custom(func(a, b): return counts[a] > counts[b] if counts[a] != counts[b] else String(a) < String(b))
	var out: Array[StringName] = []
	for f in keys.slice(0, k):
		if int(counts[f]) >= Rules.MAIN_FAMILY_MIN:
			out.append(f)
	# 还没有成型的新流派：古木就是主流派（园丁开局、纯古木构筑也能拿到偏向古木的牌）
	if out.is_empty():
		out.append(&"wood")
	return out


## 抽选权重：稀有度（普通 1、稀有 0.45、传说 0.15）× 已有主流派 ×Rules.FAMILY_BIAS。
func card_weight(id: StringName, top: Array[StringName]) -> float:
	var d := Cards.get_def(id)
	var w: float = [1.0, 0.45, 0.15][clampi(d.rarity, 0, 2)]
	for f in d.families():
		if top.has(f):
			return w * Rules.FAMILY_BIAS
	return w


## 按权重不放回地抽 n 张；如果全都来自主流派，最后一张换成别的流派（保留跨流派的机会）。
func roll_cards(pool: Array[StringName], n: int) -> Array[StringName]:
	var top := top_families()
	var cand := pool.duplicate()
	var out: Array[StringName] = []
	while out.size() < n and not cand.is_empty():
		var total := 0.0
		for id in cand:
			total += card_weight(id, top)
		var r := rng.randf() * total
		var pick := cand.size() - 1
		for i in cand.size():
			r -= card_weight(cand[i], top)
			if r <= 0.0:
				pick = i
				break
		out.append(cand[pick])
		cand.remove_at(pick)
	if not top.is_empty() and out.size() >= 2 and out.all(func(id): return card_weight(id, top) > 1.0):
		var off: Array[StringName] = []
		for id in cand:
			if card_weight(id, top) <= 1.0:
				off.append(id)
		if not off.is_empty():
			out[out.size() - 1] = off[rng.randi_range(0, off.size() - 1)]
	return out


func can_refine(t: StringName) -> bool:
	var d := Cards.get_def(t)
	return phase == Phase.MARKET and d != null and not d.is_plus() and deck_counts().has(t) \
		and sap >= service_price(Rules.REFINE_PRICE)


## 精炼：把一张牌换成它的“+”版（每张牌只能精炼一次）。
func refine(t: StringName) -> bool:
	if not can_refine(t):
		return false
	var plus := StringName(String(t) + "+")
	for pile: Array[StringName] in [deck, discard, exhausted, hand]:
		var i := pile.find(t)
		if i >= 0:
			pile[i] = plus
			_spend(service_price(Rules.REFINE_PRICE))
			add_log("精炼%s → %s" % [Cards.get_def(t).display_name, Cards.get_def(plus).display_name])
			changed.emit()
			return true
	return false


## 罗盘：保证至少一个选项来自牌组里最多的新流派。
func _compass_reward(pool: Array) -> void:
	var counts := {}
	var dc := owned_counts()
	for t in dc:
		for f in Cards.get_def(t).family:
			if f != &"wood":
				counts[f] = int(counts.get(f, 0)) + int(dc[t])
	if counts.is_empty() or reward_options.is_empty():
		return
	var top: StringName = counts.keys()[0]
	for f in counts:
		if counts[f] > counts[top]:
			top = f
	for o in reward_options:
		if Cards.get_def(o).has_family(top):
			return
	for c in pool:
		if Cards.get_def(c).has_family(top) and not reward_options.has(c):
			reward_options[reward_options.size() - 1] = c
			return


func choose_reward(i: int) -> void:
	if phase != Phase.REWARD or i < 0 or i >= reward_options.size():
		return
	var t := reward_options[i]
	discard.append(t)
	add_log("获得%s" % Cards.get_def(t).display_name)
	if legend_reward:
		_after_legend()
		return
	_after_reward()


func skip_reward() -> void:
	if phase != Phase.REWARD:
		return
	sap += Rules.SKIP_REWARD_SAP
	if legend_reward:
		_after_legend()
		return
	_after_reward()


func _after_legend() -> void:
	legend_reward = false
	reward_options.clear()
	_open_market()


## 选牌之后：一定概率遇到事件，否则直接去集市。
func _after_reward() -> void:
	reward_options.clear()
	var pool := RunEvents.available(self)
	if not pool.is_empty() and rng.randf() < Rules.EVENT_CHANCE:
		event_id = pool[rng.randi_range(0, pool.size() - 1)]
		event_result.clear()
		phase = Phase.EVENT
		add_log("遇到事件：%s" % RunEvents.LIST[event_id].title)
		changed.emit()
		return
	_open_market()


## 选事件的第 i 个选项；结果写进 event_result，然后进入集市。
func choose_event(i: int) -> bool:
	if phase != Phase.EVENT or event_id == &"":
		return false
	var opts: Array = RunEvents.LIST[event_id].options
	if i < 0 or i >= opts.size() or RunEvents.blocked(self, event_id, i) != "":
		return false
	event_result = RunEvents.apply(self, opts[i].ops)
	if event_result.is_empty():
		event_result.append("什么也没有改变。")
	seen_events.append(event_id)
	add_log("%s：%s" % [RunEvents.LIST[event_id].title, "；".join(event_result)])
	event_id = &""
	_open_market()
	return true


## 选器物。槽满时必须指定替换哪一个槽（被替换的器物按出售价返还养分）。
func choose_relic(i: int, replace: int = -1) -> bool:
	if phase != Phase.RELIC or i < 0 or i >= relic_options.size():
		return false
	if relics_full():
		if replace < 0 or replace >= relics.size():
			return false
		_sell_relic_at(replace)
	var r := relic_options[i]
	relics.append(r)
	add_log("获得器物：%s" % Cards.relic(r).display_name)
	_after_relic()
	return true


func skip_relic() -> void:
	if phase != Phase.RELIC:
		return
	sap += Rules.SKIP_REWARD_SAP
	_after_relic()


## 器物之后：传说三选一（卡池里有传说时），否则直接去集市。
func _after_relic() -> void:
	var pool := legend_pool() if legend_pick and (year < Rules.YEARS - 1 or Rules.LEGEND_EVERY_YEAR) else ([] as Array[StringName])
	if pool.is_empty():
		_open_market()
		return
	phase = Phase.REWARD
	legend_reward = true
	reward_options.assign(roll_cards(pool, Rules.LEGEND_CHOICES))


## 本局可出现的传说牌。
func legend_pool() -> Array[StringName]:
	var out: Array[StringName] = []
	for id in card_pool():
		if Cards.get_def(id).rarity >= 2:
			out.append(id)
	return out


func _collect_cards() -> void:
	discard.append_array(hand)
	hand.clear()
	hand_fresh.clear()
	deck.append_array(discard)
	deck.append_array(exhausted)
	discard.clear()
	exhausted.clear()
	shuffle(deck)


func _next_season() -> void:
	season += 1
	_start_season()
	add_log("%s开始，目标 %s" % [season_label(), Pulse.big(target())])
	if is_calamity():
		var cd := Cards.calamity(calamity)
		add_log("天灾：%s——%s" % [cd.display_name, cd.desc])
		if calamity == &"lightning":
			_lightning()
		elif calamity == &"flood":
			_flood()
	changed.emit()


func _start_season() -> void:
	turn = 1
	score = 0
	calamity_removed = 0
	calamity_hand_bonus = 0
	stuck_turns = 0
	shed_used = false
	if has_relic(&"tongs"):
		heat += 5
	phase = Phase.PLAY
	reward_options.clear()
	relic_options.clear()
	_collect_cards()
	_reset_turn()
	if bonus_transplants > 0:
		transplants += bonus_transplants
		bonus_transplants = 0
	draw()


# ---------- 集市 ----------

func _open_market() -> void:
	phase = Phase.MARKET
	relic_options.clear()
	reward_options.clear()
	market_cards.assign(roll_cards(card_pool(), Rules.MARKET_CARD_OFFERS))
	market_relics.clear()
	var rp := _relic_pool()
	shuffle(rp)
	market_relics.assign(rp.slice(0, Rules.MARKET_RELIC_OFFERS + (1 if has_relic(&"lantern") else 0)))
	add_log("进入集市")
	changed.emit()


## 集市服务的实际价格（天平：便宜 1，最低 1）。
func service_price(base: int) -> int:
	return maxi(1, base - (1 if has_relic(&"scales") else 0))


## 在集市花养分（账本记账）。
func _spend(n: int) -> void:
	sap -= n
	spent_total += n


## 器物池：通用器物总在；流派器物只在牌组里有这个流派（前两名）时出现。
func _relic_pool() -> Array[StringName]:
	var pool: Array[StringName] = []
	var top := top_families()
	for r in Cards.relic_ids():
		if relics.has(r) or market_relics.has(r):
			continue
		var f: StringName = Cards.relic(r).family
		if f != &"" and not top.has(f):
			continue
		pool.append(r)
	return pool


func relics_full() -> bool:
	return relics.size() >= Rules.RELIC_SLOTS


func relic_sell_price(id: StringName) -> int:
	return int(floor(Cards.relic(id).price * Rules.RELIC_SELL_RATIO))


## 集市里牌与器物的实际价格（事件“流浪商人”可以打折）。
func card_price(id: StringName) -> int:
	return maxi(1, int(round(Cards.get_def(id).price * market_discount)))


func relic_price(id: StringName) -> int:
	return maxi(1, int(round(Cards.relic(id).price * market_discount)))


func can_buy_relic(i: int) -> bool:
	return phase == Phase.MARKET and i >= 0 and i < market_relics.size() and not relics_full() \
		and sap >= relic_price(market_relics[i])


func buy_relic(i: int) -> bool:
	if not can_buy_relic(i):
		return false
	var r := market_relics[i]
	var price := relic_price(r)
	_spend(price)
	relics.append(r)
	market_relics.remove_at(i)
	add_log("买下器物%s（-%d）" % [Cards.relic(r).display_name, price])
	changed.emit()
	return true


## 出售第 i 个器物（集市中，或选器物时腾槽）。
func sell_relic(i: int) -> bool:
	if (phase != Phase.MARKET and phase != Phase.RELIC) or i < 0 or i >= relics.size():
		return false
	_sell_relic_at(i)
	changed.emit()
	return true


func _sell_relic_at(i: int) -> void:
	var r := relics[i]
	var gain := relic_sell_price(r)
	sap += gain
	relics.remove_at(i)
	add_log("卖出器物%s（+%d）" % [Cards.relic(r).display_name, gain])


## 拥有的全部牌：牌组（牌堆、弃牌、手牌、燃尽）加上牌桌上的牌。
func owned_counts() -> Dictionary:
	var out := deck_counts()
	for n: TreeNode in tree.nodes.values():
		if not n.is_seed():
			out[n.type] = int(out.get(n.type, 0)) + 1
	return out


## 牌桌上空着、能长新牌的芽点数（按一张普通的茎来数）。
func free_buds() -> int:
	return free_buds_after(tree)


## 任意一棵树（例如放牌预览后的树）上的空芽点数，数法与 free_buds() 相同。
## 注意按「茎」来数：有最小深度要求的牌实际能放的位置可能更少。
func free_buds_after(t: TreeModel) -> int:
	return Growth.targets_for(t, &"stem", ctx()).size()


## 手里有牌、但一张都打不出去（且还有出牌次数）。
func hand_stuck() -> bool:
	if phase != Phase.PLAY or hand.is_empty() or plays <= 0:
		return false
	for i in hand.size():
		if can_play(i):
			return false
	return true


## 按现在的预计脉动打完本季，大约能到多少（含本回合）。
func projected_total() -> int:
	var left := turns_this_season() - turn + 1
	return mini(score + preview().total * maxi(0, left), Pulse.SCORE_CAP)


## 冬季季末会枯萎的末梢（按现在的牌桌）。
func wither_preview() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not Rules.is_winter(season):
		return out
	for t in _vulnerable_tips().slice(0, Rules.WINTER_WITHER):
		out.append(t.key)
	return out


func deck_counts() -> Dictionary:
	var out := {}
	for pile in [deck, discard, hand, exhausted]:
		for t in pile:
			out[t] = int(out.get(t, 0)) + 1
	return out


func buy_card(i: int) -> bool:
	if phase != Phase.MARKET or i < 0 or i >= market_cards.size():
		return false
	var t := market_cards[i]
	var price := card_price(t)
	if sap < price:
		return false
	_spend(price)
	deck.append(t)
	market_cards.remove_at(i)
	add_log("买下%s（-%d）" % [Cards.get_def(t).display_name, price])
	changed.emit()
	return true


func remove_card(t: StringName) -> bool:
	if phase != Phase.MARKET or sap < service_price(Rules.REMOVE_CARD_PRICE):
		return false
	for pile: Array[StringName] in [deck, discard, exhausted]:
		var i := pile.find(t)
		if i >= 0:
			pile.remove_at(i)
			_spend(service_price(Rules.REMOVE_CARD_PRICE))
			add_log("删去一张%s（-%d）" % [Cards.get_def(t).display_name, service_price(Rules.REMOVE_CARD_PRICE)])
			changed.emit()
			return true
	var h := hand.find(t)
	if h >= 0:
		_remove_hand(h)
		_spend(service_price(Rules.REMOVE_CARD_PRICE))
		add_log("删去一张%s（-%d）" % [Cards.get_def(t).display_name, service_price(Rules.REMOVE_CARD_PRICE)])
		changed.emit()
		return true
	return false


func can_mark(mark: StringName, k: Vector2i) -> bool:
	var n := tree.at(k)
	return phase == Phase.MARKET and n != null and not n.is_seed() and not n.marks.has(mark) \
		and sap >= service_price(int(Rules.MARKS[mark].price))


func buy_mark(mark: StringName, k: Vector2i) -> bool:
	if not can_mark(mark, k):
		return false
	var n := tree.at(k)
	_spend(service_price(int(Rules.MARKS[mark].price)))
	n.marks.append(mark)
	add_log("给%s刻上年轮「%s」" % [Cards.get_def(n.type).display_name, Rules.mark_name(mark)])
	changed.emit()
	return true


func can_add_port(k: Vector2i, dir: int) -> bool:
	var n := tree.at(k)
	return phase == Phase.MARKET and n != null and not n.is_seed() and sap >= service_price(Rules.PORT_PRICE) \
		and n.extra_ports.size() < Rules.MAX_EXTRA_PORTS and Growth.free_port_dirs(n).has(dir)


## 芽点服务：给 k 处的牌在 dir 方向加一个芽点。
func add_port(k: Vector2i, dir: int) -> bool:
	if not can_add_port(k, dir):
		return false
	var n := tree.at(k)
	_spend(service_price(Rules.PORT_PRICE))
	n.extra_ports.append(dir)
	add_log("给%s加了一个芽点（-%d）" % [Cards.get_def(n.type).display_name, service_price(Rules.PORT_PRICE)])
	changed.emit()
	return true


func can_clear_rock(k: Vector2i) -> bool:
	return phase == Phase.MARKET and tree.land_at(k) == Land.Type.ROCK and sap >= service_price(Rules.CLEAR_ROCK_PRICE)


func clear_rock(k: Vector2i) -> bool:
	if not can_clear_rock(k):
		return false
	_spend(service_price(Rules.CLEAR_ROCK_PRICE))
	tree.land.erase(k)
	add_log("清除了一块岩石（-%d）" % service_price(Rules.CLEAR_ROCK_PRICE))
	changed.emit()
	return true


func can_make_fertile(k: Vector2i) -> bool:
	return phase == Phase.MARKET and Hex.in_board(k, tree.radius) and k != TreeModel.SEED_KEY \
		and tree.land_at(k) == Land.Type.PLAIN and sap >= service_price(Rules.MAKE_FERTILE_PRICE)


func make_fertile(k: Vector2i) -> bool:
	if not can_make_fertile(k):
		return false
	_spend(service_price(Rules.MAKE_FERTILE_PRICE))
	tree.land[k] = Land.Type.FERTILE
	add_log("把一块地养成沃土（-%d）" % service_price(Rules.MAKE_FERTILE_PRICE))
	changed.emit()
	return true


## 离开集市：天灾季之后进入新的一年（牌桌外扩一圈），否则进入下一季。
func leave_market() -> void:
	if phase != Phase.MARKET:
		return
	market_cards.clear()
	market_relics.clear()
	market_discount = 1.0
	if not is_calamity():
		_next_season()
		return
	year += 1
	season = 1
	_pick_calamity()
	var old_r := tree.radius
	tree.radius = maxi(tree.radius, Rules.radius_for_year(year))
	var added := Land.scatter(tree, rng, Rules.YEARLY_LAND)
	_grow_seed_port()
	if tree.radius > old_r:
		added.append_array(Land.scatter(tree, rng, Rules.RING_LAND, old_r + 1))
		var sp := Land.SPECIALS.duplicate()
		shuffle(sp)
		added.append_array(Land.scatter(tree, rng, {sp[0]: 1, sp[1]: 1}, old_r + 1))
	_start_season()
	add_log("第%d年春季开始，目标 %s；牌桌扩到半径 %d，新长出 %d 块地" % [year, Pulse.big(target()), tree.radius, added.size()])
	changed.emit()


## 新的一年树心多长一个芽点（朝没有牌、能长的方向优先）。
func _grow_seed_port() -> void:
	var s := tree.at(Vector2i.ZERO)
	if s == null:
		return
	var have := Growth.ports_of(s, ctx())
	var best := -1
	for d: int in [0, 2, 4]:
		if have.has(d):
			continue
		if Growth.can_grow_on(tree, Hex.DIRS[d]):
			best = d
			break
		if best < 0:
			best = d
	for i in Rules.SEED_PORT_PER_YEAR:
		if best >= 0:
			s.extra_ports.append(best)
			add_log("新的一年：树心多长出一个芽点")


# ---------- 工具 ----------

func shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = a[i]
		a[i] = a[j]
		a[j] = tmp


func add_log(text: String) -> void:
	log_lines.push_front(text)
	if log_lines.size() > 60:
		log_lines.resize(60)
	logged.emit(text)


# ---------- 存档 ----------

func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION, "seed": seed_value, "rng_state": str(rng.state),
		"starter": String(starter), "families_allowed": _names(families_allowed),
		"year": year, "season": season, "turn": turn, "score": score, "sap": sap,
		"tree": tree.to_dict(),
		"deck": _names(deck), "discard": _names(discard), "hand": _names(hand),
		"hand_fresh": hand_fresh.duplicate(), "exhausted": _names(exhausted),
		"plays": plays, "prunes": prunes, "transplants": transplants, "phase": phase,
		"reward_options": _names(reward_options), "relic_options": _names(relic_options),
		"legend_reward": legend_reward,
		"relics": _names(relics), "calamity": String(calamity), "seen_calamities": _names(seen_calamities),
		"market_cards": _names(market_cards), "market_relics": _names(market_relics),
		"next_tip_bonus": next_tip_bonus,
		"heat": heat, "burned_total": burned_total, "next_total_mult": next_total_mult,
		"spent_total": spent_total,
		"event_id": String(event_id), "seen_events": _names(seen_events), "event_result": event_result.duplicate(),
		"market_discount": market_discount, "bonus_transplants": bonus_transplants,
		"calamity_removed": calamity_removed, "calamity_hand_bonus": calamity_hand_bonus,
		"history": history.duplicate(true), "best_pulse": best_pulse.duplicate(), "best_tip": best_tip.duplicate(),
		"stuck_turns": stuck_turns, "stuck_total": stuck_total,
		"shed_used": shed_used, "shed_prune": shed_prune, "stuck_prune_used": stuck_prune_used,
		"loss_reason": loss_reason,
		"log": log_lines.duplicate(),
	}


static func from_dict(d: Dictionary) -> RunState:
	var s := RunState.new()
	s.seed_value = int(d.seed)
	s.rng.seed = s.seed_value
	s.rng.state = String(d.rng_state).to_int()
	s.starter = StringName(d.get("starter", "gardener"))
	s.families_allowed = _ids(d.get("families_allowed", []))
	s.year = int(d.year)
	s.season = int(d.season)
	s.turn = int(d.turn)
	s.score = int(d.score)
	s.sap = int(d.sap)
	s.tree = TreeModel.from_dict(d.tree)
	s.deck = _ids(d.deck)
	s.discard = _ids(d.discard)
	s.hand = _ids(d.hand)
	for f in d.get("hand_fresh", []):
		s.hand_fresh.append(bool(f))
	while s.hand_fresh.size() < s.hand.size():
		s.hand_fresh.append(false)
	s.exhausted = _ids(d.get("exhausted", []))
	s.plays = int(d.plays)
	s.prunes = int(d.prunes)
	s.transplants = int(d.get("transplants", Rules.TRANSPLANTS))
	s.phase = int(d.phase) as Phase
	s.reward_options = _ids(d.reward_options)
	s.legend_reward = bool(d.get("legend_reward", false))
	s.relic_options = _ids(d.relic_options)
	s.relics = _ids(d.relics)
	s.calamity = StringName(d.calamity)
	s.calamity_removed = int(d.get("calamity_removed", 0))
	s.calamity_hand_bonus = int(d.get("calamity_hand_bonus", 0))
	s.history = d.get("history", []).map(func(h): return _int_dict(h))
	s.best_pulse = _int_dict(d.get("best_pulse", {}))
	s.best_tip = _int_dict(d.get("best_tip", {}))
	s.stuck_turns = int(d.get("stuck_turns", 0))
	s.stuck_total = int(d.get("stuck_total", 0))
	s.shed_used = bool(d.get("shed_used", false))
	s.shed_prune = bool(d.get("shed_prune", false))
	s.stuck_prune_used = bool(d.get("stuck_prune_used", false))
	s.loss_reason = String(d.get("loss_reason", ""))
	s.seen_calamities = _ids(d.seen_calamities)
	s.market_cards = _ids(d.market_cards)
	s.market_relics = _ids(d.get("market_relics", []))
	s.next_tip_bonus = int(d.next_tip_bonus)
	s.heat = int(d.get("heat", 0))
	s.burned_total = int(d.get("burned_total", 0))
	s.next_total_mult = float(d.get("next_total_mult", 1.0))
	s.spent_total = int(d.get("spent_total", 0))
	s.event_id = StringName(d.get("event_id", ""))
	s.seen_events = _ids(d.get("seen_events", []))
	for l in d.get("event_result", []):
		s.event_result.append(String(l))
	s.market_discount = float(d.get("market_discount", 1.0))
	s.bonus_transplants = int(d.get("bonus_transplants", 0))
	for l in d.get("log", []):
		s.log_lines.append(String(l))
	return s


## JSON 把整数读成浮点：把数值字段转回整数。
static func _int_dict(h: Dictionary) -> Dictionary:
	var out := {}
	for k in h:
		out[k] = int(h[k]) if (h[k] is float) else h[k]
	return out


static func _names(a: Array[StringName]) -> Array:
	return a.map(func(x): return String(x))


static func _ids(a: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for x in a:
		out.append(StringName(x))
	return out
