extends Control
## 核心玩法场景：牌桌 + 手牌 + 状态栏。把玩家输入翻译成 RunState 的行动，再刷新画面。

var run: RunState
var sel: int = -1
var prune_mode: bool = false
## 疏枝模式：点一张手牌弃掉（卡死时的出口）。
var shed_mode: bool = false
## 移栽模式：先点要挪的牌（transplant_from），再点新位置。
var transplant_mode: bool = false
var transplant_from: Vector2i = BoardView.NO_CELL
var flash: Dictionary = {}
var _hand_sig: String = ""
## 修剪决策预览的缓存（RunState.prune_advice() 要逐格试剪，局面不变就不重算）。
var _advice: Array = []
var _advice_sig: String = ""

var board: BoardView
var hint: Label
var hand_view: HandView
## 计分演出：脉动时显示的分数（-1 = 直接显示 run.score）与飞字层。
var _score_shown: int = -1
var _score_target: int = 0
var fly_layer: Control
var stats_box: PrintBox
var hud: Control
var left_col: VBoxContainer
var hint_box: PanelContainer
var deck_pile: PileView
var discard_pile: PileView
var log_panel: PrintBox
var b_log: Button
var b_rules: Button
var b_diagram: Button
var _diagram_hold: bool = false
var lbl_season: Label
var lbl_turn: Label
var lbl_trait: Label
var lbl_patterns: Label
var lbl_relics: Label
var lbl_score: Label
var bar: ProgressBar
var lbl_pulse: Label
var lbl_sap: Label
var lbl_piles: Label
var lbl_acts: Label
## 常驻「空芽点 N」（按茎来数，与 run.free_buds() 一致；N<=1 变琥珀色）。
var lbl_buds: Label
var lbl_heat: Label
var lbl_res: Label
var b_end: SealButton
var b_prune: Button
var b_redraw: Button
var b_shed: Button
var b_harvest: Button
var b_transplant: Button
## 连续脉动到季末：印章旁的按钮与说明（见 AutoPulse）。
var b_auto: Button
var lbl_auto: Label
## lbl_auto 的衬纸（显隐跟着它走）
var auto_note: PrintBox
var _auto_running := false
## 正在由连续脉动调用 _end_turn（其余时候连续脉动期间的结束回合输入一律忽略）。
var _auto_step := false
var _auto_cancel := false
## 还有出口时第一次点击只提示出口；再点一次才开始。
var _auto_armed := false
var _auto_key := ""
var _auto_totals: Array[int] = []
var log_box: VBoxContainer
## 器物栏（顶栏里的一排器物图标）。
var relic_bar: RelicBar
## 整屏布局：左右两列宽度，网格四周留给 HUD 的边距。
const LEFT_W := 360.0
const RIGHT_W := 290.0
const SIDE_W := 330.0
const TOP_H := 150.0
const BOTTOM_H := 160.0
## 脉动结算单。
var sheet_panel: PrintBox
var sheet_box: VBoxContainer
var sheet_open: bool = true
var last_sheet: Pulse.Result
var last_sheet_tree: TreeModel
var modal: Control
var modal_title: Label
var modal_text: Label
var modal_btns: HFlowContainer
## 新手指导（没有则为 null）与它的提示面板。
var tut: Tutorial
var rules_panel: PrintBox
var tut_next: Button
var coach: CoachMark
var _tut_target: String = ""
var _tut_action: String = ""
var _tut_beat_key: String = ""


func _ready() -> void:
	run = Game.run
	if run == null:
		run = RunState.create()
		Game.run = run
	tut = Game.tutorial
	_build()
	if tut:
		_build_tutorial()
	_refresh()
	_show_phase_modal()
	if tut == null and run.phase == RunState.Phase.PLAY and run.turn == 1 and run.score == 0:
		_season_intro.call_deferred()


## 一季开始时的提示：天灾标题卡（标出被打中的格子）、开局的流派引导、第 1 年秋的进阶提示。
func _season_intro() -> void:
	var msgs: Array[String] = []
	await _season_card()
	if not is_inside_tree():
		return
	if run.is_calamity():
		var cd := Cards.calamity(run.calamity)
		msgs.append("天灾：%s——%s" % [cd.display_name, cd.desc])
		if not run.last_calamity_hit.is_empty():
			msgs.append("被打中的格子已用红框标出；送回手牌的牌这一季不占手牌上限。")
	elif run.year == 1 and run.season == 1:
		var st := Cards.starter(run.starter)
		if st and STARTER_GUIDE.has(run.starter):
			msgs.append("%s的玩法：%s" % [st.display_name, STARTER_GUIDE[run.starter]])
	elif run.year == 1 and run.season == 3:
		var grafts := 0
		for n: TreeNode in run.tree.nodes.values():
			if not n.is_seed() and n.def().is_graft():
				grafts += 1
		if grafts <= 1:
			msgs.append("进阶提示：目标每季都在涨，一个嫁接点很快就不够用。试着再搭一个——两个挨着的末梢中间放一张藤。")
	if not msgs.is_empty():
		_toast(msgs)


## 季节开场的标题卡：季节名 + 季节特性；新的一年先出「第 N 年」并从树心扩散一圈年轮；天灾季是暗红的「天灾 · X」。
const SEASON_COLORS := {1: Color("#F6C9D0"), 2: Color("#FFE08A"), 3: Color("#F2A15E"), 4: Color("#D6E6FF"), 5: Color("#FF8A6A")}


func _season_card() -> void:
	if Game.reduce_motion:
		return
	if run.season == 1 and run.year > 1:
		Game.sfx(&"banner")
		board.shockwave(Palette.GOLD.lightened(0.2))
		await _banner("第 %d 年" % run.year, Color("#FFE7A0"), 0.6, "神树又长了一圈年轮")
		if not is_inside_tree():
			return
	Game.sfx(&"season")
	if run.is_calamity():
		var cd := Cards.calamity(run.calamity)
		board.flash_screen(Color("#FF8A6A"), 0.5)
		Fx.shake(board, 3.0, 0.3)
		await _banner("天灾 · " + cd.display_name, SEASON_COLORS[5], 0.9, cd.desc)
	else:
		await _banner(run.season_label(), SEASON_COLORS.get(run.season, Color.WHITE), 0.7, Rules.season_trait(run.season))


## 每个启程者开局时的一句玩法引导。
const STARTER_GUIDE := {
	&"gardener": "分叉让路径变多，藤把两个挨着的末梢嫁接起来让养分相乘。先搭一个嫁接点，再慢慢搭第二个。",
	&"artisan": "齿轮挨在一起互相加成；熔炉牌按火候翻倍——修剪、冬季枯萎、天灾烧掉的每张牌都让火候 +1，所以剪牌就是在烧火。",
	&"stargazer": "星辰牌看回合：流星在每季最后一回合 ×5、潮汐在奇数回合翻倍。别急着提前收获，把最后一回合打满。",
	&"trader": "商会牌靠养分变强，留着养分别乱花；封印把收获存起来，季末一次释放，封得越久倍率越高。",
}


# ---------- 搭界面 ----------

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# ---------- 牌桌：铺满全屏，网格放在 HUD 之间 ----------
	board = Board3D.new()
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.margins = Vector4(SIDE_W, TOP_H, SIDE_W, BOTTOM_H)
	board.chain_pos = Vector2(18, 330)
	board.chain_width = LEFT_W - 24
	board.cell_clicked.connect(_on_cell_clicked)
	board.cell_hovered.connect(_on_cell_hovered)
	board.hover_cleared.connect(_on_hover_cleared)
	board.card_dropped.connect(_on_card_dropped)
	add_child(board)

	hud = Control.new()
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)

	# ---------- 左列：季节铭牌 / 结算单 / 记录 ----------
	left_col = VBoxContainer.new()
	left_col.position = Vector2(18, 18)
	left_col.custom_minimum_size = Vector2(LEFT_W, 0)
	left_col.add_theme_constant_override("separation", 10)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(left_col)

	var stats := _panel(left_col)
	stats_box = stats
	_raise(stats)
	stats.inner_border = true
	# 面板底下淡印一幅神树版画（PrintBox 会把子控件铺满同一块矩形，先加的画在下面）
	var wm := ArtView.new()
	wm.art_id = &"tree"
	wm.mode = 0
	wm.modulate = Color(1, 1, 1, 0.10)
	wm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.add_child(wm)
	var sv := VBoxContainer.new()
	sv.mouse_filter = Control.MOUSE_FILTER_PASS
	stats.add_child(sv)
	var r1 := _row(sv, "", "")
	lbl_season = r1[0]
	lbl_turn = r1[1]
	lbl_season.theme_type_variation = &"TitleLabel"
	lbl_season.add_theme_font_size_override("font_size", 28)
	lbl_trait = Label.new()
	lbl_trait.theme_type_variation = &"SoftLabel"
	lbl_trait.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sv.add_child(lbl_trait)
	lbl_score = _row(sv, "本季累计", "")[1]
	lbl_score.theme_type_variation = &"NumericLabel"
	lbl_score.add_theme_font_size_override("font_size", 20)
	bar = ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 12)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Palette.CELL
	bg.border_color = Palette.RULE
	bg.set_border_width_all(1)
	var fg := StyleBoxFlat.new()
	fg.bg_color = Palette.OLIVE
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)
	sv.add_child(bar)
	lbl_sap = _row(sv, "养分储备", "")[1]
	lbl_acts = _row(sv, "可放 / 剪 / 移栽", "")[1]
	var buds_row := _row(sv, "空芽点", "")
	lbl_buds = buds_row[1]
	buds_row[0].tooltip_text = "树上空着、还能长新牌的芽点数（按一张普通的茎来数；有深度要求的牌能放的位置可能更少）。\n降到 0 时手牌就放不上去了，只能靠修剪、移栽、重抽或疏枝腾出位置。"
	buds_row[0].mouse_filter = Control.MOUSE_FILTER_STOP
	var heat_row := _row(sv, "火候 / 已燃烧", "")
	lbl_heat = heat_row[1]
	heat_row[0].tooltip_text = "火候：每有一张牌离开牌桌（修剪、冬季枯萎、天灾、祭坛）就 +1，整局累积不清零。熔炉流派的牌按火候翻倍。"
	heat_row[0].mouse_filter = Control.MOUSE_FILTER_STOP
	lbl_res = Label.new()
	lbl_res.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_res.add_theme_font_size_override("font_size", 15)
	lbl_res.mouse_filter = Control.MOUSE_FILTER_PASS
	sv.add_child(lbl_res)
	# 牌库/弃牌和器物已经有实物显示，这两行文字隐藏
	var piles_row := _row(sv, "牌库 / 弃牌", "")
	lbl_piles = piles_row[1]
	lbl_piles.get_parent().visible = false
	lbl_relics = Label.new()
	lbl_relics.visible = false
	sv.add_child(lbl_relics)

	sheet_panel = _panel(left_col)
	_raise(sheet_panel)
	sheet_panel.border_color = Palette.OCHRE
	sheet_panel.visible = false
	sheet_box = VBoxContainer.new()
	sheet_box.add_theme_constant_override("separation", 2)
	sheet_panel.add_child(sheet_box)

	b_log = Button.new()
	b_log.text = "记录 ▸　[L]"
	b_log.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b_log.pressed.connect(_toggle_log)
	left_col.add_child(b_log)
	log_panel = _panel(left_col)
	_raise(log_panel)
	log_panel.visible = false
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 220)
	log_panel.add_child(scroll)
	log_box = VBoxContainer.new()
	log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(log_box)

	# ---------- 上方中间：器物 + 提示丝带 ----------
	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.offset_top = 14
	top.add_theme_constant_override("separation", 8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(top)
	relic_bar = RelicBar.new()
	relic_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top.add_child(relic_bar)
	hint_box = PanelContainer.new()
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	top.add_child(hint_box)
	hint = Label.new()
	hint.theme_type_variation = &"SoftLabel"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(820, 0)
	hint_box.add_child(hint)
	_set_hint_level(HintLevel.NORMAL)

	# ---------- 右上：小按钮 ----------
	var tr := HBoxContainer.new()
	tr.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.offset_right = -18
	tr.offset_top = 18
	tr.add_theme_constant_override("separation", 10)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(tr)
	b_diagram = Button.new()
	b_diagram.text = "图解 [Tab]"
	b_diagram.toggle_mode = true
	b_diagram.tooltip_text = "把立牌折倒，铺开带名字和数值的六边形牌片（按住 Tab 临时查看）"
	b_diagram.toggled.connect(func(_on): _update_diagram())
	tr.add_child(b_diagram)
	b_rules = Button.new()
	b_rules.text = "规则 ?"
	b_rules.pressed.connect(_toggle_rules)
	tr.add_child(b_rules)
	var bcodex := Button.new()
	bcodex.text = "牌组图鉴"
	bcodex.pressed.connect(func(): Game.open_codex(&"season"))
	tr.add_child(bcodex)
	var bmenu := Button.new()
	bmenu.text = "主菜单"
	bmenu.pressed.connect(_to_menu)
	tr.add_child(bmenu)

	# 规则说明：右上弹出的一页
	rules_panel = _panel(hud)
	_raise(rules_panel)
	rules_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
	rules_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	rules_panel.offset_right = -18
	rules_panel.offset_top = 76
	rules_panel.visible = false
	var rl := Label.new()
	rl.theme_type_variation = &"SoftLabel"
	rl.add_theme_color_override("font_color", Palette.INK)
	rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rl.custom_minimum_size = Vector2(420, 0)
	rl.text = Rules.help_text()
	rules_panel.add_child(rl)

	# ---------- 右列：预计脉动 + 印章按钮 + 工具 ----------
	var right := VBoxContainer.new()
	right.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE)
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.grow_vertical = Control.GROW_DIRECTION_BOTH
	right.offset_right = -28
	right.custom_minimum_size = Vector2(RIGHT_W, 0)
	right.add_theme_constant_override("separation", 12)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(right)
	var pp := _panel(right)
	_raise(pp)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 0)
	pp.add_child(pv)
	var pcap := Label.new()
	pcap.text = "下次脉动预计"
	pcap.theme_type_variation = &"PlaqueLabel"
	pcap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(pcap)
	lbl_pulse = Label.new()
	lbl_pulse.theme_type_variation = &"NumericLabel"
	lbl_pulse.add_theme_font_size_override("font_size", 52)
	lbl_pulse.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(lbl_pulse)
	lbl_patterns = Label.new()
	lbl_patterns.add_theme_color_override("font_color", Palette.OCHRE.darkened(0.15))
	lbl_patterns.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_patterns.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pv.add_child(lbl_patterns)
	b_end = SealButton.new()
	b_end.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b_end.pressed.connect(_end_turn)
	right.add_child(b_end)
	b_auto = _button(right, "连续脉动到季末")
	b_auto.pressed.connect(_on_auto_pressed)
	b_auto.visible = false
	# 连续脉动的说明：放在右栏正常布局流里（衬纸 + 墨色字），出现时把下面的按钮往下推
	auto_note = _panel(right)
	auto_note.padding = 8
	auto_note.bg = Palette.CREAM
	auto_note.visible = false
	lbl_auto = Label.new()
	lbl_auto.add_theme_color_override("font_color", Palette.INK)
	lbl_auto.add_theme_font_size_override("font_size", 15)
	lbl_auto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_auto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_auto.custom_minimum_size = Vector2(RIGHT_W - 2 * auto_note.padding, 0)
	auto_note.add_child(lbl_auto)
	b_harvest = _button(right, "提前收获　[G]")
	b_harvest.pressed.connect(_harvest)
	b_harvest.tooltip_text = "本季已达标时可以直接结束本季，剩余每回合折算 %d 养分。" % Rules.HARVEST_SAP_PER_TURN
	b_prune = _button(right, "修剪　[P]")
	b_prune.pressed.connect(_toggle_prune)
	b_prune.tooltip_text = "剪下的牌回到手牌，下回合可以重新打出。"
	b_transplant = _button(right, "移栽　[T]")
	b_transplant.pressed.connect(_toggle_transplant)
	b_transplant.tooltip_text = "把一张牌连同它后面的枝整体挪到另一个空芽点，保留成熟度。每回合 %d 次。" % Rules.TRANSPLANTS
	b_redraw = _button(right, "重抽手牌（%d 养分）　[R]" % Rules.REDRAW_COST)
	b_redraw.pressed.connect(_redraw)
	b_shed = _button(right, "疏枝　[S]")
	b_shed.pressed.connect(_toggle_shed)
	b_shed.tooltip_text = "手牌全部打不出时可用，每季 1 次：弃掉 1 张手牌，得 %d 养分，并获得本回合 1 次免费修剪（这次修剪没有堆肥桶加成）。" % Rules.SHED_SAP
	b_shed.visible = false

	# ---------- 下方：牌库 / 弃牌堆 / 手牌 ----------
	deck_pile = PileView.new()
	deck_pile.title = "牌库"
	deck_pile.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE)
	deck_pile.grow_vertical = Control.GROW_DIRECTION_BEGIN
	deck_pile.offset_left = 40
	deck_pile.offset_bottom = -22
	hud.add_child(deck_pile)
	discard_pile = PileView.new()
	discard_pile.title = "弃牌"
	discard_pile.face_up = true
	discard_pile.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE)
	discard_pile.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	discard_pile.grow_vertical = Control.GROW_DIRECTION_BEGIN
	discard_pile.offset_right = -40
	discard_pile.offset_bottom = -22
	hud.add_child(discard_pile)

	hand_view = HandView.new()
	hand_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hand_view.card_pressed.connect(_select)
	hand_view.card_drag_started.connect(_on_drag_started)
	hand_view.aim_board = board
	add_child(hand_view)
	resized.connect(_place_piles)
	_place_piles.call_deferred()

	fly_layer = Control.new()
	fly_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fly_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fly_layer)
	board.tip_harvested.connect(_on_tip_harvested)
	# 收获数字改由飞向计数槽的浮字表现，牌桌上不再重复画一次
	board.set("tip_numbers", false)

	_build_modal()


