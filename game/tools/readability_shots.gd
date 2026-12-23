extends SceneTree
## 开发工具：批量截取可读性相关界面。需要窗口（不要加 --headless），目录用绝对路径：
## SHENTREE_SAVE_DIR=<临时目录> godot --path game -s tools/readability_shots.gd -- <绝对路径目录>

var game
var out := ""
var _backup := ""
var _failed := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0] if a.size() > 0 else "user://"
	_go.call_deferred()


func _wait_ms(ms: int) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := out.path_join(name + ".png")
	if root.get_texture().get_image().save_png(path) != OK:
		_failed += 1
		print("SHOT FAILED ", path)
		return
	print("shot ", path)


func _go() -> void:
	var bad := _prepare_out_dir(out)
	if bad != "":
		print("ERROR: ", bad)
		quit(1)
		return
	root.content_scale_size = Vector2i(1920, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	game = root.get_node("Game")
	# 开发工具不碰玩家的收藏与解锁：用只在内存里的 profile
	game.profile = Profile.load_from("")
	game.volume = 0.0
	game.music_volume = 0.0
	game.ambience_volume = 0.0
	game.apply_volumes()
	# 截图过程会触发自动存档，先备份玩家的存档，结束后还原
	_backup = FileAccess.get_file_as_string(game.SAVE_PATH) if FileAccess.file_exists(game.SAVE_PATH) else ""

	# 图鉴
	game.open_codex(&"menu")
	await _wait_ms(1400)
	var cx = current_scene
	for id in [&"fork", &"vine", &"flower"]:
		cx._select_card(id)
		await _wait_ms(900)
		await _shot("codex_" + id)
	cx._select_card(&"fruit")
	cx.age = 2
	cx._render_card_demo()
	await _wait_ms(300)
	var fruit_cell := Vector2i(2, -2)
	cx.board._set_hover(fruit_cell)
	await _wait_ms(900)
	await _shot("codex_fruit_hover")
	cx._show_terms()
	cx._select_term(1)
	await _wait_ms(400)
	await _shot("codex_terms_buds")

	# 对局：先自动长几回合
	game.run = RunState.create(33)
	var bot := Bot.make(Bot.Policy.GREEDY)
	for i in 2:
		bot.play_turn(game.run)
		game.run.end_turn()
	game.goto(&"season")
	await _wait_ms(1400)
	var sc = current_scene
	var run: RunState = game.run
	# 悬停某个末梢：路径流动 + 计算链
	var tip: Vector2i = run.preview().tip_list[-1]
	sc.board._set_hover(tip)
	await _wait_ms(1300)
	await _shot("season_hover_flow")
	sc.board._set_hover(Vector2i(9999, 9999))
	# 选牌 + 悬停目标格：预览与增减
	for i in run.hand.size():
		if not sc._targets_of(i).is_empty():
			sc._select(i)
			break
	await _wait_ms(200)
	if sc.sel >= 0:
		var tg: Dictionary = sc._targets()
		sc.board._set_hover(tg.keys()[0])
		await _wait_ms(300)
		await _shot("season_place_preview")
		# 悬停一个不能放的格子
		sc.board._set_hover(Vector2i(-3, 3))
		await _wait_ms(300)
		await _shot("season_why_not")
	sc.board._set_hover(Vector2i(9999, 9999))
	if sc.sel >= 0:
		sc._select(sc.sel)
	# 悬停靠近树心的一张牌：信息卡不能盖住光标所在格
	var near: Vector2i = run.tree.at(TreeModel.SEED_KEY).children[0]
	sc.board._set_hover(near)
	await _wait_ms(900)
	await _shot("season_hover_center")
	# 再悬停另一侧的末梢，看信息卡换边
	var far: Vector2i = run.preview().tip_list[0]
	for t in run.preview().tip_list:
		if sc.board.center_of(t).x > sc.board.center_of(far).x:
			far = t
	sc.board._set_hover(far)
	await _wait_ms(900)
	await _shot("season_hover_right")
	sc.board._set_hover(Vector2i(9999, 9999))
	game.reduce_motion = true
	sc._end_turn()
	await _wait_ms(400)
	await _shot("season_sheet")

	# 警告档提示条：手牌全打不出去
	var stuck := RunState.create(5)
	stuck.tree.land.clear()
	for d in Growth.SEED_PORTS:
		var tg := Growth.Target.new()
		tg.parents.assign([Vector2i.ZERO])
		tg.facing = d
		Growth.place(stuck.tree, &"fruit", Hex.DIRS[d], tg)
	stuck.hand.assign([&"stem", &"fork"])
	stuck.hand_fresh.assign([false, false])
	game.run = stuck
	game.goto(&"season")
	await _wait_ms(1400)
	await _shot("season_hint_stuck")

	# 集市：长描述的牌 + 提示条
	var mk := RunState.create(33)
	mk.call("_open_market")
	mk.market_cards.assign([&"star_chart", &"star_retro", &"mirror_myriad", &"forge_phoenix", &"seal_box"])
	mk.sap = 999
	game.run = mk
	game.goto(&"market")
	await _wait_ms(1600)
	await _shot("market")

	# 主菜单（左下说明）
	game.reduce_motion = true
	game.goto(&"menu")
	await _wait_ms(1600)
	await _shot("menu")
	_restore_save()
	quit(1 if _failed > 0 else 0)


func _restore_save() -> void:
	if _backup == "":
		game.clear_save()
	else:
		var f := FileAccess.open(game.SAVE_PATH, FileAccess.WRITE)
		f.store_string(_backup)


## 截图目录检查：返回错误说明，空串表示可以截。
## 历史坑（2026-12-22 轮）：① 加了 --headless 时 frame_post_draw 永远不来，脚本卡死、一张图都没有；
## ② Godot 的 --path game 会把工作目录切到 game/，传相对路径会存到 game/<相对路径>，目录不存在就静默失败。
func _prepare_out_dir(d: String) -> String:
	if DisplayServer.get_name() == "headless":
		return "截图需要窗口渲染：去掉 --headless 再跑"
	if not (d.begins_with("user://") or d.begins_with("res://") or d.is_absolute_path()):
		return "截图目录请用绝对路径（--path game 会把工作目录切到 game/，相对路径「%s」存不进去）" % d
	var err := DirAccess.make_dir_recursive_absolute(d)
	if err != OK:
		return "建不了截图目录「%s」（错误 %d）" % [d, err]
	return ""
