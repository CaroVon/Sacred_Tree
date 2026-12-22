extends SceneTree
## 开发工具：自动走完新手指导，检查每一步的限制是否生效，并在关键步骤截图。
## 只做检查可以加 --headless 且不给目录；要截图就不能加 --headless，目录用绝对路径：
## SHENTREE_SAVE_DIR=<临时目录> godot --path game -s tools/tutorial_smoke.gd -- <绝对路径目录>

var game
var shots := ""
var problems: Array[String] = []


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	shots = a[0] if a.size() > 0 else ""
	_go.call_deferred()


func _wait(n := 4) -> void:
	for i in n:
		await process_frame


func _shot(name: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	var path := shots.path_join(name + ".png")
	if root.get_texture().get_image().save_png(path) != OK:
		problems.append("截图没存上：" + path)


## 每一拍：有气泡卡；指定了目标的，聚光矩形非空且在屏幕内。
func _check_beat(sc, tut: Tutorial, n: int) -> void:
	var bt: Dictionary = tut.beat(sc.run, {"sel": sc.run.hand[sc.sel] if sc.sel >= 0 else &"", "prune_mode": sc.prune_mode})
	if bt.is_empty():
		return
	_expect(sc.coach.visible, "第 %d 拍聚光层没有显示（%s）" % [n, bt.action])
	if bt.target == "":
		return
	var rects: Array = sc.coach.current_rects()
	_expect(not rects.is_empty(), "第 %d 拍目标 %s 找不到（%s）" % [n, bt.target, bt.action])
	var vp: Rect2 = sc.get_viewport_rect()
	for r: Rect2 in rects:
		_expect(vp.encloses(r.grow(-2)), "第 %d 拍目标 %s 超出屏幕 %s" % [n, bt.target, r])
	print("beat %02d  step %d  %-8s %s" % [n, tut.step + 1, bt.target, bt.action])


func _expect(cond: bool, msg: String) -> void:
	if not cond:
		problems.append(msg)


func _go() -> void:
	if shots != "":
		var bad := _prepare_out_dir(shots)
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
	# 开发工具静音（不在玩家的音箱里放音乐）
	game.music_volume = 0.0
	game.ambience_volume = 0.0
	game.apply_volumes()
	game.reduce_motion = true
	var save_before: bool = FileAccess.file_exists(game.SAVE_PATH)
	var save_text: String = FileAccess.get_file_as_string(game.SAVE_PATH) if save_before else ""
	game.start_tutorial()
	await _wait(6)
	var sc = current_scene
	var tut: Tutorial = game.tutorial
	var run: RunState = game.run

	if sc.coach == null:
		print("PROBLEM: 聚光层没有创建（脚本编译失败？）")
		quit(1)
		return
	# 第一步是说明：此时不能结束回合
	sc._end_turn()
	_expect(run.turn == 1, "说明步骤里不应能结束回合")
	var guard := 0
	var beat_no := 0
	var titles := {}
	while run.phase == RunState.Phase.PLAY and guard < 120:
		guard += 1
		await _wait(8)
		# 脉动演出期间聚光层隐藏，等它结束
		var g2 := 0
		while sc.board.is_animating() and g2 < 600:
			await process_frame
			g2 += 1
		await _wait(4)
		beat_no += 1
		_check_beat(sc, tut, beat_no)
		await _shot("beat_%02d" % beat_no)
		var st := tut.current()
		titles[st.title] = true
		if tut.needs_continue():
			if tut.is_free():
				sc._tut_continue()
				sc._end_turn()
			else:
				_expect(sc.coach.has_continue(), "第 %d 拍应显示「继续」按钮" % beat_no)
				sc.tut_next.pressed.emit()
		elif st.has("cards"):
			var want: StringName = st.cards[0]
			# 不允许的牌应当被禁用
			for i in run.hand.size():
				if run.hand[i] != want:
					_expect(sc._targets_of(i).is_empty(), "第 %d 步不应允许 %s" % [tut.step + 1, run.hand[i]])
			var i := run.hand.find(want)
			_expect(i >= 0, "第 %d 步手里没有 %s" % [tut.step + 1, want])
			if i < 0:
				break
			sc._select(i)
			await _wait(6)
			beat_no += 1
			_check_beat(sc, tut, beat_no)
			await _shot("beat_%02d" % beat_no)
			var tg: Dictionary = sc._targets()
			_expect(not tg.is_empty(), "第 %d 步 %s 没有可放的位置" % [tut.step + 1, want])
			if tg.is_empty():
				break
			sc._on_cell_clicked(tg.keys()[0])
		elif st.has("prune"):
			sc._toggle_prune()
			await _wait(6)
			beat_no += 1
			_check_beat(sc, tut, beat_no)
			await _shot("beat_%02d" % beat_no)
			# 剪树心旁的茎不应被允许
			for n: TreeNode in run.tree.nodes.values():
				if n.type == &"stem":
					sc._on_cell_clicked(n.key)
					break
			_expect(run.sap == 0, "修剪步骤只应允许剪枯枝")
			for n: TreeNode in run.tree.nodes.values():
				if n.type == st.prune:
					sc._on_cell_clicked(n.key)
					break
		else:
			sc._end_turn()
	await _wait(6)
	_expect(titles.has("树长满了"), "没有走到「树长满了」这一拍")
	# 春季结束：分页规则小结（气泡卡），每页不超过 3 条，名词都有悬停词条
	var pages := 0
	var g3 := 0
	while tut.in_summary() and g3 < 10:
		g3 += 1
		await _wait(8)
		beat_no += 1
		_check_beat(sc, tut, beat_no)
		await _shot("beat_%02d" % beat_no)
		var bt: Dictionary = tut.beat(run, {})
		_expect(bt.why.split("\n").size() <= 3, "小结「%s」超过 3 条" % bt.action)
		for w in Tutorial.new().take_new_terms([bt.action, bt.why]):
			_expect(Glossary.SHORT.has(w), "小结里的名词「%s」没有词条" % w)
		_expect(sc.coach.has_continue(), "小结第 %d 页应显示「继续」按钮" % (pages + 1))
		print("summary %d  %s" % [pages + 1, bt.action])
		pages += 1
		sc.tut_next.pressed.emit()
	_expect(pages == Tutorial.summary_pages().size(), "规则小结应有 %d 页，实际 %d" % [Tutorial.summary_pages().size(), pages])
	await _wait(6)
	await _shot("beat_end")
	_expect(run.phase == RunState.Phase.REWARD, "指导结束时应在春季末")
	_expect(sc.modal.visible and sc.modal_title.text == "新手指导完成", "应显示指导完成弹窗")
	var save_after: bool = FileAccess.file_exists(game.SAVE_PATH)
	_expect(save_after == save_before and (not save_after or FileAccess.get_file_as_string(game.SAVE_PATH) == save_text), "指导不应改动存档")
	print("tutorial steps reached: %d/%d, season score %d, sap %d" % [tut.step + 1, tut.steps.size(), run.score, run.sap])
	if problems.is_empty():
		print("TUTORIAL OK")
	else:
		for p in problems:
			print("PROBLEM: ", p)
	quit()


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