## 牌桌上的纸片：墨线边 + 落在桌面上的投影。
func _raise(p: PrintBox) -> void:
	p.shadow_offset = Vector2(5, 6)
	p.shadow_color = Color(Palette.INK, 0.45)
	p.border = 1.5
	p.border_color = Palette.INK


## 把牌库/弃牌堆的位置告诉手牌（抽牌、弃牌动画的起点和终点）。
func _place_piles() -> void:
	if hand_view == null:
		return
	hand_view.deck_point = deck_pile.global_position - hand_view.global_position + deck_pile.top_point()
	hand_view.discard_point = discard_pile.global_position - hand_view.global_position + discard_pile.top_point()


func _toggle_log() -> void:
	log_panel.visible = not log_panel.visible
	b_log.text = ("记录 ▾　[L]" if log_panel.visible else "记录 ▸　[L]")


## 图解视图：按钮常开，或按住 Tab 临时查看。
func _update_diagram() -> void:
	if board is Board3D:
		board.set_diagram(_diagram_hold or (b_diagram != null and b_diagram.button_pressed))


func _input(e: InputEvent) -> void:
	# Tab 抢在焦点切换之前处理
	if e is InputEventKey and e.keycode == KEY_TAB and not e.echo:
		_diagram_hold = e.pressed
		_update_diagram()
		get_viewport().set_input_as_handled()


func _toggle_rules() -> void:
	rules_panel.visible = not rules_panel.visible


func _panel(parent: Node) -> PrintBox:
	var p := PrintBox.new()
	p.shadow_offset = Vector2.ZERO
	p.border = 1.0
	p.border_color = Palette.RULE
	p.padding = 14
	parent.add_child(p)
	return p


func _row(parent: Node, left: String, right: String) -> Array[Label]:
	var h := HBoxContainer.new()
	parent.add_child(h)
	var a := Label.new()
	a.text = left
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(a)
	var b := Label.new()
	b.text = right
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(b)
	return [a, b]


func _button(parent: Node, text: String, variation: StringName = &"") -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.theme_type_variation = variation
	parent.add_child(b)
	return b


func _build_modal() -> void:
	modal = ColorRect.new()
	modal.color = Color(0, 0, 0, 0.45)
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.visible = false
	add_child(modal)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.add_child(c)
	var box := PrintBox.new()
	box.shadow_color = Palette.OCHRE
	box.padding = 28
	c.add_child(box)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(760, 0)
	v.add_theme_constant_override("separation", 14)
	box.add_child(v)
	modal_title = Label.new()
	modal_title.theme_type_variation = &"TitleLabel"
	modal_title.add_theme_font_size_override("font_size", 36)
	v.add_child(modal_title)
	modal_text = Label.new()
	modal_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(modal_text)
	modal_btns = HFlowContainer.new()
	modal_btns.add_theme_constant_override("h_separation", 20)
	modal_btns.add_theme_constant_override("v_separation", 16)
	v.add_child(modal_btns)


# ---------- 刷新 ----------

func _targets() -> Dictionary:
	if transplant_mode and transplant_from != BoardView.NO_CELL:
		var out := {}
		var mvs := run.transplant_targets(transplant_from)
		for c in mvs:
			out[c] = mvs[c].target
		return out
	return _targets_of(sel)


func _targets_of(i: int) -> Dictionary:
	if i < 0 or i >= run.hand.size():
		return {}
	var tg := run.targets_for_hand(i)
	return tut.filter_targets(run, run.hand[i], tg) if tut else tg


func _refresh() -> void:
	if sel >= run.hand.size():
		sel = -1
	var res := run.explained()
	board.highlight = {}
	board.delta = {}
	board.ghost_type = &""
	board.ghost_alert = false
	board.ctx = run.ctx()
	board.set_state(run.tree, res, _targets(), prune_mode or (transplant_mode and transplant_from == BoardView.NO_CELL), flash)
	if transplant_mode and transplant_from != BoardView.NO_CELL:
		board.highlight = Growth.subtree(run.tree, transplant_from)
	# 警示：冬季将枯萎的末梢；天灾季第 1 回合标出刚被打中的格子
	var warn := {}
	for c in run.wither_preview():
		warn[c] = "季末枯萎"
	if run.is_calamity() and run.turn == 1:
		for c in run.last_calamity_hit:
			warn[c] = Cards.calamity(run.calamity).display_name
	board.warn = warn
	_refresh_prune_advice()

	lbl_season.text = run.season_label()
	lbl_turn.text = "回合 %d/%d" % [mini(run.turn, run.turns_this_season()), run.turns_this_season()]
	var shown := run.score if _score_shown < 0 else _score_shown
	lbl_score.text = "%s / %s" % [Pulse.big(shown), Pulse.big(run.target() if _score_shown < 0 else _score_target)]
	bar.max_value = run.target() if _score_shown < 0 else _score_target
	bar.value = mini(shown, int(bar.max_value))
	_pulse_num(res.total)
	if run.is_calamity():
		var cd := Cards.calamity(run.calamity)
		lbl_trait.text = "天灾：%s——%s" % [cd.display_name, cd.desc]
		lbl_trait.add_theme_color_override("font_color", Palette.TERRA)
	else:
		lbl_trait.text = "季节特性：" + Rules.season_trait(run.season)
		lbl_trait.remove_theme_color_override("font_color")
	lbl_relics.text = "器物：" + ("无" if run.relics.is_empty() else "、".join(run.relics.map(func(r): return Cards.relic(r).display_name)))
	lbl_relics.tooltip_text = "
