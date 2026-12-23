extends SceneTree
## 开发工具：自动打开某个场景、可选执行几步贪心操作，然后截图退出。
## godot --path game -s tools/shot.gd -- <scene> <out.png> [greedy_turns] [seed]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var scene: String = args[0] if args.size() > 0 else "season"
	var out: String = args[1] if args.size() > 1 else "user://shot.png"
	var turns: int = int(args[2]) if args.size() > 2 else 0
	var run_seed: int = int(args[3]) if args.size() > 3 else 5
	_run.call_deferred(scene, out, turns, run_seed)


func _run(scene: String, out: String, turns: int, run_seed: int) -> void:
	var game = root.get_node("Game")
	# 开发工具不碰玩家的收藏与解锁：用只在内存里的 profile
	game.profile = Profile.load_from("")
	# 开发工具静音（不在玩家的音箱里放音乐）
	game.music_volume = 0.0
	game.ambience_volume = 0.0
	game.apply_volumes()
	game.run = RunState.create(run_seed)
	root.content_scale_size = Vector2i(1920, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	# demo：发一手新流派的牌，看共鸣面板与新牌牌面
	if OS.get_cmdline_user_args().has("demo"):
		var r: RunState = game.run
		r.hand.clear()
		r.hand_fresh.clear()
		for id in [&"gear_cog", &"gear_link", &"gear_cog", &"forge_furnace", &"forge_coal", &"gear_core", &"forge_ember"]:
			r.hand.append(id)
			r.hand_fresh.append(false)
		r.heat = 6
	for t in turns:
		_greedy(game.run)
		game.run.end_turn()
		if OS.get_cmdline_user_args().has("demo"):
			var r2: RunState = game.run
			r2.hand.clear()
			r2.hand_fresh.clear()
			for id in [&"gear_cog", &"gear_link", &"gear_hub", &"forge_furnace", &"gear_escape", &"gear_core", &"forge_bellows"]:
				r2.hand.append(id)
				r2.hand_fresh.append(false)
	# bignum：第 3 年冬季、累计 3.27e8，看科学计数法显示
	if OS.get_cmdline_user_args().has("bignum"):
		game.run.year = 3
		game.run.season = 4
		game.run.score = 327000000
	for x in OS.get_cmdline_user_args():
		if x.begins_with("season="):
			game.run.season = int(x.substr(7))
		if x.begins_with("calamity="):
			game.run.season = 5
			game.run.calamity = StringName(x.substr(9))
	if scene == "event":
		game.run.phase = RunState.Phase.EVENT
		game.run.event_id = &"wanderer"
		game.run.sap = 12
	if scene == "market":
		game.run.sap = 30
		game.run.relics.append(&"dew")
		game.run._open_market()
	# sap=N：截图前改成 N 养分（集市里看买得起 / 买不起两种价签）
	for x in OS.get_cmdline_user_args():
		if x.begins_with("sap="):
			game.run.sap = int(x.substr(4))
	var path: String = game.SCENES[StringName(scene)]
	change_scene_to_file(path)
	for i in 20:
		await process_frame
	if OS.get_cmdline_user_args().has("pulse") and current_scene.has_method("_end_turn"):
		current_scene._end_turn()
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 520:
			await process_frame
	elif OS.get_cmdline_user_args().has("prune") and current_scene.has_method("_toggle_prune"):
		# prune：进入修剪模式（看小标签与推荐描边）；再加 hover 把鼠标停在推荐格上（看悬停提示）
		current_scene._toggle_prune()
		var pb = current_scene.board
		if pb.prune_best != pb.NO_CELL and OS.get_cmdline_user_args().has("hover"):
			pb.hover = pb.prune_best
			current_scene._on_cell_hovered(pb.prune_best)
	elif current_scene.has_method("_select") and game.run.hand.size() > 0 and game.run.can_play(0):
		current_scene._select(0)
	if OS.get_cmdline_user_args().has("starter") and current_scene.has_method("_pick_starter"):
		current_scene._pick_starter()
	var bd = current_scene.get("board")
	if OS.get_cmdline_user_args().has("zoom") and bd != null and bd.has_method("zoom_at"):
		bd.zoom_at(bd.center_of(Vector2i.ZERO), 2.0)
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 1500:
		await process_frame
	if OS.get_cmdline_user_args().has("fps"):
		print("FPS ", Engine.get_frames_per_second())
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("saved ", out, " ", img.get_size(), " visible=", root.get_visible_rect().size, " scene=", current_scene.size)
	quit()


func _greedy(s: RunState) -> void:
	while s.plays > 0:
		var best := -1
		var bi := -1
		var bk := Vector2i.ZERO
		for i in s.hand.size():
			for k in s.targets_for_hand(i):
				var v := s.preview_place(i, k)
				if v > best:
					best = v
					bi = i
					bk = k
		if bi < 0:
			return
		s.place(bi, bk)
