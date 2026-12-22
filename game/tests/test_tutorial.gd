extends "res://tests/base_test.gd"
## 新手指导与名词词条：可悬停的名词都有词条、小结每页不超过 3 条、「树长满」一拍在修剪之后；
## 以及词条里几条规则表述的代码核对（嫁接点、枯萎与修剪/移栽的关系）。


func _all_terms(tut: Tutorial) -> Array:
	var texts: Array = []
	for st: Dictionary in tut.steps:
		for k in ["action", "action2", "why", "place", "place_why"]:
			if st.has(k):
				texts.append(st[k])
		if st.has("after"):
			texts.append(st.after.action)
			texts.append(st.after.get("why", ""))
	for pg: Dictionary in Tutorial.summary_pages():
		texts.append(pg.title)
		texts.append_array(pg.lines)
	return tut.take_new_terms(texts)


func test_every_marked_term_has_entry() -> void:
	var terms := _all_terms(Tutorial.new())
	for w in ["枯萎", "空芽点", "嫁接点", "末梢", "落叶", "疏枝"]:
		check(terms.has(w), "指导里应出现可悬停的「%s」" % w)
	for w in terms:
		check(Glossary.SHORT.has(w), "名词「%s」没有悬停词条" % w)


func test_summary_pages_short() -> void:
	var pages := Tutorial.summary_pages()
	check_eq(pages.size(), 3)
	for pg: Dictionary in pages:
		check(pg.lines.size() <= 3, "%s 超过 3 条" % pg.title)


func test_full_tree_beat_after_prune() -> void:
	var tut := Tutorial.new()
	var titles: Array = tut.steps.map(func(st): return st.title)
	var i := titles.find("树长满了")
	check(i > 0 and titles[i - 1] == "修剪", "「树长满了」应紧跟在修剪之后")
	check(tut.steps[i].get("info", false), "树长满是说明步骤")


func test_summary_flow() -> void:
	var tut := Tutorial.new()
	var r := Tutorial.make_run()
	tut.step = tut.steps.size() - 1
	tut.free_dismissed = true
	check(tut.beat(r, {}).is_empty(), "自由生长收起说明后没有气泡卡")
	tut.begin_summary()
	for p in 3:
		check(tut.in_summary() and tut.needs_continue(), "第 %d 页需要点继续" % (p + 1))
		var bt := tut.beat(r, {})
		check(bt.get("cont", false) and bt.action != "", "第 %d 页有内容" % (p + 1))
		tut.next(r)
	check(tut.summary_done() and not tut.needs_continue(), "三页看完")


func test_loss_reason_says_season_total() -> void:
	var s := RunState.create(3)
	s.stuck_turns = 2
	check(s._loss_reason().begins_with("本季累计"), "卡死回合是本季累计数")


## 词条「嫁接点」：分叉两边各接一张牌，分叉正前方那格就能放藤。
func test_fork_front_is_graft_point() -> void:
	var t := TreeModel.create(Rules.RADIUS)
	var info := Growth.Target.new()
	info.parents = [Vector2i.ZERO]
	info.facing = 1
	var stem := Growth.place(t, &"stem", Hex.DIRS[1], info)
	var fi := Growth.Target.new()
	fi.parents = [stem.key]
	fi.facing = 1
	var fork := Growth.place(t, &"fork", stem.key + Hex.DIRS[1], fi)
	for d in [0, 2]:
		var ci := Growth.Target.new()
		ci.parents = [fork.key]
		ci.facing = d
		Growth.place(t, &"stem", fork.key + Hex.DIRS[d], ci)
	var tg := Growth.targets_for(t, &"vine", Pulse.Context.new())
	check(tg.has(fork.key + Hex.DIRS[1]), "分叉正前方是嫁接点")


func _winter_run() -> RunState:
	var s := RunState.create(5)
	s.tree.land.clear()
	s.season = 4
	for d in [1, 3, 5]:
		var info := Growth.Target.new()
		info.parents = [Vector2i.ZERO]
		info.facing = d
		Growth.place(s.tree, &"fruit" if d != 5 else &"stem", Hex.DIRS[d], info)
	return s


## 词条「枯萎」：最早放下的 2 个末梢；修剪掉的回手牌，下一个顶上；移栽算作刚放下。
func test_wither_facts() -> void:
	var s := _winter_run()
	check_eq(s.wither_preview(), [Hex.DIRS[1], Hex.DIRS[3]] as Array[Vector2i], "最早放下的 2 个末梢")
	var s2 := _winter_run()
	s2.prune(Hex.DIRS[1])
	check(s2.hand.has(&"fruit"), "剪掉的果回到手牌")
	check_eq(s2.wither_preview(), [Hex.DIRS[3], Hex.DIRS[5]] as Array[Vector2i], "下一个最早放下的末梢顶上")
	var s3 := _winter_run()
	var tg := s3.transplant_targets(Hex.DIRS[1])
	check(not tg.is_empty(), "果可以移栽")
	if not tg.is_empty():
		var to: Vector2i = tg.keys()[0]
		s3.transplant(Hex.DIRS[1], to)
		check_eq(s3.tree.tips().back().key, to, "移栽过的果算作刚放下（排到最后才枯萎）")


## 图鉴的土地 / 年轮词条由数据生成：条目数与数据一致，不出现已删掉的年轮（繁茂），集市写成每季。
func test_glossary_land_and_marks_match_data() -> void:
	var mark_names: Array = Rules.MARKS.values().map(func(m): return m.name)
	var lands := Glossary.land_lines()
	check_eq(lands.size(), Land.NAMES.size(), "土地词条数等于 Land.NAMES.size()")
	for i in lands.size():
		check(lands[i].begins_with(Land.NAMES[i]), "第 %d 条土地是「%s」" % [i, Land.NAMES[i]])
	var marks := Glossary.mark_lines()
	check_eq(marks.size(), Rules.MARKS.size(), "年轮词条数等于 Rules.MARKS.size()")
	for line in marks:
		var nm: String = line.split("：")[0]
		check(mark_names.has(nm), "词条里的年轮「%s」应在 Rules.MARKS 里" % nm)
	var all := ""
	for term: Dictionary in Glossary.terms():
		all += term.text + "\n"
	check(not all.contains("繁茂"), "图鉴里不该再有「繁茂」")
	check(not all.contains("每年天灾之后"), "集市是每季都进，不是每年天灾之后")
	for nm in mark_names:
		check(all.contains(nm), "图鉴应提到年轮「%s」" % nm)
	for nm in Land.NAMES:
		check(all.contains(nm), "图鉴应提到地块「%s」" % nm)
	check_eq(Glossary.terms().size(), Glossary.TERMS.size())


## 年度地图的地块图例：除平地外每种地块一枚色块，悬停都有说明。
func test_land_legend_chips_have_tooltips() -> void:
	var lg := LandLegend.new()
	var chips := 0
	for ch in lg.get_children():
		if String(ch.name).begins_with("Land"):
			chips += 1
			check(ch.tooltip_text.contains(Land.desc_of(int(String(ch.name).substr(4)))), "%s 悬停应写效果" % ch.name)
			check(ch.mouse_filter == Control.MOUSE_FILTER_STOP, "%s 能接收悬停" % ch.name)
	check_eq(chips, Land.NAMES.size() - 1, "每种非平地地块一枚色块")
	lg.free()