".join(run.relics.map(func(r): return "%s：%s" % [Cards.relic(r).display_name, Cards.relic(r).desc]))
	if relic_bar:
		relic_bar.set_relics(run.relics)
	if board is Board3D:
		if board._season != run.season or board._calamity != (run.calamity if run.is_calamity() else &""):
			board.set_mood(run.season, run.calamity)
	Game.scene_audio(&"season", run.season, run.calamity if run.is_calamity() else &"")
	lbl_patterns.text = "" if res.patterns.is_empty() else "牌型：" + "、".join(res.patterns.map(func(p): return p.label))
	lbl_patterns.visible = not res.patterns.is_empty()
	var pend := run.pending_release()
	if res.stored_total > 0 or pend > 0:
		lbl_patterns.text += ("
" if lbl_patterns.text != "" else "") + "封存：本次 +%s，季末释放 %s" % [Pulse.big(res.stored_total), Pulse.big(pend)]
		lbl_patterns.visible = true
	lbl_sap.text = str(run.sap)
	lbl_piles.text = "%d / %d" % [run.deck.size(), run.discard.size()]
	lbl_acts.text = "%d / %d / %d" % [run.plays, run.prunes, run.transplants]
	var buds := run.free_buds()
	lbl_buds.text = str(buds)
	var buds_col := Palette.OCHRE.darkened(0.1) if buds <= 1 else Palette.INK
	for l: Label in [lbl_buds, lbl_buds.get_parent().get_child(0)]:
		l.add_theme_color_override("font_color", buds_col)
	lbl_heat.text = "%d / %d" % [run.heat, run.burned_total]
	lbl_heat.get_parent().visible = run.heat > 0 or res.family_counts.has(&"forge")
	_refresh_resonance(res)

	var playing := run.phase == RunState.Phase.PLAY
	b_end.disabled = not playing or (tut != null and not tut.can_end_turn())
	b_harvest.disabled = not run.can_harvest() or tut != null
	b_harvest.text = ("提前收获 +%d 养分　[G]" % run.harvest_sap()) if run.can_harvest() else "提前收获（未达标）"
	b_harvest.theme_type_variation = &"PrimaryButton" if run.can_harvest() else &""
	b_prune.disabled = not run.can_prune() or (tut != null and not tut.can_prune_mode())
	b_prune.text = "取消修剪　[P]" if prune_mode else "修剪　[P]"
	b_prune.theme_type_variation = &"ActiveButton" if prune_mode else &""
	b_transplant.disabled = (not run.can_transplant() and not transplant_mode) or (tut != null and not tut.is_free())
	b_transplant.text = "取消移栽　[T]" if transplant_mode else "移栽　[T]"
	b_transplant.theme_type_variation = &"ActiveButton" if transplant_mode else &""
	b_redraw.disabled = not run.can_redraw() or (tut != null and not tut.is_free())
	if shed_mode and not run.can_shed():
		shed_mode = false
	b_shed.visible = tut == null and (run.can_shed() or shed_mode)
	b_shed.text = "取消疏枝　[S]" if shed_mode else "疏枝（本季 1 次）　[S]"
	b_shed.theme_type_variation = &"ActiveButton" if shed_mode else &"PrimaryButton"
	# 手牌全都打不出去：把修剪、移栽亮出来
	if run.hand_stuck() and tut == null:
		if not prune_mode and not b_prune.disabled:
			b_prune.theme_type_variation = &"PrimaryButton"
		if not transplant_mode and not b_transplant.disabled:
			b_transplant.theme_type_variation = &"PrimaryButton"

	_refresh_hand()
	_refresh_hint()
	_refresh_auto()
	if tut:
		_refresh_tutorial()

	for ch in log_box.get_children():
		ch.queue_free()
	for line in run.log_lines.slice(0, 14):
		var l := Label.new()
		l.text = line
		l.theme_type_variation = &"SoftLabel"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		log_box.add_child(l)


## 共鸣面板：牌桌上各流派的牌数与下一个阈值；已激活的层数用流派色。
func _refresh_resonance(res: Pulse.Result) -> void:
	var parts: Array[String] = []
	var tips: Array[String] = []
	for f in CardDef.FAMILY_NAMES:
		if f == &"wood" or not res.family_counts.has(f):
			continue
		var t := Pulse.resonance_text(f, res.family_counts[f])
		var tier: int = res.resonance.get(f, 0)
		parts.append(t + ("（%d 层）" % tier if tier > 0 else ""))
		tips.append("%s：%s" % [CardDef.FAMILY_NAMES[f], Pulse.resonance_desc(f)])
	lbl_res.visible = not parts.is_empty()
	lbl_res.text = "共鸣　" + "　".join(parts)
	lbl_res.tooltip_text = "牌桌上同一流派的牌达到 2 / 4 / 6 张时激活共鸣。
" + "
".join(tips)
	lbl_res.add_theme_color_override("font_color", Palette.OCHRE.darkened(0.2) if not res.resonance.is_empty() else Palette.SOFT)


func _refresh_hand() -> void:
	var sig := ",".join(run.hand.map(func(x): return String(x)))
	if sig != _hand_sig:
		_hand_sig = sig
		hand_view.sync(run.hand)
	deck_pile.count = run.deck.size()
	discard_pile.count = run.discard.size()
	var discarding := run.phase == RunState.Phase.DISCARD
	for ch in hand_view.cards():
		var can := not _targets_of(ch.index).is_empty()
		ch.disabled = not can and not discarding and not shed_mode
		ch.selected = ch.index == sel
		if discarding:
			ch.note = "点击弃掉"
			ch.note_alert = true
		elif shed_mode:
			ch.note = "点击疏枝：弃掉换 %d 养分" % Rules.SHED_SAP
			ch.note_alert = true
		elif run.is_fresh(ch.index):
			ch.note = "刚剪下：下回合可用"
			ch.note_alert = false
		elif tut and not tut.card_allowed(ch.card_id):
			ch.note = "指导中暂不使用"
			ch.note_alert = true
		else:
			ch.note = "" if can else ("本回合已放满" if run.plays <= 0 else Growth.hand_reason(run.tree, ch.card_id, run.ctx()))
			ch.note_alert = not can
	# 本回合放满了：印章按钮呼吸，提示该脉动了
	b_end.urge = run.phase == RunState.Phase.PLAY and (run.plays <= 0 or hand_view.cards().all(func(c): return c.disabled))


## 提示丝带的三档：普通说明 / 琥珀提示（同一季第一次卡死）/ 关键警告（再次卡死、季末枯萎、放下后封死芽点这类会直接输分的情况）。
enum HintLevel { NORMAL, CAUTION, WARN }
var hint_level: int = -1
## 卡死提示的分档计数（同一季第一次琥珀、第二次起红色）。
var stuck_alert := StuckAlert.new()


## 设置提示丝带的文字和档位。警告档用赭红底、奶白粗字、字号 +2，一眼能和普通说明区分。
func _set_hint(text: String, level: int = HintLevel.NORMAL) -> void:
	hint.text = text
	_set_hint_level(level)


func _set_hint_level(level: int) -> void:
	if level == hint_level:
		return
	hint_level = level
	var warn := level == HintLevel.WARN
	var caution := level == HintLevel.CAUTION
	var strong := warn or caution
	var sb := StyleBoxFlat.new()
	sb.bg_color = hint_bg_color(level)
	sb.border_color = Palette.GOLD if warn else (Palette.GOLD.darkened(0.15) if caution else Color(Palette.OCHRE, 0.9))
	sb.border_width_top = 2 if strong else 1
	sb.border_width_bottom = 2 if strong else 1
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 7 if strong else 6
	sb.content_margin_bottom = 7 if strong else 6
	if strong:
		sb.shadow_color = Color(Palette.INK, 0.35 if warn else 0.22)
		sb.shadow_size = 6
	hint_box.add_theme_stylebox_override("panel", sb)
	hint.add_theme_color_override("font_color", Palette.CREAM if warn else Palette.INK)
	hint.add_theme_font_override("font", Palette.body() if strong else Palette.caption())
	hint.add_theme_font_size_override("font_size", 22 if strong else 19)


## 各档底色：普通米色纸 / 琥珀 / 赭红。
static func hint_bg_color(level: int) -> Color:
	match level:
		HintLevel.WARN:
			return Color(Palette.TERRA.darkened(0.12), 0.96)
		HintLevel.CAUTION:
			return Color(Palette.OCHRE.lightened(0.28), 0.97)
	return Color(Palette.SHEET, 0.96)


## 提示条悬停说明：有内容时才接收鼠标，避免挡住下面的牌桌。
func _set_hint_tooltip(text: String) -> void:
	if hint_box.tooltip_text == text:
		return
	hint_box.tooltip_text = text
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE if text == "" else Control.MOUSE_FILTER_STOP


func _refresh_hint() -> void:
	_set_hint_level(HintLevel.NORMAL)
	_set_hint_tooltip("")
	var stuck_nth := stuck_alert.observe(run.year * 10 + run.season, run.turn,
		tut == null and run.phase == RunState.Phase.PLAY and run.hand_stuck())
	if run.phase == RunState.Phase.DISCARD:
		hint.text = "手牌超过上限 %d：点手牌弃掉，还需弃 %d 张。" % [run.hand_limit(), run.overflow()]
	elif transplant_mode and transplant_from == BoardView.NO_CELL:
		hint.text = "移栽模式：点一张牌，把它和它后面的枝一起挪走。"
	elif transplant_mode:
		hint.text = "移栽%s：点亮的格子是新位置（整段枝随新朝向旋转）。右键或 Esc 取消。" % _nm(run.tree.at(transplant_from))
	elif shed_mode:
		hint.text = "疏枝：点一张手牌弃掉，得 %d 养分，并获得本回合 1 次免费修剪。每季只能用 1 次。按 S 或 Esc 取消。" % Rules.SHED_SAP
	elif prune_mode:
		hint.text = "修剪模式：点一张牌，剪掉它和它后面的所有枝。标签是「脉动增减 / 空芽点增减」；「推荐」= 能打出的手牌最多，其次剪后能长出分叉，再其次脉动损失最小。"
	elif sel >= 0:
		hint.text = "选中%s：点亮的虚线格可以放。把鼠标移到格子上查看预计变化。" % Cards.get_def(run.hand[sel]).display_name
	elif tut == null and run.hand_stuck():
		# 提示条只留一行推荐；移栽、重抽、疏枝、集市加芽点放进悬停和右栏按钮高亮
		var adv := _prune_advice() if run.can_prune() else []
		var best := {}
		if not adv.is_empty():
			best = (adv[0] as Dictionary).duplicate()
			best["name"] = _nm(run.tree.at(best.k))
		hint.text = StuckAlert.banner_text(not best.is_empty(), best.get("live", false))
		_set_hint_tooltip(StuckAlert.exits_tooltip(best, run.can_prune(), run.can_transplant(),
			Rules.REDRAW_COST if run.can_redraw() else 0, Rules.SHED_SAP if run.can_shed() else 0))
		_set_hint_level(HintLevel.WARN if StuckAlert.is_warning(stuck_nth) else HintLevel.CAUTION)
	elif tut == null and run.phase == RunState.Phase.PLAY and run.turn >= 2 and run.score < run.target() and run.projected_total() < run.target():
		hint.text = "照现在的预计，本季打完约 %s，还差 %s。再搭一个嫁接点、换上更强的末梢，或者花养分重抽。" % [Pulse.big(run.projected_total()), Pulse.big(run.target() - run.projected_total())]
	elif tut == null and Rules.is_winter(run.season) and not run.wither_preview().is_empty():
		_set_hint("冬季：标着「季末枯萎」的 %d 个最老末梢会在季末离开牌桌（刻「坚韧」或移栽可以保住）。" % run.wither_preview().size(), HintLevel.WARN)
	elif tut and _tut_action != "":
		hint.text = "新手指导：" + _tut_action
	else:
		hint.text = "选一张手牌开始生长，或者直接结束回合让神树脉动。"


# ---------- 输入 ----------

func _select(i: int) -> void:
	if _auto_running:  # 连续脉动期间只放行停止按钮
		return
	if run.phase == RunState.Phase.DISCARD:
		if run.discard_card(i):
			Game.sfx(&"click", 0.8)
			_hand_sig = ""
			_after_action()
		return
	if shed_mode:
		_shed(i)
		return
	Game.sfx(&"click", 1.2)
	sel = -1 if sel == i else i
	prune_mode = false
	_cancel_transplant()
	flash = {}
	_refresh()


func _on_drag_started(i: int) -> void:
	sel = i
	prune_mode = false
	flash = {}
	_refresh()


func _on_card_dropped(i: int, c: Vector2i) -> void:
	sel = i
	_place(c)


func _on_cell_clicked(c: Vector2i) -> void:
	if _auto_running:  # 连续脉动期间只放行停止按钮
		return
	if board.is_animating():
		return
	if transplant_mode:
		if transplant_from == BoardView.NO_CELL:
			if c != TreeModel.SEED_KEY and run.tree.has(c):
				if run.transplant_targets(c).is_empty():
					_set_hint("%s没有可以挪去的位置（藤不能作为移栽的起点；子枝里有接到外面的藤也不行）。" % _nm(run.tree.at(c)))
					return
				transplant_from = c
				Game.sfx(&"click", 1.1)
				_refresh()
		elif c == transplant_from:
			transplant_from = BoardView.NO_CELL
			_refresh()
		elif run.transplant(transplant_from, c):
			Game.sfx(&"place")
			board.stamp_at(c, Palette.OCHRE)
			Fx.shake(board, 1.2, 0.15)
			_cancel_transplant()
			flash = {}
			_after_action()
		return
	if prune_mode:
		if tut and not tut.prune_allowed(run, c):
			return
		var buds0 := _open_bud_cells()
		var gain := run.prune(c)
		if gain >= 0:
			Game.sfx(&"prune")
			# 剪掉的枝头飘落叶子
			Fx.falling_leaves(board, board.center_of(c))
			_bud_gain_fx(c, buds0)
			prune_mode = false
			flash = {}
			_after_action()
	elif sel >= 0:
		_place(c)


func _place(c: Vector2i) -> void:
	if board.is_animating() or not _targets().has(c):
		return
	var card_id := run.hand[sel]
	var played := sel
	var pv0 := run.preview()
	var res0: Dictionary = pv0.resonance.duplicate()
	var total0 := pv0.total
	if run.place(sel, c):
		hand_view.mark_played(played, board.global_position + board.center_of(c))
		Game.sfx(&"place")
		# 落牌：墨迹扩散 + 纸片压印
		var def := Cards.get_def(card_id)
		board.stamp_at(c, Palette.card_color(def.color_key))
		Fx.shake(board, 1.5, 0.18)
		sel = -1
		flash = {}
		_after_action()
		_after_place_fx(c, res0, total0)


## 「下次脉动」变化的统一写法：总分在前，差值标 +N / −N。放牌悬停、放牌后的浮字都用它，
## 和右栏「下次脉动预计」是同一个数（RunState.preview_place == 放下后的 preview().total）。
## with_before：带上原来的分数（「44 → 52（+8）」）；否则只写新总分（「52（+8）」）。
static func pulse_change_text(before: int, after: int, with_before: bool = true) -> String:
	var d := after - before
	var ds := "±0" if d == 0 else (("+%s" if d > 0 else "−%s") % Pulse.big(absi(d)))
	if with_before:
		return "%s → %s（%s）" % [Pulse.big(before), Pulse.big(after), ds]
	return "%s（%s）" % [Pulse.big(after), ds]


## 放牌后的反馈：浮字「下次脉动 52（+8）」；某个流派的共鸣升了一层时，横幅 + 和弦 + 该流派的牌一起亮。
func _after_place_fx(c: Vector2i, res0: Dictionary, total0: int) -> void:
	var pv := run.preview()
	var d := pv.total - total0
	if d != 0:
		var at := board.global_position + board.center_of(c) + Vector2(0, -board.hex_size * 1.3)
		_float_label("下次脉动 " + pulse_change_text(total0, pv.total, false), at,
			Palette.GOLD.lightened(0.35) if d > 0 else Palette.TERRA.lightened(0.2), 26, 40.0, 1.1)
	for f in pv.resonance:
		var tier: int = pv.resonance[f]
		if tier > int(res0.get(f, 0)):
			_resonance_up(f, tier)
			break


func _resonance_up(f: StringName, tier: int) -> void:
	var col := Palette.family_color(f)
	var cells: Array = []
	for n: TreeNode in run.tree.nodes.values():
		if not n.is_seed() and n.def().has_family(f):
			cells.append(n.key)
	board.flash_cells(cells, col, 1.1)
	Game.sfx(&"chord")
	var nm: String = CardDef.FAMILY_NAMES.get(f, String(f))
	_banner("%s共鸣 · 第%d层" % [nm, tier], col.lightened(0.35), 0.9, Pulse.resonance_desc(f))


func _on_cell_hovered(c: Vector2i) -> void:
	_set_hint_level(HintLevel.NORMAL)
	_set_hint_tooltip("")
	var now := run.preview().total
	board.highlight = {}
	board.delta = {}
	board.ghost_type = &""
	board.ghost_alert = false
	board.set_trace(BoardView.NO_CELL)
	board.set_chain("")
	if transplant_mode:
		if transplant_from == BoardView.NO_CELL and c != TreeModel.SEED_KEY and run.tree.has(c):
			board.highlight = Growth.subtree(run.tree, c)
			hint.text = "移栽%s：连同后面 %d 张一起挪走。" % [_nm(run.tree.at(c)), board.highlight.size() - 1]
		elif transplant_from != BoardView.NO_CELL:
			board.highlight = Growth.subtree(run.tree, transplant_from)
			var after := run.tree_after_transplant(transplant_from, c)
			if after:
				hint.text = "挪到这里：下次脉动 %s → %s，空芽点 %d → %d" % [Pulse.big(now), Pulse.big(Pulse.resolve(after, run.ctx()).total),
					run.free_buds(), run.free_buds_of(after)]
		board.queue_redraw()
		return
	if sel >= 0 and board.targets.has(c):
		_preview_placement(c, now)
	elif sel >= 0:
		var why := Growth.why_not(run.tree, run.hand[sel], c, run.ctx())
		if tut and why == "":
			why = "新手指导这一步请按提示放在指定位置。"
		hint.text = ("不能放在这里：" + why) if why != "" else "这里不能放。"
	elif prune_mode and c != TreeModel.SEED_KEY and run.tree.has(c) and (tut == null or tut.prune_allowed(run, c)):
		var a := _advice_at(c)
		if not a.is_empty():
			board.highlight = Growth.subtree(run.tree, c)
			var buds: String = ("空出 %d 芽点" % a.buds_freed) if a.buds_freed > 0 else ("空芽点 %d→%d" % [a.buds_before, a.buds_after])
			var when: String = "剪下的牌本回合就能再打" if a.live else "下回合 %d 张手牌可打出" % a.playable_next
			hint.text = "剪掉 %d 张：脉动 %s→%s，养分 +%d，%s，%s%s%s" % [a.count, Pulse.big(a.before), Pulse.big(a.after),
				a.gain, buds, when, "，能长出分叉" if a.fork_room else "", "（推荐）" if c == board.prune_best else ""]
	elif run.tree.has(c) and not board.is_animating() and not prune_mode:
		_show_flow(c)
	else:
		_refresh_hint()
		var lt := run.tree.land_at(c)
		if lt != Land.Type.PLAIN:
			_set_hint("%s：%s" % [Land.name_of(lt), Land.desc_of(lt)])
	board.queue_redraw()


## 悬停一张牌：牌桌上播放从树心到它的养分流动，左上角显示完整计算链。
func _show_flow(c: Vector2i) -> void:
	board.set_trace(c)
	var res := board.pulse
	var nodes := board._trace_nodes.keys()
	nodes.sort_custom(func(a, b): return run.tree.at(a).order < run.tree.at(b).order)
	var lines: Array[String] = []
	for x in nodes:
		var n := run.tree.at(x)
		if n.is_seed():
			lines.append("树心 输出 %s（第%d年%s，每季翻倍）" % [Pulse.big(res.out[x]), run.year, Rules.season_name(run.season)])
			continue
		var tr: Array = res.trace.get(x, [])
		var steps: Array = tr if n.def().is_graft() else tr.slice(1)
		var ops: Array[String] = []
		for st in steps:
			ops.append(String(st.op) if st.label == n.def().display_name else "%s %s" % [st.label, st.op])
		lines.append("→ %s：%s = %s" % [n.def().display_name, "，".join(ops), Pulse.big(res.out[x])])
	var n := run.tree.at(c)
	if res.tips.has(c):
		var tt: Array = res.tip_trace.get(c, [])
		var parts: Array[String] = [Pulse.big(res.out[c])]
		for st in tt.slice(1):
			parts.append("%s %s" % [st.label, st.op])
		if parts.size() == 1:
			lines.append("末梢收获 %s（没有额外加成）" % Pulse.big(res.contrib[c]))
		else:
			lines.append("末梢收获：%s = %s" % ["，".join(parts), Pulse.big(res.contrib[c])])
	else:
		lines.append("（%s不是末梢：养分继续流向后面的 %d 张牌，它自己不计分）" % [_nm(n), n.children.size()])
	board.chain_pos = Vector2(18, _left_col_bottom() + 12)
	board.set_chain("\n".join(lines))
	if n.is_seed():
		hint.text = "树心：每季成熟一次，输出的养分翻倍；第 y 年再乘以 y。"
	else:
		hint.text = "%s（%s）：%s" % [n.def().display_name, n.def().tag_line(), n.def().desc]
		if not n.marks.is_empty():
			hint.text += "  年轮：" + "、".join(n.marks.map(func(m): return Rules.mark_name(m)))


## 左栏最下面一个可见面板的底边（算式框放在它下面，不被指导面板或结算单挡住）。
func _left_col_bottom() -> float:
	var bottom := 330.0
	for ch in left_col.get_children():
		if ch is Control and ch.visible:
			bottom = maxf(bottom, ch.get_global_rect().end.y - board.get_global_rect().position.y)
	return bottom


## 放牌预览里「被接上的末梢」那一句：说人话，不说「不再是末梢：树心 −1」。
static func lost_tips_text(lost: Array[String]) -> String:
	return "接上后%s不再计分（不再是末梢）：%s" % ["它" if lost.size() == 1 else "它们", "、".join(lost)]


## 悬停目标格：画预览牌，标出每个末梢收获的增减，并用一句话说清楚为什么。
func _preview_placement(c: Vector2i, now: int) -> void:
	var after_tree := run.tree_after_place(sel, c)
	if after_tree == null:
		return
	board.ghost_type = run.hand[sel]
	var before := board.pulse
	var after := run.explained_place(sel, c)  # 已扣出牌费：B 就是放下后「下次脉动预计」显示的数
	var gained: Array[String] = []
	var lost: Array[String] = []
	var d := {}
	for k in before.tip_list:
		var b: int = before.contrib[k]
		var a: int = after.contrib.get(k, 0)
		if not after.tips.has(k):
			d[k] = -b
			lost.append("%s −%s" % [_nm(run.tree.at(k)), Pulse.big(b)])
		elif a != b:
			d[k] = a - b
			gained.append("%s %s%s" % [_nm(run.tree.at(k)), "+" if a >= b else "−", Pulse.big(absi(a - b))])
	for k in after.tip_list:
		if not before.tips.has(k):
			d[k] = after.contrib[k]
			gained.append("新末梢%s +%s" % [_nm(after_tree.at(k)), Pulse.big(after.contrib[k])])
	board.delta = d
	var parts: Array[String] = []
	if not gained.is_empty():
		parts.append("、".join(gained))
	if not lost.is_empty():
		parts.append(lost_tips_text(lost))
	var mult := ""
	if after.total_mult != 1.0:
		mult = "（整树 ×%s）" % Pulse.num(after.total_mult)
	# 空芽点变化：放下后归零、手里还有别的牌要长上树时，警告「封死整棵树」并把预览牌描红
	var buds_now := run.free_buds()
	var buds_after := run.free_buds_after(after_tree)
	var buds := "空芽点 %d → %d" % [buds_now, buds_after]
	var seal := buds_after == 0 and run.hand.size() > 1
	board.ghost_alert = seal
	var text := "放在这里：下次脉动 %s%s。%s" % [pulse_change_text(now, after.total), mult, "；".join(parts)]
	if seal:
		text = "注意：这会封死整棵树（%s）：之后只能靠修剪、移栽、重抽或疏枝。%s" % [buds, text]
	else:
		text += "%s%s。" % ["" if parts.is_empty() else "；", buds]
	_set_hint(text, HintLevel.WARN if seal else HintLevel.NORMAL)


## 修剪决策预览（教程里只保留允许剪的格子）；第一条是推荐格。局面不变时用缓存。
func _prune_advice() -> Array:
	var sig := "%d|%d|%d|%s|%s|%d|%d|%d|%d|%d" % [run.tree.size(), run.tree.next_order, run.turn, ",".join(run.hand.map(func(x): return String(x))),
		str(run.hand_fresh), run.sap, run.prunes, run.next_tip_bonus, run.phase, run.season]
	if sig != _advice_sig:
		_advice_sig = sig
		_advice = run.prune_advice()
		if tut:
			_advice = _advice.filter(func(a): return tut.prune_allowed(run, a.k))
	return _advice


func _advice_at(c: Vector2i) -> Dictionary:
	for a in _prune_advice():
		if a.k == c:
			return a
	return {}


## 修剪模式：每个候选格浮出「−44 / +2芽」，推荐格加描边；手牌卡住时（不在修剪模式）也标出推荐格。
func _refresh_prune_advice() -> void:
	var tags := {}
	var best := BoardView.NO_CELL
	var stuck := tut == null and run.hand_stuck() and run.can_prune() and not transplant_mode and sel < 0
	if prune_mode or stuck:
		var adv := _prune_advice()
		if not adv.is_empty():
			best = adv[0].k
		if prune_mode:
			for a in adv:
				tags[a.k] = _advice_tag(a)
	board.prune_tags = tags
	board.prune_best = best


static func _advice_tag(a: Dictionary) -> String:
	var l: int = a.loss
	var b: int = a.buds_freed
	var ls := ("−%s" % Pulse.big(l)) if l > 0 else (("+%s" % Pulse.big(-l)) if l < 0 else "±0")
	var bs := ("+%d芽" % b) if b > 0 else (("−%d芽" % -b) if b < 0 else "±0芽")
	return "%s / %s" % [ls, bs]


func _nm(n: TreeNode) -> String:
	return "树心" if n.is_seed() else n.def().display_name


## 下次脉动预计：变大时数字跳一下；一下翻倍（或更多）时跳得更大、闪一下金色。
func _pulse_num(value: int) -> void:
	var old: int = lbl_pulse.get_meta(&"num", -1)
	_set_num(lbl_pulse, value)
	if old <= 0 or value <= old or Game.reduce_motion:
		return
	if value >= old * 2:
		_punch(lbl_pulse, 1.5)
		lbl_pulse.modulate = Color(1.35, 1.15, 0.7)
		var tw := lbl_pulse.create_tween()
		tw.tween_property(lbl_pulse, "modulate", Color.WHITE, 0.5).set_delay(0.1)
	else:
		_punch(lbl_pulse, 1.1)


## 牌桌上所有空着的芽点：格子 -> 指向它的那张牌。
func _open_bud_cells() -> Dictionary:
	var out := {}
	for bd in Growth.bud_report(run.tree, run.ctx()):
		if bd.status == &"open" and not out.has(bd.cell):
			out[bd.cell] = bd.from
	return out


## 修剪空出芽点的正反馈：新空出的芽点放大冒出，剪口飘出「+N 芽」（短暂出现）。
func _bud_gain_fx(c: Vector2i, before: Dictionary) -> void:
	var now := _open_bud_cells()
	var fresh := []
	for cell in now:
		if not before.has(cell):
			fresh.append({"from": now[cell], "cell": cell})
	if fresh.is_empty():
		return
	board.pop_buds(fresh)
	var at := board.global_position + board.center_of(c) + Vector2(0, -board.hex_size * 1.2)
	var txt := "+%d 芽" % fresh.size()
	if not Game.reduce_motion:
		_float_label(txt, at, Color("#B7D47A"), 26, 44.0, 1.0)
		return
	# 减少动效：不弹不飘，静止显示一下就消失
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", Color("#B7D47A"))
	l.add_theme_color_override("font_outline_color", Color(Palette.INK, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fly_layer.add_child(l)
	l.reset_size()
	l.position = at - l.size * 0.5
	var tw := l.create_tween()
	tw.tween_interval(1.0)
	tw.tween_callback(l.queue_free)


## 数字变化时滚动过去，静止时不动。
func _set_num(label: Label, value: int) -> void:
	if label.get_meta(&"num", -1) == value:
		return
	Fx.count_to(label, value, 0.45)


func _on_hover_cleared() -> void:
	board.highlight = {}
	board.delta = {}
	board.ghost_type = &""
	board.ghost_alert = false
	board.set_trace(BoardView.NO_CELL)
	board.set_chain("")
	board.queue_redraw()
	_refresh_hint()


func _toggle_shed() -> void:
	if _auto_running:  # 连续脉动期间只放行停止按钮
		return
	if tut != null or board.is_animating():
		return
	if not shed_mode and not run.can_shed():
		return
	shed_mode = not shed_mode
	sel = -1
	prune_mode = false
	_cancel_transplant()
	_refresh()


## 疏枝：弃掉第 i 张手牌；成功后直接进入修剪模式，用掉送的那次修剪。
func _shed(i: int) -> void:
	shed_mode = false
	if not run.shed(i):
		_refresh()
		return
	Game.sfx(&"prune")
	_hand_sig = ""
	sel = -1
	prune_mode = run.can_prune()
	flash = {}
	_after_action()


func _toggle_prune() -> void:
	if _auto_running:  # 连续脉动期间只放行停止按钮
		return
	if not run.can_prune() and not prune_mode:
		return
	if tut and not tut.can_prune_mode() and not prune_mode:
		return
	prune_mode = not prune_mode
	shed_mode = false
	sel = -1
	_cancel_transplant()
	_refresh()


func _toggle_transplant() -> void:
	if _auto_running:  # 连续脉动期间只放行停止按钮
		return
	if transplant_mode:
		_cancel_transplant()
	elif run.can_transplant() and (tut == null or tut.is_free()):
		transplant_mode = true
		transplant_from = BoardView.NO_CELL
		prune_mode = false
		shed_mode = false
		sel = -1
	_refresh()


func _cancel_transplant() -> void:
	transplant_mode = false
	transplant_from = BoardView.NO_CELL


func _harvest() -> void:
	if _auto_running:  # 连续脉动期间只放行停止按钮
		return
	if board.is_animating() or tut != null or not run.can_harvest():
		return
	sel = -1
	prune_mode = false
	_cancel_transplant()
	run.harvest()
	Game.sfx(&"win")
	Game.save()
	_refresh()
	_show_phase_modal()


func _redraw() -> void:
	if _auto_running:  # 连续脉动期间只放行停止按钮
		return
	if tut and not tut.is_free():
		return
	if run.redraw():
		hand_view.discard_all()
		_hand_sig = ""
		sel = -1
		_after_action()


func _end_turn() -> void:
	if board.is_animating() or (tut and not tut.can_end_turn()) or (_auto_running and not _auto_step):
		return
	var snap := run.tree.copy()
	last_sheet = run.explained()
	last_sheet_tree = snap
	var first_pulse := run.turn == 1
	var before := run.score
	var target_before := run.target()
	var res := run.end_turn()
	if res == null:
		return
	if tut == null:
		var msgs := Game.profile.record_pulse(run, snap, res)
		if run.phase == RunState.Phase.WON:
			msgs.append_array(Game.profile.record_progress(run))
		_toast(msgs)
	sel = -1
	prune_mode = false
	_cancel_transplant()
	flash = res.contrib.duplicate()
	if _auto_running:
		await _auto_pulse_fx(res)
		return
	hand_view.draw_delay = board.pulse_duration(snap)
	if not Game.reduce_motion:
		_score_shown = before
		_score_target = target_before
	_after_action()
	_build_sheet()
	if _score_shown >= 0:
		_tally_open(target_before)
	board.play_pulse(snap, res)
	if relic_bar:
		relic_bar.flash(_active_relics(snap, res, first_pulse), 0.25)
	if board.is_animating():
		await board.pulse_finished
	if _score_shown >= 0:
		# 等所有飞行中的数字落进计数槽（修复：最后一个末梢的数字晚于脉动尾声落地）
		var guard := 0
		while _tally_flying > 0 and guard < 120:
			await get_tree().process_frame
			guard += 1
		await _score_finale(res, before + res.total, target_before)
		if not is_inside_tree():
			return
	match run.phase:
		RunState.Phase.LOST:
			Game.sfx(&"lose")
		RunState.Phase.REWARD, RunState.Phase.RELIC, RunState.Phase.WON:
			Game.sfx(&"win")
	_show_phase_modal()
	_new_turn_pulse_note(res.total)


## 新回合开头：脉动后末梢成熟、养分和回合加成变了，「下次脉动预计」和刚结算的分数不同——
## 在右栏数字旁飘一句、提示条写一句，标清这是回合之间的变化，不是放牌预览算错了。
func _new_turn_pulse_note(last_total: int) -> void:
	if run.phase != RunState.Phase.PLAY or not is_inside_tree():
		return
	var now := run.preview().total
	if now == last_total:
		return
	var txt := new_turn_text(last_total, now)
	if tut == null and hint_level != HintLevel.WARN:  # 不盖掉新手指导和卡死之类的警告
		_set_hint(txt + "：末梢成熟、养分和回合加成变化后重新算的。")
	# 飘在「下次脉动预计」框的上沿外面，不压住框里的字
	var plaque := (lbl_pulse.get_parent().get_parent() as Control).get_global_rect()
	_float_label(txt, Vector2(plaque.get_center().x, plaque.position.y - 18.0),
		Palette.GOLD.lightened(0.35) if now > last_total else Palette.TERRA.lightened(0.2), 20, 22.0, 1.8)


static func new_turn_text(last_total: int, now: int) -> String:
	return "新回合 · 下次脉动 " + pulse_change_text(last_total, now)


# ---------- 连续脉动到季末 ----------

func _refresh_auto() -> void:
	if b_auto == null:
		return
	if _auto_running:
		b_auto.visible = true
		b_auto.disabled = false
		b_auto.text = "停止连续脉动"
		b_auto.theme_type_variation = &""
		auto_note.visible = false
		return
	var show := tut == null and AutoPulse.offered(run)
	b_auto.visible = show
	if not show:
		_auto_armed = false
		auto_note.visible = false
		return
	# 预计分只在局面变化时重算（在拷贝上模拟到季末）
	var key := "%d|%d|%d|%d|%d|%s|%s" % [run.year, run.season, run.turn, run.score, run.sap, AutoPulse.tree_sig(run.tree), ",".join(run.hand.map(func(x): return String(x)))]
	if key != _auto_key:
		_auto_key = key
		_auto_totals = AutoPulse.forecast(run)
		_auto_armed = false
	b_auto.disabled = false
	b_auto.text = "连续脉动到季末（预计 %s）" % AutoPulse.forecast_text(_auto_totals)
	var exits := AutoPulse.exits(run)
	var notes: Array[String] = []
	# 卡死时的出口已经写在顶部提示条里，这里只放二次确认说明，不再重复
	if _auto_armed and not exits.is_empty():
		notes.append("再点一次就连续脉动；遇到天灾、枯萎、达标或有牌可打时会停下。")
	if _auto_totals.size() > 1 and AutoPulse.same(_auto_totals):
		notes.append("树没有变化，所以每回合得分相同。")
	lbl_auto.text = "\n".join(notes)
	auto_note.visible = not notes.is_empty()
	b_auto.theme_type_variation = &"PrimaryButton" if exits.is_empty() or _auto_armed else &""


func _on_auto_pressed() -> void:
	if _auto_running:
		_auto_cancel = true
		return
	if not AutoPulse.exits(run).is_empty() and not _auto_armed:
		_auto_armed = true
		_refresh_auto()
		return
	await _auto_pulse()


## 逐回合调用现有的 _end_turn（精简动效），遇到 AutoPulse.stop_reason 给出的情况就停。
func _auto_pulse() -> void:
	if _auto_running or tut != null or not AutoPulse.offered(run) or board.is_animating():
		return
	_auto_running = true
	_auto_cancel = false
	_auto_armed = false
	sel = -1
	prune_mode = false
	_cancel_transplant()
	var why := ""
	var turn0 := -1
	while true:
		turn0 = run.turn
		var before := AutoPulse.snapshot(run)
		_auto_step = true
		await _end_turn()
		_auto_step = false
		if not is_inside_tree():
			return
		why = AutoPulse.stop_reason(run, before)
		if why == "" and run.turn == turn0:
			why = "这一回合没能脉动。"
		if why != "" or _auto_cancel:
			break
	_auto_running = false
	_auto_key = ""
	_refresh()
	if why != AutoPulse.END and run.phase == RunState.Phase.PLAY:
		hint.text = "连续脉动停下了：" + (why if why != "" else "你按了停止。")


## 连续脉动的一拍：牌桌末梢一闪、分数飞字，短暂停顿；减少动效时什么都不播。
func _auto_pulse_fx(res: Pulse.Result) -> void:
	_after_action()
	_build_sheet()
	if not Game.reduce_motion:
		board.flash_cells(res.contrib.keys(), Palette.GOLD.lightened(0.2), 0.45)
		Game.sfx(&"pulse")
		_float_label("+" + Pulse.big(res.total), _tally_center(), Palette.GOLD.lightened(0.3), 34, 40.0, 0.6)
		_punch(lbl_score, 1.2)
		await get_tree().create_timer(0.5).timeout
		if not is_inside_tree():
			return
	match run.phase:
		RunState.Phase.LOST:
			Game.sfx(&"lose")
		RunState.Phase.REWARD, RunState.Phase.RELIC, RunState.Phase.WON:
			Game.sfx(&"win")
	_show_phase_modal()


# ---------- 计分演出 ----------

## 计分演出的「本回合」计数槽：浮在牌桌上方，收集每个末梢飞来的数字，最后整笔飞进季节铭牌。
var _tally: Label
var _tally_sub: Label
var _tally_val: int = 0
var _tally_flying: int = 0
var _tally_target: int = 1


func _tally_open(target: int) -> void:
	_tally_close()
	_tally_val = 0
	_tally_flying = 0
	_tally_target = maxi(1, target)
	_tally = Label.new()
	_tally.text = "0"
	_tally.add_theme_font_override("font", Palette.numeric())
	_tally.add_theme_font_size_override("font_size", 56)
	_tally.add_theme_color_override("font_color", Palette.CREAM)
	_tally.add_theme_color_override("font_outline_color", Color(Palette.INK, 0.9))
	_tally.add_theme_constant_override("outline_size", 14)
	_tally.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tally.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fly_layer.add_child(_tally)
	_tally_sub = Label.new()
	_tally_sub.text = "本回合收获"
	_tally_sub.add_theme_font_size_override("font_size", 18)
	_tally_sub.add_theme_color_override("font_color", Palette.GOLD.lightened(0.35))
	_tally_sub.add_theme_color_override("font_outline_color", Color(Palette.INK, 0.9))
	_tally_sub.add_theme_constant_override("outline_size", 6)
	_tally_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tally_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fly_layer.add_child(_tally_sub)
	_tally_layout()
	_tally.modulate.a = 0.0
	_tally_sub.modulate.a = 0.0
	var tw := _tally.create_tween().set_parallel(true)
	tw.tween_property(_tally, "modulate:a", 1.0, 0.2)
	tw.tween_property(_tally_sub, "modulate:a", 1.0, 0.2)


func _tally_center() -> Vector2:
	var r := board.get_global_rect()
	var left := r.position.x + board.margins.x
	var right := r.end.x - board.margins.z
	return Vector2((left + right) * 0.5, r.position.y + board.margins.y + 46.0)


func _tally_layout() -> void:
	if _tally == null:
		return
	_tally.reset_size()
	_tally.pivot_offset = _tally.size * 0.5
	_tally.position = _tally_center() - _tally.size * 0.5
	_tally_sub.reset_size()
	_tally_sub.position = _tally_center() + Vector2(-_tally_sub.size.x * 0.5, _tally.size.y * 0.5 - 6.0)


func _tally_set(v: int, extra: String = "") -> void:
	if _tally == null:
		return
	_tally_val = v
	_tally.text = Pulse.big(v) + extra
	# 数越大字越大、越金
	var ratio := float(v) / float(_tally_target)
	_tally.add_theme_font_size_override("font_size", int(clampf(56.0 + 18.0 * log(maxf(1.0, ratio * 10.0)) / log(10.0), 56.0, 96.0)))
	_tally.add_theme_color_override("font_color", Palette.CREAM.lerp(Palette.GOLD.lightened(0.25), clampf(ratio, 0.0, 1.0)))
	_tally_layout()


func _tally_close() -> void:
	if _tally:
		_tally.queue_free()
	if _tally_sub:
		_tally_sub.queue_free()
	_tally = null
	_tally_sub = null


## 末梢收获的档位：0 小、1 中（≥ 目标 5%）、2 大（≥ 目标 25%）。
func _tier(amount: int) -> int:
	var r := float(amount) / float(maxi(1, _tally_target))
	return 2 if r >= 0.25 else (1 if r >= 0.05 else 0)


## 一个末梢收获：数字在地块上方弹出，再飞进「本回合」计数槽；落地时计数跳一下。
func _on_tip_harvested(_cell: Vector2i, amount: int, at: Vector2) -> void:
	if _score_shown < 0 or amount <= 0 or _tally == null:
		return
	var tier := _tier(amount)
	var from := board.global_position + at + Vector2(0, -board.hex_size * 0.9)
	var to := _tally_center()
	var l := Label.new()
	l.text = "+%s" % Pulse.big(amount)
	l.add_theme_font_override("font", Palette.title())
	l.add_theme_font_size_override("font_size", [30, 40, 54][tier])
	l.add_theme_color_override("font_color", [Palette.CREAM, Palette.GOLD.lightened(0.3), Color("#FFE08A")][tier])
	l.add_theme_color_override("font_outline_color", Color(Palette.INK, 0.9))
	l.add_theme_constant_override("outline_size", 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fly_layer.add_child(l)
	l.reset_size()
	l.pivot_offset = l.size * 0.5
	l.position = from - l.size * 0.5
	l.scale = Vector2.ONE * 0.4
	_tally_flying += 1
	var ctrl := from.lerp(to, 0.5) + Vector2(0, -80)
	var big := 1.0 + 0.15 * tier
	var tw := l.create_tween()
	# 先在地块上方弹出（回弹放大），停一拍，再沿弧线飞向计数槽
	tw.tween_property(l, "scale", Vector2.ONE * big, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.12)
	tw.tween_method(func(t: float):
		var u := 1.0 - t
		var p := from * u * u + ctrl * 2.0 * u * t + to * t * t
		l.position = p - l.size * 0.5
		l.scale = Vector2.ONE * lerpf(big, 0.55, t), 0.0, 1.0, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		l.queue_free()
		_tally_flying = maxi(0, _tally_flying - 1)
		_tally_set(_tally_val + amount)
		_punch(_tally, 1.18 + 0.08 * tier)
		if tier == 2:
			Fx.shake(board, 3.0, 0.2))


func _bump_score(amount: int) -> void:
	if _score_shown < 0:
		return
	var was := _score_shown
	_score_shown += amount
	_refresh_score_only()
	_punch(lbl_score, 1.3)
	if was < _score_target and _score_shown >= _score_target:
		_goal_flare()


var _bar_tw: Tween


func _refresh_score_only() -> void:
	var shown := run.score if _score_shown < 0 else _score_shown
	var tgt := run.target() if _score_shown < 0 else _score_target
	lbl_score.text = "%s / %s" % [Pulse.big(shown), Pulse.big(tgt)]
	bar.max_value = tgt
	var v := float(mini(shown, tgt))
	if Game.reduce_motion or absf(v - bar.value) < 0.5:
		bar.value = v
	else:
		# 进度条平滑填充
		if _bar_tw and _bar_tw.is_valid():
			_bar_tw.kill()
		_bar_tw = bar.create_tween()
		_bar_tw.tween_property(bar, "value", v, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 数字/控件的冲击：放大后弹回。
func _punch(c: Control, amount: float = 1.25) -> void:
	if c == null or Game.reduce_motion:
		return
	c.pivot_offset = c.size * 0.5
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * amount, 0.06)
	tw.tween_property(c, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 达标：季节铭牌金光一闪 + 一圈金屑。
func _goal_flare() -> void:
	Game.sfx(&"goal")
	if Game.reduce_motion:
		return
	var tw := stats_box.create_tween()
	tw.tween_property(stats_box, "shadow_color", Palette.GOLD, 0.08)
	tw.tween_property(stats_box, "shadow_color", Color(Palette.INK, 0.45), 0.9)
	_punch(stats_box, 1.04)
	var p := CPUParticles2D.new()
	p.position = lbl_score.global_position + lbl_score.size * 0.5
	p.amount = 36
	p.lifetime = 0.9
	p.one_shot = true
	p.explosiveness = 0.95
	p.spread = 180.0
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 320.0
	p.gravity = Vector2(0, 380)
	p.scale_amount_min = 3.0
	p.scale_amount_max = 6.0
	p.color = Palette.GOLD.lightened(0.2)
	fly_layer.add_child(p)
	p.emitting = true
	var t2 := p.create_tween()
	t2.tween_interval(1.4)
	t2.tween_callback(p.queue_free)


## 牌型的颜色与音高（逐个点亮时用）。
const PATTERN_FX := {
	&"long": [Color("#9CB86A"), 1.0], &"star": [Color("#7FB2D6"), 1.12], &"loop": [Color("#E6B85C"), 1.25],
	&"line": [Color("#B9A6E8"), 1.33], &"sym": [Color("#F0D9A0"), 1.5],
}


## 收尾，分四拍：① 牌型逐个点亮；② 整树倍率重击（基础 × 倍率 = 总数，按数额分档给顿帧 / 推镜 / 闪光）；
## ③ 计数槽整笔飞进季节铭牌、进度条平滑填满，越过目标出「达标」横幅、越过 ×10 / ×100 出「超额」印章；④ 收起。
## 按住空格加速。
func _score_finale(res: Pulse.Result, final: int, target_before: int) -> void:
	var fast := Input.is_key_pressed(KEY_SPACE)
	# ① 牌型
	var k := 0
	for pat in res.patterns:
		if k >= 4:
			break
		var fxp: Array = PATTERN_FX.get(pat.id, [Palette.GOLD, 1.0])
		board.flash_cells(pat.cells, fxp[0], 0.9)
		Game.sfx(&"pattern", fxp[1])
		_float_label(pat.label, _tally_center() + Vector2(0, 92 + 34 * k), fxp[0].lightened(0.2), 26)
		k += 1
		await get_tree().create_timer(0.16 if fast else 0.34).timeout
		if not is_inside_tree():
			return
	# ② 倍率重击
	var gained := final - _score_shown
	if res.total_mult != 1.0 and _tally:
		_tally_sub.text = "基础 × 整树倍率"
		_tally_set(res.raw_total, "  ×" + Pulse.num(res.total_mult))
		_punch(_tally, 1.25)
		Game.sfx(&"slam", 1.2, -4.0)
		await get_tree().create_timer(0.14 if fast else 0.3).timeout
		if not is_inside_tree():
			return
		var tw0 := create_tween()
		tw0.tween_method(func(v: float): _tally_set(int(round(v))), float(res.raw_total), float(gained), 0.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		await tw0.finished
		if not is_inside_tree():
			return
		if _tally_sub:
			_tally_sub.text = "本回合收获"
	elif _tally:
		_tally_set(gained)
	# 数额分档：相对本季目标
	var ratio := float(gained) / float(maxi(1, target_before))
	if ratio >= 1.0:
		Game.sfx(&"boom")
		board.flash_screen(Color("#FFE6A8"), 1.0)
		board.shockwave(Color("#FFD27A"))
		board.punch_camera(0.08)
		Fx.shake(board, 5.0, 0.4)
		_punch(_tally, 1.5)
		await Fx.hitstop(get_tree(), 0.09)
	elif ratio >= 0.3:
		Game.sfx(&"slam")
		board.punch_camera(0.05)
		Fx.shake(board, 3.0, 0.28)
		_punch(_tally, 1.35)
		await Fx.hitstop(get_tree(), 0.06, 0.15)
	else:
		Fx.shake(board, 1.6, 0.18)
		_punch(_tally, 1.2)
	if not is_inside_tree():
		return
	# ③ 整笔飞进季节铭牌
	if _tally and gained > 0:
		await get_tree().create_timer(0.1 if fast else 0.22).timeout
		if not is_inside_tree():
			return
		var from := _tally_center()
		var to := lbl_score.global_position + lbl_score.size * 0.5
		var tl := _tally
		var ts := _tally_sub
		_tally = null
		_tally_sub = null
		if ts:
			ts.queue_free()
		var twf := tl.create_tween()
		twf.tween_method(func(t: float):
			tl.position = from.lerp(to, t) - tl.size * 0.5 + Vector2(0, -120.0 * sin(t * PI))
			tl.scale = Vector2.ONE * lerpf(1.0, 0.4, t), 0.0, 1.0, 0.32 if fast else 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		await twf.finished
		tl.queue_free()
		if not is_inside_tree():
			return
	_tally_close()
	var was := _score_shown
	var tw := create_tween()
	tw.tween_method(func(v: float):
		var prev := _score_shown
		_score_shown = int(round(v))
		_refresh_score_only()
		_check_overkill(prev, _score_shown, target_before), float(_score_shown), float(final), 0.45).set_trans(Tween.TRANS_CUBIC)
	await tw.finished
	if not is_inside_tree():
		return
	_punch(lbl_score, 1.35)
	if was < target_before and final >= target_before:
		_goal_flare()
		await _banner("达 标", Color("#FFE7A0"))
	else:
		await get_tree().create_timer(0.25).timeout
	if not is_inside_tree():
		return
	_score_shown = -1
	_refresh_score_only()


## 分数滚动时越过目标的 10 倍、100 倍、1000 倍：当场盖「超额」印章。
func _check_overkill(prev: int, now: int, target: int) -> void:
	if target <= 0:
		return
	for tier in [1, 2, 3]:
		var line := target * int(pow(10, tier))
		if prev < line and now >= line:
			Game.sfx(&"overkill", 1.0 + 0.1 * tier)
			_stamp_text("超额 ×%d！" % int(pow(10, tier)))
			board.flash_screen(Color("#FFE6A8"), 0.6)


## 横幅：牌桌上一条墨色长条，大字从中间展开（达标、季节开场）。
func _banner(txt: String, col: Color, hold: float = 0.6, sub: String = "") -> void:
	if Game.reduce_motion:
		return
	var bar_c := ColorRect.new()
	bar_c.color = Color(Palette.INK, 0.82)
	bar_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fly_layer.add_child(bar_c)
	var c := _tally_center() + Vector2(0, 200)
	bar_c.size = Vector2(1200, 132 if sub != "" else 120)
	bar_c.position = c - bar_c.size * 0.5
	bar_c.pivot_offset = bar_c.size * 0.5
	bar_c.scale = Vector2(0.0, 1.0)
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", Palette.title_for(txt))
	l.add_theme_font_size_override("font_size", 76)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(Palette.INK, 1.0))
	l.add_theme_constant_override("outline_size", 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fly_layer.add_child(l)
	l.reset_size()
	l.pivot_offset = l.size * 0.5
	l.position = c - l.size * 0.5 + Vector2(0, -12 if sub != "" else 0)
	l.scale = Vector2.ONE * 1.8
	l.modulate.a = 0.0
	var sl: Label = null
	if sub != "":
		sl = Label.new()
		sl.text = sub
		sl.add_theme_font_size_override("font_size", 20)
		sl.add_theme_color_override("font_color", Palette.CREAM)
		sl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fly_layer.add_child(sl)
		sl.reset_size()
		sl.position = c + Vector2(-sl.size.x * 0.5, 34)
		sl.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(bar_c, "scale:x", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.06)
	tw.parallel().tween_property(l, "modulate:a", 1.0, 0.12).set_delay(0.06)
	if sl:
		tw.parallel().tween_property(sl, "modulate:a", 1.0, 0.2).set_delay(0.15)
	tw.tween_interval(hold)
	tw.tween_property(bar_c, "modulate:a", 0.0, 0.25)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.25)
	if sl:
		tw.parallel().tween_property(sl, "modulate:a", 0.0, 0.25)
	await tw.finished
	bar_c.queue_free()
	l.queue_free()
	if sl:
		sl.queue_free()


## 一行浮字：弹出、上飘、淡出（牌型名、放牌的预计增量、共鸣升层）。
func _float_label(txt: String, at: Vector2, col: Color, fs: int = 24, rise: float = 30.0, life: float = 1.0) -> void:
	if Game.reduce_motion:
		return
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", Palette.title_for(txt))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(Palette.INK, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fly_layer.add_child(l)
	l.reset_size()
	l.pivot_offset = l.size * 0.5
	l.position = at - l.size * 0.5
	l.scale = Vector2.ONE * 0.6
	l.modulate.a = 0.0
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 1.0, 0.12)
	tw.tween_property(l, "position:y", l.position.y - rise, life).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(l, "modulate:a", 0.0, life * 0.5).set_delay(life * 0.5)
	tw.tween_callback(l.queue_free)


## 牌桌中央盖一枚大字印章（牌型、倍率）。
func _stamp_text(txt: String) -> void:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_override("font", Palette.title_for(txt))
	l.add_theme_font_size_override("font_size", 64)
	l.add_theme_color_override("font_color", Palette.TERRA)
	l.add_theme_color_override("font_outline_color", Palette.CREAM)
	l.add_theme_constant_override("outline_size", 14)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fly_layer.add_child(l)
	l.reset_size()
	l.pivot_offset = l.size * 0.5
	l.position = board.global_position + board.origin - l.size * 0.5 + Vector2(0, -board.hex_size * 2.0)
	l.rotation = deg_to_rad(-5.0)
	l.scale = Vector2.ONE * 2.4
	l.modulate.a = 0.0
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 1.0, 0.1)
	tw.chain().tween_callback(func():
		Game.sfx(&"place", 0.7)
		Fx.shake(board, 2.0, 0.25))
	tw.chain().tween_interval(0.55)
	tw.chain().tween_property(l, "modulate:a", 0.0, 0.25)
	await tw.finished
	l.queue_free()


## 本次脉动里真正起了作用的器物（只用于表现：让它们在牌桌上跳一下）。
func _active_relics(t: TreeModel, res: Pulse.Result, first_pulse: bool) -> Array:
	var out := []
	for rid in run.relics:
		match rid:
			&"dew":
				if first_pulse:
					out.append(rid)
			&"knife":
				if t.nodes.values().any(func(n): return not n.is_seed() and n.def().is_graft()):
					out.append(rid)
			&"beehive":
				if t.nodes.values().any(func(n): return not n.is_seed() and n.def().aura > 0):
					out.append(rid)
			&"ruler":
				if res.patterns.any(func(p): return p.id == &"long"):
					out.append(rid)
			&"root":
				out.append(rid)
	return out


func _after_action() -> void:
	Game.save()
	if tut:
		tut.update(run)
	_refresh()


func _unhandled_input(e: InputEvent) -> void:
	if modal.visible or not (e is InputEventKey and e.pressed and not e.echo):
		return
	match e.keycode:
		KEY_SPACE, KEY_ENTER:
			if tut and tut.needs_continue() and coach and coach.has_continue():
				_tut_continue()
			else:
				_end_turn()
		KEY_P:
			_toggle_prune()
		KEY_T:
			_toggle_transplant()
		KEY_G:
			_harvest()
		KEY_F:
			if board is Board3D:
				board.reset_view()
		KEY_R:
			_redraw()
		KEY_S:
			_toggle_shed()
		KEY_L:
			_toggle_log()
		KEY_H:
			_toggle_rules()
		KEY_ESCAPE:
			sel = -1
			prune_mode = false
			shed_mode = false
			_cancel_transplant()
			_refresh()
		_:
			var i: int = e.keycode - KEY_1
			if i >= 0 and i < run.hand.size() and run.can_play(i):
				_select(i)
			else:
				return
	get_viewport().set_input_as_handled()


# ---------- 弹窗 ----------

## 右上角依次浮出几条消息（联动谱新条目、解锁），同时写进记录。
var _toast_y := 0.0


func _toast(msgs: Array[String]) -> void:
	var all := Game.notices.duplicate()
	all.append_array(msgs)
	Game.notices.clear()
	for i in all.size():
		run.add_log(all[i])
		var box := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(Palette.INK, 0.88)
		sb.border_color = Palette.GOLD
		sb.set_border_width_all(1)
		sb.content_margin_left = 16
		sb.content_margin_right = 16
		sb.content_margin_top = 8
		sb.content_margin_bottom = 8
		box.add_theme_stylebox_override("panel", sb)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := Label.new()
		l.text = all[i]
		l.add_theme_color_override("font_color", Palette.GOLD.lightened(0.35))
		l.add_theme_font_size_override("font_size", 18)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(460, 0)
		box.add_child(l)
		fly_layer.add_child(box)
		box.reset_size()
		box.position = Vector2(size.x - 520, 130 + _toast_y)
		_toast_y += box.size.y + 8
		box.modulate.a = 0.0
		var tw := box.create_tween()
		tw.tween_interval(0.3 + i * 0.4)
		tw.tween_property(box, "modulate:a", 1.0, 0.25)
		# 字多的提示多停一会
		tw.tween_interval(3.5 + all[i].length() * 0.05)
		tw.tween_callback(func(): _toast_y = 0.0)
		tw.tween_property(box, "modulate:a", 0.0, 0.6)
		tw.tween_callback(box.queue_free)


func _show_phase_modal() -> void:
	match run.phase:
		RunState.Phase.REWARD when tut != null:
			# 春季结束：先分页看规则小结（气泡卡，名词可悬停），看完再弹完成窗
			if tut.summary_done():
				_finish_tutorial_modal()
			else:
				tut.begin_summary()
		RunState.Phase.REWARD when run.legend_reward:
			var btns: Array = []
			for i in run.reward_options.size():
				btns.append({"card": run.reward_options[i], "fn": _choose_reward.bind(i)})
			btns.append({"label": "跳过，得 %d 养分" % Rules.SKIP_REWARD_SAP, "fn": _skip_reward})
			# 传说之选的开场：暗场、金光冲击波、横幅，然后才发牌
			if not Game.reduce_motion:
				board.flash_screen(Color("#FFE6A8"), 0.8)
				board.shockwave(Palette.GOLD.lightened(0.3))
				Game.sfx(&"banner")
				Game.sfx(&"overkill", 0.8)
				await _banner("传 说 之 选", Color("#FFE08A"), 0.7, "神树结出了一枚传说的种子")
				if not is_inside_tree():
					return
			_open_modal("传说之选",
				"度过天灾，神树结出一枚传说的种子。传说牌不一定数值更高，但每张都会改写一条规则。选一张加入牌组，然后进入集市。", btns)
		RunState.Phase.REWARD:
			var btns: Array = []
			for i in run.reward_options.size():
				btns.append({"card": run.reward_options[i], "fn": _choose_reward.bind(i)})
			btns.append({"label": "跳过，得 %d 养分" % Rules.SKIP_REWARD_SAP, "fn": _skip_reward})
			_open_modal("%s达标" % run.season_label(),
				_overkill_line() + "本季累计 %s / %s，另得 %d 养分。选一张牌加入牌组，然后去集市；神树会带着现在的形状进入下一季。" % [Pulse.big(run.score), Pulse.big(run.target()), Rules.SEASON_CLEAR_SAP], btns)
		RunState.Phase.RELIC:
			var btns: Array = []
			for i in run.relic_options.size():
				btns.append({"relic_id": run.relic_options[i], "fn": _choose_relic.bind(i), "relic": true})
			btns.append({"label": "跳过，得 %d 养分" % Rules.SKIP_REWARD_SAP, "fn": _skip_relic})
			_open_modal("度过%s" % Cards.calamity(run.calamity).display_name,
				_overkill_line() + "天灾季累计 %s / %s，得 %d 养分。选一件器物，然后进入集市。" % [Pulse.big(run.score), Pulse.big(run.target()), Rules.CALAMITY_CLEAR_SAP], btns)
		RunState.Phase.MARKET:
			Game.goto(&"market")
		RunState.Phase.EVENT:
			Game.goto(&"event")
		RunState.Phase.LOST:
			_open_modal("这一季没有达标",
				"%s累计 %s，目标 %s，差 %s。神树停止了生长。\n\n为什么输：%s\n\n%s" % [run.season_label(), Pulse.big(run.score), Pulse.big(run.target()),
					Pulse.big(run.target() - run.score), run.loss_reason, _run_summary()],
				[{"control": _result_chart()}, {"label": "重新开始", "fn": func(): Game.new_run(), "primary": true}, {"label": "导出神树版画", "fn": _export_print}, {"label": "主菜单", "fn": func(): Game.goto(&"menu")}])
		RunState.Phase.WON:
			_open_modal("神树成年",
				"三年过去，神树长成了！牌桌上共有 %d 张牌，带着 %d 件器物。\n\n%s" % [run.tree.size() - 1, run.relics.size(), _run_summary()],
				[{"control": _result_chart()}, {"label": "再培育一棵", "fn": func(): Game.new_run(), "primary": true}, {"label": "导出神树版画", "fn": _export_print}, {"label": "主菜单", "fn": func(): Game.goto(&"menu")}])
		_:
			modal.visible = false


func _open_modal(title: String, text: String, btns: Array) -> void:
	modal_title.text = title
	modal_text.text = text
	for ch in modal_btns.get_children():
		ch.queue_free()
	var first: Control = null
	var deal := 0
	for b in btns:
		if b.has("control"):
			modal_btns.add_child(b.control)
			continue
		var el: Button
		if b.has("card"):
			var cv := CardView.make(b.card)
			cv.draggable = false
			cv.desc_h = 112.0
			cv.custom_minimum_size = Vector2(CardView.W, CardView.H + cv.desc_h)
			el = cv
		elif b.has("relic_id"):
			el = _relic_button(b)
		else:
			el = Button.new()
			el.text = b.label
			el.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if b.get("relic", false):
				el.custom_minimum_size = Vector2(230, 110)
				el.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				el.alignment = HORIZONTAL_ALIGNMENT_LEFT
			if b.get("primary", false):
				el.theme_type_variation = &"PrimaryButton"
		el.pressed.connect(b.fn)
		modal_btns.add_child(el)
		# 发牌：依次淡入
		if el is CardView:
			# 发牌：依次从桌面抬起、淡入，带一点回弹
			el.modulate = Color(1, 1, 1, 0)
			el.lift = 1.6
			Fx.prop(el, "modulate:a", 1.0, 0.28, Fx.ease_out, 0.15 + deal * 0.11)
			Fx.prop(el, "lift", 0.0, 0.45, Fx.back_out, 0.15 + deal * 0.11)
			deal += 1
		if first == null:
			first = el
	modal.visible = true
	if not Game.reduce_motion:
		# 弹窗：底色淡入，纸片从下方浮上来
		modal.modulate.a = 0.0
		var box: Control = modal.get_child(0).get_child(0)
		box.pivot_offset = box.size * 0.5
		box.scale = Vector2.ONE * 0.92
		var tw := modal.create_tween()
		tw.set_parallel(true)
		tw.tween_property(modal, "modulate:a", 1.0, 0.22)
		tw.tween_property(box, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if first:
		first.grab_focus.call_deferred()


## 超额提示（季末弹窗开头）。
func _overkill_line() -> String:
	if run.last_overkill <= 0:
		return ""
	return "★ 超额 ×%d！多得 %d 养分。\n" % [int(pow(10, run.last_overkill)), Rules.OVERKILL_SAP * run.last_overkill]


## 本局小结：最高一次脉动、贡献最多的末梢、无牌可打的回合、解锁进度。
func _run_summary() -> String:
	var lines: Array[String] = []
	if not run.best_pulse.is_empty():
		lines.append("最高一次脉动：%s（第%d年%s）" % [Pulse.big(int(run.best_pulse.total)), int(run.best_pulse.y), Rules.season_name(int(run.best_pulse.s))])
	if not run.best_tip.is_empty() and Cards.has(StringName(run.best_tip.type)):
		lines.append("最强末梢：%s，一次收获 %s" % [Cards.get_def(StringName(run.best_tip.type)).display_name, Pulse.big(int(run.best_tip.value))])
	lines.append("走过 %d 季 · 无牌可打的回合 %d 个" % [run.history.size(), run.stuck_total])
	var locked: Array[String] = []
	for f in CardDef.FAMILY_NAMES:
		if not Game.profile.has_family(f):
			locked.append("%s（%s）" % [CardDef.FAMILY_NAMES[f], Game.profile.unlock_hint_family(f)])
	if not locked.is_empty():
		lines.append("下一个解锁：" + locked[0])
	return "\n".join(lines)


## 结算图：每季的得分 / 目标（对数刻度的柱子，达标为绿、未达标为红）。
func _result_chart() -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(15 * 34 + 20, 150)
	var hist := run.history.duplicate()
	c.draw.connect(func():
		var base := 120.0
		c.draw_line(Vector2(0, base), Vector2(c.size.x, base), Color(Palette.INK, 0.4), 1.0)
		var top := 1.0
		for h in hist:
			top = maxf(top, log(maxf(1.0, float(h.score))) / log(10.0))
			top = maxf(top, log(maxf(1.0, float(h.target))) / log(10.0))
		var f := Palette.body()
		for i in hist.size():
			var h: Dictionary = hist[i]
			var x := 10.0 + i * 34.0
			var hs := 90.0 * (log(maxf(1.0, float(h.score))) / log(10.0)) / top
			var ht := 90.0 * (log(maxf(1.0, float(h.target))) / log(10.0)) / top
			var ok := int(h.score) >= int(h.target)
			c.draw_rect(Rect2(x, base - hs, 22, hs), Color(Palette.OLIVE if ok else Palette.TERRA, 0.8))
			c.draw_line(Vector2(x - 3, base - ht), Vector2(x + 25, base - ht), Palette.INK, 2.0)
			c.draw_string(f, Vector2(x, base + 16), Rules.season_name(int(h.s)).substr(0, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Palette.SOFT)
			if int(h.s) == 1:
				c.draw_string(f, Vector2(x, base + 31), "第%d年" % int(h.y), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Palette.SOFT)
		c.draw_string(f, Vector2(0, 12), "每季得分（柱）与目标（横线）", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Palette.SOFT))
	return c


## 器物按钮：左边一幅器物版画，右边名字和说明。
func _relic_button(b: Dictionary) -> Button:
	var rid: StringName = b.relic_id
	var r := Cards.relic(rid)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(258, 118)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_color_override("font_color", Palette.INK)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	row.offset_top = 8
	row.offset_bottom = -8
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(row)
	var art := ArtView.new()
	art.art_id = CardArt.relic_art(rid)
	art.mode = 1
	art.custom_minimum_size = Vector2(76, 76)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(art)
	var col := VBoxContainer.new()
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var n := Label.new()
	n.text = r.display_name
	n.theme_type_variation = &"TitleLabel"
	n.add_theme_font_size_override("font_size", 22)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(n)
	var d := Label.new()
	d.text = r.desc
	d.theme_type_variation = &"SoftLabel"
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(150, 0)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(d)
	return btn


func _choose_reward(i: int) -> void:
	var id: StringName = run.reward_options[i]
	var src: Control = null
	for ch in modal_btns.get_children():
		if ch is CardView and (ch as CardView).card_id == id:
			src = ch
	run.choose_reward(i)
	if src and not Game.reduce_motion:
		# 选中的牌飞进牌库，牌库计数跳一下
		var cv := CardView.make(id)
		cv.draggable = false
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fly_layer.add_child(cv)
		cv.size = Vector2(CardView.W, CardView.H)
		cv.global_position = src.global_position
		cv.pivot_offset = cv.size * 0.5
		modal.visible = false
		Game.sfx(&"reward")
		await _fly(cv, deck_pile.global_position + deck_pile.size * 0.5, 0.5)
		if not is_inside_tree():
			return
		Game.sfx(&"click", 1.4)
		_punch(deck_pile, 1.25)
		await get_tree().create_timer(0.25).timeout
		if not is_inside_tree():
			return
	_after_season()


## 让一个控件沿弧线飞到 to（全局坐标），边飞边缩小，到了就删掉。
func _fly(c: Control, to: Vector2, dur: float) -> void:
	var from := c.global_position + c.size * 0.5
	var ctrl := from.lerp(to, 0.5) + Vector2(0, -180)
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE * 1.12, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(t: float):
		var u := 1.0 - t
		c.global_position = from * u * u + ctrl * 2.0 * u * t + to * t * t - c.size * 0.5
		c.scale = Vector2.ONE * lerpf(1.12, 0.25, t)
		c.rotation = deg_to_rad(-12.0 * t), 0.0, 1.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await tw.finished
	c.queue_free()


func _skip_reward() -> void:
	run.skip_reward()
	_after_season()


func _choose_relic(i: int) -> void:
	if run.relics_full():
		_ask_replace(i)
		return
	var rid: StringName = run.relic_options[i]
	run.choose_relic(i)
	await _relic_gain_fx(rid)
	if not is_inside_tree():
		return
	_after_relic_ui()


## 新器物：版画从弹窗飞进器物栏，落座时闪光。
func _relic_gain_fx(rid: StringName) -> void:
	if Game.reduce_motion or relic_bar == null:
		return
	modal.visible = false
	var art := ArtView.new()
	art.art_id = CardArt.relic_art(rid)
	art.mode = 1
	art.size = Vector2(96, 96)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fly_layer.add_child(art)
	art.global_position = get_viewport_rect().size * 0.5 - art.size * 0.5
	art.pivot_offset = art.size * 0.5
	Game.sfx(&"reward", 0.9)
	relic_bar.set_relics(run.relics)
	await _fly(art, relic_bar.slot_global_center(rid), 0.5)
	if not is_inside_tree():
		return
	Game.sfx(&"win", 1.5)
	relic_bar.flash([rid])
	await get_tree().create_timer(0.35).timeout


## 器物之后：可能还有传说三选一，否则去集市。
func _after_relic_ui() -> void:
	Game.save()
	if run.phase == RunState.Phase.REWARD:
		_show_phase_modal()
	else:
		Game.goto(&"market")


## 器物槽满了：选一件旧器物换下（按出售价返还养分）。
func _ask_replace(i: int) -> void:
	var nr := Cards.relic(run.relic_options[i])
	var btns: Array = []
	for j in run.relics.size():
		var old := Cards.relic(run.relics[j])
		btns.append({"label": "换下%s（+%d 养分）" % [old.display_name, run.relic_sell_price(run.relics[j])], "fn": _replace_relic.bind(i, j)})
	btns.append({"label": "返回", "fn": _show_phase_modal})
	_open_modal("器物槽已满", "要装上%s，需要先换下一件器物。" % nr.display_name, btns)


func _replace_relic(i: int, j: int) -> void:
	if run.choose_relic(i, j):
		_after_relic_ui()


func _skip_relic() -> void:
	run.skip_relic()
	_after_relic_ui()


func _after_season() -> void:
	modal.visible = false
	Game.save()
	Game.goto(&"event" if run.phase == RunState.Phase.EVENT else &"market")


## 把牌桌截成一张“神树版画”，存到 user://prints 并打开文件夹。
func _export_print() -> void:
	modal.visible = false
	flash = {}
	board.flash = {}
	board.queue_redraw()
	hud.visible = false
	hand_view.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	hud.visible = true
	hand_view.visible = true
	var r: Rect2 = get_viewport().get_final_transform() * board.grid_rect()
	var region := Rect2i(r).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var cut := img.get_region(region)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://prints"))
	var path := "user://prints/shentree_%s.png" % Time.get_datetime_string_from_system().replace(":", "").replace("-", "")
	cut.save_png(path)
	modal.visible = true
	modal_text.text += "
版画已保存：" + ProjectSettings.globalize_path(path)
	OS.shell_open(ProjectSettings.globalize_path("user://prints"))


func _to_menu() -> void:
	Game.save()
	Game.goto(&"menu")



# ---------- 新手指导 ----------

func _build_tutorial() -> void:
	# 指导全部放在画面引导层的气泡卡里；侧栏的规则说明收起，给牌桌让出注意力
	rules_panel.visible = false
	coach = CoachMark.new()
	add_child(coach)
	move_child(coach, modal.get_index())
	coach.targets_fn = func() -> Array: return _tut_rects(_tut_target)
	coach.hold_fn = func() -> bool: return board.is_animating() or modal.visible or _tally != null
	coach.continue_pressed.connect(_tut_continue)
	coach.skip_pressed.connect(_skip_tutorial)
	tut_next = coach.continue_button()
	tut.step_changed.connect(_refresh_tutorial)
	_refresh_tutorial()


func _tut_continue() -> void:
	if tut == null or not tut.needs_continue():
		return
	tut.next(run)
	_refresh()
	if tut.summary_done() and run.phase == RunState.Phase.REWARD:
		_finish_tutorial_modal()


## 按当前状态重算这一拍，更新气泡卡、聚光目标和顶部提示栏。
func _refresh_tutorial() -> void:
	if tut == null or coach == null:
		return
	var ui := {"sel": run.hand[sel] if sel >= 0 and sel < run.hand.size() else &"", "prune_mode": prune_mode}
	var bt := tut.beat(run, ui)
	if bt.is_empty():
		_tut_target = ""
		_tut_action = ""
		coach.hide_beat()
		return
	var key := "%d|%d|%s|%s" % [tut.step, tut.summary_page, bt.action, bt.target]
	if key == _tut_beat_key:
		return
	var first := _tut_beat_key == ""
	_tut_beat_key = key
	_tut_target = bt.target
	_tut_action = CoachMark.plain(bt.action)
	var terms := tut.take_new_terms([bt.action, bt.why])
	coach.show_beat(tut.progress_text(), bt.action, bt.why, terms, bt.cont)
	# 指到牌桌上的东西时让它们闪一下
	var cells := _tut_cells(bt.target)
	if not cells.is_empty() and not bt.target == "cells":
		board.flash_cells(cells, Palette.GOLD.lightened(0.3), 1.0)
	if not first:
		Game.sfx(&"click", 0.8)
	_refresh_hint()


## 目标格（牌桌上的目标），非牌桌目标返回空。
func _tut_cells(target: String) -> Array:
	var out: Array = []
	if target == "seed":
		out.append(TreeModel.SEED_KEY)
	elif target == "tips":
		out.append_array(board.pulse.tip_list if board.pulse else [])
	elif target == "ends":
		# 没有芽点的牌（果、藤……）：接上它们，这根枝就封死了
		for n: TreeNode in run.tree.nodes.values():
			if not n.is_seed() and Growth.ports_of(n, run.ctx()).is_empty():
				out.append(n.key)
	elif target == "cells":
		out.append_array(_targets().keys())
	elif target.begins_with("node:"):
		var want := StringName(target.substr(5))
		for n: TreeNode in run.tree.nodes.values():
			if n.type == want:
				out.append(n.key)
	return out


## 目标的全局矩形（聚光层每帧调用）。
func _tut_rects(target: String) -> Array:
	var out: Array = []
	if target == "":
		return out
	if target.begins_with("card:"):
		var want := StringName(target.substr(5))
		for ch in hand_view.cards():
			if ch.card_id == want and not ch.disabled:
				# 手牌是扇形，下半截在屏幕外：只聚光看得见的部分
				out.append(ch.get_global_rect().intersection(get_viewport_rect().grow(-4)))
				break
		return out
	var ctl: Control = null
	match target:
		"end": ctl = b_end
		"prune": ctl = b_prune
		"forecast": ctl = lbl_pulse.get_parent().get_parent()
		"acts": ctl = lbl_acts.get_parent()
		"sap": ctl = lbl_sap.get_parent()
	if ctl:
		out.append(ctl.get_global_rect())
		return out
	if target == "score":
		out.append(lbl_score.get_parent().get_global_rect().merge(bar.get_global_rect()))
		return out
	var xf := board.get_global_transform()
	var hs := board.hex_size
	for c in _tut_cells(target):
		var p: Vector2 = xf * board.center_of(c)
		out.append(Rect2(p - Vector2(hs, hs) * 0.95, Vector2(hs, hs) * 1.9))
	return out


func _finish_tutorial_modal() -> void:
	if coach:
		coach.hide_beat()
	# 规则已经在前面的小结里分页讲过，这里只收尾
	_open_modal("新手指导完成",
		"你已经学会了神树的全部基本操作。三年之后，神树成年。\n忘了规则可以按 H 查看，名词解释在图鉴的「规则与名词」里。",
		[{"label": "开始新的一局", "fn": _tutorial_to_new_run, "primary": true},
		 {"label": "返回主菜单", "fn": _skip_tutorial}])


func _tutorial_to_new_run() -> void:
	Game.finish_tutorial()
	Game.new_run()


func _skip_tutorial() -> void:
	Game.finish_tutorial()
	Game.goto(&"menu")



# ---------- 脉动结算单 ----------

func _build_sheet() -> void:
	for ch in sheet_box.get_children():
		ch.queue_free()
	var res := last_sheet
	if res == null:
		return
	if tut:
		return
	sheet_panel.visible = true
	var head := Button.new()
	head.flat = true
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.text = "%s 本回合脉动结算：+%s" % ["▼" if sheet_open else "▲", Pulse.big(res.total)]
	head.tooltip_text = "点击收起/展开"
	head.add_theme_color_override("font_color", Palette.OCHRE.darkened(0.2))
	head.pressed.connect(_toggle_sheet)
	sheet_box.add_child(head)
	if not sheet_open:
		return
	var tips := res.tip_list.duplicate()
	tips.sort_custom(func(a, b): return res.contrib[a] > res.contrib[b])
	const MAX_ROWS := 6
	var hidden: int = maxi(0, tips.size() - MAX_ROWS)
	tips = tips.slice(0, MAX_ROWS)
	for k in tips:
		var n := last_sheet_tree.at(k)
		var tt: Array = res.tip_trace.get(k, [])
		var extra: Array[String] = []
		for st in tt.slice(1):
			extra.append("%s %s" % [st.label, st.op])
		var b := Button.new()
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 16)
		if extra.is_empty():
			b.text = "· %s：%s" % [_nm(n), Pulse.big(res.contrib[k])]
		else:
			b.text = "· %s：%s，%s = %s" % [_nm(n), Pulse.big(res.out[k]), "，".join(extra), Pulse.big(res.contrib[k])]
		b.tooltip_text = "点击在牌桌上找到它"
		b.pressed.connect(board.blink.bind(k))
		sheet_box.add_child(b)
	if hidden > 0:
		var more := Label.new()
		more.theme_type_variation = &"SoftLabel"
		more.text = "　……另有 %d 个末梢" % hidden
		sheet_box.add_child(more)
	for st in res.total_trace:
		var l := Label.new()
		l.text = "· %s：%s" % [st.label, st.op]
		l.add_theme_color_override("font_color", Palette.OCHRE)
		sheet_box.add_child(l)
	var foot := Label.new()
	foot.theme_type_variation = &"SoftLabel"
	var left := run.target() - run.score
	if run.phase == RunState.Phase.PLAY:
		foot.text = "本季累计 %s / %s，%s" % [Pulse.big(run.score), Pulse.big(run.target()), ("还差 %s" % Pulse.big(left)) if left > 0 else "已达标"]
	else:
		foot.text = "本季累计 %s / %s" % [Pulse.big(run.score), Pulse.big(run.target())]
	sheet_box.add_child(foot)


func _toggle_sheet() -> void:
	sheet_open = not sheet_open
	_build_sheet()
