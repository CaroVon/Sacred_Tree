class_name LandLegend
extends HFlowContainer
## 地块图例：一行色块加名字，悬停看效果。数据来自 Land.NAMES / LOOKS / desc_of。


## 地块的代表色：贴图缺失时的底色，也是新地块借沃土贴图时的染色（同 Board3D）。
static func color_of(t: int) -> Color:
	match t:
		Land.Type.FERTILE: return Palette.OLIVE
		Land.Type.ROCK: return Palette.STONE
		Land.Type.SPRING: return Palette.WATER
		Land.Type.ORE: return Palette.STEEL
		Land.Type.LAVA: return Palette.EMBER
		Land.Type.STARWELL: return Palette.ASTRAL
		Land.Type.GOLDSAND: return Palette.COIN
	return Palette.CELL


## 贴图与染色，规则同 Board3D 画地块：新地块有专属贴图就用，没有就借沃土贴图染色。返回 [art, tint]。
static func _art_of(t: int) -> Array:
	var art := &"land_fertile"
	var tint := Color.WHITE
	match t:
		Land.Type.ROCK: art = &"land_rock"
		Land.Type.SPRING: art = &"land_spring"
		Land.Type.ORE, Land.Type.LAVA, Land.Type.STARWELL, Land.Type.GOLDSAND:
			tint = color_of(t)
	var own: StringName = Land.ART.get(t, &"")
	if own != &"" and CardArt.has(own):
		art = own
		tint = Color.WHITE
	return [art, tint]


## 悬停说明：名字 · 外观，下一行写效果。
static func tip_of(t: int) -> String:
	var d := Land.desc_of(t)
	return "%s · %s\n%s" % [Land.NAMES[t], Land.LOOKS[t], d if d != "" else "没有额外效果"]


func _init() -> void:
	add_theme_constant_override("h_separation", 16)
	add_theme_constant_override("v_separation", 6)
	var head := Label.new()
	head.text = "地块"
	head.theme_type_variation = &"SoftLabel"
	head.tooltip_text = "悬停色块看每种地块的效果"
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(head)
	for t in range(1, Land.NAMES.size()):
		add_child(_chip(t))


func _chip(t: int) -> Control:
	var chip := HBoxContainer.new()
	chip.name = "Land%d" % t
	chip.add_theme_constant_override("separation", 6)
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.tooltip_text = tip_of(t)
	var sw := Panel.new()
	sw.custom_minimum_size = Vector2(22, 22)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw.mouse_filter = Control.MOUSE_FILTER_PASS
	sw.clip_contents = true
	var sb := StyleBoxFlat.new()
	sb.bg_color = color_of(t)
	sb.border_color = Color(Palette.INK, 0.62)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sw.add_theme_stylebox_override("panel", sb)
	# 有贴图时取贴图中间一块，和牌桌上看到的地块一致
	var look := _art_of(t)
	var tex := CardArt.texture(look[0])
	if tex != null and tex.get_size().x > 0.0:
		var ts := tex.get_size()
		var side: float = minf(ts.x, ts.y) * 0.35
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2((ts - Vector2(side, side)) * 0.5, Vector2(side, side))
		var tr := TextureRect.new()
		tr.texture = at
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.modulate = look[1]
		tr.mouse_filter = Control.MOUSE_FILTER_PASS
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.offset_left = 1
		tr.offset_top = 1
		tr.offset_right = -1
		tr.offset_bottom = -1
		sw.add_child(tr)
	chip.add_child(sw)
	var l := Label.new()
	l.text = Land.NAMES[t]
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	chip.add_child(l)
	return chip
