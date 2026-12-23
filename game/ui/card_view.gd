class_name CardView
extends Button
## 一张手牌（或奖励牌）。自绘，支持点选和拖拽到棋盘。
##
## 版式（参考图那一套）：
##   上部  —— 一整幅印刷图版（占满卡片宽度，3:4 竖版）
##   下部  —— 石板色的题名带：牌名 + 分类铭牌 + 数值
## 卡片四周一道细双线框，像拓印出来的卡片。
##
## 整张卡按宽度等比缩放：手牌用小号，集市/图鉴/弹窗用大号。

signal drag_started(index: int)

## 紧凑版（图鉴列表用）：只画图版和牌名。
@export var compact: bool = false:
	set(v):
		compact = v
		queue_redraw()

var card_id: StringName
var index: int = -1
var selected: bool = false:
	set(v):
		selected = v
		queue_redraw()
var note: String = "":
	set(v):
		note = v
		queue_redraw()
## 提示是不是「错误」提示（红字）还是普通说明（橄榄字）。
var note_alert: bool = false:
	set(v):
		note_alert = v
		queue_redraw()
## 集市价签：>= 0 时在牌下画一枚独立价签（PriceTag 样式），代替 note。
var price: int = -1:
	set(v):
		price = v
		queue_redraw()
## 买得起吗。买不起时只把价签变成土红灰化，牌面不调淡（disabled 仍挡住点击）。
var price_ok: bool = true:
	set(v):
		price_ok = v
		queue_redraw()
## 效果说明可用的字号档（从大到小）。集市地方宽裕，用更大的几档。
var desc_sizes: Array = DESC_FS:
	set(v):
		desc_sizes = v
		queue_redraw()
var draggable: bool = true
## 手牌收起时在牌顶写名字（0..1 透明度），否则名字会被屏幕底边挡住。
var name_on_top: float = 0.0:
	set(v):
		if absf(v - name_on_top) > 0.01:
			name_on_top = v
			queue_redraw()
## 牌顶名字条右侧被邻牌压住的宽度（本控件坐标）；名字在剩下的区域里居中。
var name_inset_right: float = 0.0:
	set(v):
		if absf(v - name_inset_right) > 0.5:
			name_inset_right = v
			queue_redraw()
## 牌下方留多高写效果说明（0 = 不写，只在悬停提示里看）。
var desc_h: float = 0.0:
	set(v):
		desc_h = v
		queue_redraw()
## 牌背朝上（抽牌翻面动画的前半段）。
var show_back: bool = false:
	set(v):
		if v != show_back:
			show_back = v
			queue_redraw()
## 抬起的动画进度 0..1（由 fx 补间驱动）。
var lift: float = 0.0:
	set(v):
		lift = v
		queue_redraw()
## 落牌时的压印动画进度 0..1。
var stamp_t: float = 0.0:
	set(v):
		stamp_t = v
		queue_redraw()

## 伪 3D 倾斜（悬停跟随鼠标、静止时轻摆）。
var _tilt: Vector2 = Vector2.ZERO
var _tilt_clock: float = 0.0
static var _tilt_shader: Shader

## 卡片的基准尺寸；实际大小按宽度等比缩放。
const W := 200.0
const H := 340.0
const ART_ASPECT := 1.3333    # 图版高 / 宽（3:4 竖版）
const BAND_MIN := 62.0        # 题名带最小高度（会随卡宽缩放）


static func make(id: StringName, idx: int = -1) -> CardView:
	var c := CardView.new()
	c.card_id = id
	c.index = idx
	return c


func _init() -> void:
	flat = true
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(W, H)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)


func _ready() -> void:
	var def := Cards.get_def(card_id)
	if def:
		tooltip_text = "%s（%s）\n%s" % [def.display_name, def.tag_line(), def.desc]
	if not compact:
		_enable_tilt(def)


func _enable_tilt(def: CardDef) -> void:
	if _tilt_shader == null:
		_tilt_shader = load("res://ui/card_tilt.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _tilt_shader
	# 金色系的牌（金果、心材、嫁接藤）带鎏金反光
	var foil := def != null and (def.id == &"gold" or def.id == &"heartwood" or def.color_key == &"gold")
	m.set_shader_parameter("foil", 1.0 if foil else 0.0)
	m.set_shader_parameter("time_offset", randf() * 10.0)
	material = m
	_tilt_clock = randf() * 10.0
	set_process(true)


func _process(dt: float) -> void:
	var m := material as ShaderMaterial
	if m == null:
		return
	_tilt_clock += dt
	var target := Vector2.ZERO
	var sheen := 0.25
	if not Game.reduce_motion:
		if is_hovered() and not show_back:
			var rel := ((get_local_mouse_position() - size * 0.5) / (size * 0.5)).clamp(Vector2(-1, -1), Vector2(1, 1))
			target = Vector2(-rel.x * 0.30, -rel.y * 0.24)
			sheen = 1.0
		else:
			target = Vector2(sin(_tilt_clock * 1.1) * 0.05, cos(_tilt_clock * 0.83) * 0.04)
	_tilt = _tilt.lerp(target, 1.0 - exp(-dt * 10.0))
	m.set_shader_parameter("card_size", size)
	m.set_shader_parameter("tilt", _tilt)
	m.set_shader_parameter("sheen", sheen)


# ---------- 绘制 ----------

func _draw() -> void:
	var def := Cards.get_def(card_id)
	if def == null:
		return
	var accent := Palette.card_color(def.color_key)
	if show_back:
		CardBack.draw(self, Rect2(Vector2.ZERO, size))
		return
	if compact:
		_draw_compact(def, accent)
		return
	# 牌下方的效果说明（奖励、集市这些要做决定的地方用）
	var csize := Vector2(size.x, size.y - desc_h)
	# 等比缩放系数
	var k: float = csize.x / W
	var price_fs := maxi(PriceTag.MIN_FS, int(round(24.0 * k)))
	var price_mode := price >= 0
	if desc_h > 0.0:
		var drect := Rect2(0, csize.y + 6.0, size.x, desc_h - 6.0)
		if price_mode:
			# 价签单独占说明栏顶部一行，居中
			var tsz := PriceTag.tag_size(price, price_fs)
			PriceTag.draw_tag(self, Vector2((size.x - tsz.x) * 0.5, drect.position.y + 2.0), price, price_ok, price_fs)
			var used := tsz.y + 8.0
			drect = Rect2(drect.position.x, drect.position.y + used, drect.size.x, drect.size.y - used)
		_draw_desc(def, drect)
	# 图版尽量按 3:4 竖版填满宽度，题名带留够空间
	var art_h: float = minf(csize.x * ART_ASPECT, csize.y - BAND_MIN * k)
	var band: float = csize.y - art_h

	var hover_t: float = 1.0 if is_hovered() and not disabled else 0.0
	var sel_t: float = 1.0 if selected else 0.0
	var up := maxf(hover_t * 0.5, sel_t)
	var lf := lift
	var y := -up * 6.0 * k - lf * 20.0 * k
	var tilt := deg_to_rad(-1.4 * sel_t - 1.8 * hover_t)
	var sx := 1.0
	var sy := 1.0
	if stamp_t > 0.0:
		var st := sin(stamp_t * PI)
		sx = 1.0 + 0.09 * st
		sy = 1.0 - 0.11 * st

	draw_set_transform(Vector2(csize.x * 0.5, y), tilt, Vector2(sx, sy))
	var o := Vector2(-csize.x * 0.5, -y)
	var r := Rect2(o, csize)

	# 卡片底：奶油石板
	draw_rect(r, Palette.SHEET)

	# ---------- 上部：印刷图版 ----------
	var art_rect := Rect2(o.x, o.y, csize.x, art_h)
	CardArt.draw_plate(self, def.art_id(), art_rect)
	# 图版与题名带之间的细金线
	draw_line(Vector2(o.x, art_rect.position.y + art_rect.size.y),
		Vector2(o.x + csize.x, art_rect.position.y + art_rect.size.y), Palette.GOLD, maxf(1.0, 1.5 * k))

	# ---------- 下部：题名带 ----------
	var band_rect := Rect2(o.x, art_rect.position.y + art_rect.size.y, csize.x, csize.y - art_h)
	draw_rect(band_rect, Palette.SHEET)
	PrintStyle.halftone(self, band_rect.grow(-2.0 * k), Color(Palette.INK, 0.035), 6.0 * k, 1.0 * k, 45.0)

	var title := Palette.title_for(def.display_name)
	var name_fs := int(round(24.0 * k))
	var tsz := title.get_string_size(def.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs)
	var name_y := band_rect.position.y + 30.0 * k
	draw_string(title, Vector2(o.x + (csize.x - tsz.x) * 0.5, name_y), def.display_name,
		HORIZONTAL_ALIGNMENT_LEFT, -1, name_fs, Palette.INK)
	# 牌名两侧的菱形饰纹
	var dia := maxf(2.5, 4.0 * k)
	for sgn: float in [-1.0, 1.0]:
		var dx := o.x + csize.x * 0.5 + sgn * (tsz.x * 0.5 + 14.0 * k)
		var dy := name_y - 8.0 * k
		draw_colored_polygon(PackedVector2Array([
			Vector2(dx, dy - dia), Vector2(dx + dia, dy), Vector2(dx, dy + dia), Vector2(dx - dia, dy)]),
			Palette.GOLD)

	# 数值（右下，与牌名同一行）
	var vtext := _value_text(def)
	if vtext != "":
		var vf := Palette.numeric()
		var vfs := int(round(17.0 * k))
		var vsz := vf.get_string_size(vtext, HORIZONTAL_ALIGNMENT_LEFT, -1, vfs)
		draw_string(vf, Vector2(o.x + csize.x - 11.0 * k - vsz.x, name_y), vtext,
			HORIZONTAL_ALIGNMENT_LEFT, -1, vfs, accent)

	# 第二行：分类铭牌（或者「为什么不能出」的提示）
	var body := Palette.body()
	var sub_y := band_rect.position.y + 46.0 * k
	if price_mode and desc_h <= 0.0:
		# 没有说明栏时价签就画在题名带第二行
		var tsz3 := PriceTag.tag_size(price, price_fs)
		PriceTag.draw_tag(self, Vector2(o.x + (csize.x - tsz3.x) * 0.5, sub_y - tsz3.y * 0.7), price, price_ok, price_fs)
	elif disabled and not price_mode:
		# 不可用：在题名带上盖一枚小红牌，别去糊住插画
		var tag := "暂不可用"
		var tfs := int(round(12.0 * k))
		var tsz2 := body.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs)
		var plaque := Rect2(o.x + (csize.x - tsz2.x - 16.0 * k) * 0.5, sub_y - 13.0 * k,
			tsz2.x + 16.0 * k, 18.0 * k)
		draw_rect(plaque, Color(Palette.TERRA, 0.16))
		draw_rect(plaque, Color(Palette.TERRA, 0.7), false, maxf(1.0, 1.0 * k))
		draw_string(body, plaque.position + Vector2(8.0 * k, 13.0 * k), tag,
			HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, Palette.TERRA)
	elif note != "":
		var ncol := Palette.TERRA if note_alert else Palette.OLIVE
		draw_rect(Rect2(o.x, sub_y - 13.0 * k, csize.x, 20.0 * k), Color(ncol, 0.12))
		draw_string(body, Vector2(o.x + 11.0 * k, sub_y), note,
			HORIZONTAL_ALIGNMENT_LEFT, csize.x - 22.0 * k, int(round(12.0 * k)), ncol)
	else:
		# 新流派显示流派名（流派色）；木系显示类别
		var cat := def.category_name() if def.family.is_empty() else def.family_label()
		if not def.family.is_empty():
			accent = Palette.family_color(def.families()[0])
		var cat_fs := int(round(12.0 * k))
		var csz := body.get_string_size(cat, HORIZONTAL_ALIGNMENT_LEFT, -1, cat_fs)
		var plaque := Rect2(o.x + (csize.x - csz.x - 16.0 * k) * 0.5, sub_y - 13.0 * k,
			csz.x + 16.0 * k, 18.0 * k)
		draw_rect(plaque, Color(accent, 0.16))
		draw_rect(plaque, Color(accent, 0.65), false, maxf(1.0, 1.0 * k))
		draw_string(body, plaque.position + Vector2(8.0 * k, 13.0 * k), cat,
			HORIZONTAL_ALIGNMENT_LEFT, -1, cat_fs, accent.darkened(0.15))
		# 芽点（左下角）
		var bx := o.x + 11.0 * k
		for i in def.ports.size():
			draw_circle(Vector2(bx + i * 11.0 * k, band_rect.position.y + band_rect.size.y - 11.0 * k),
				maxf(2.0, 3.4 * k), accent)
		if def.is_graft():
			draw_string(body, Vector2(o.x + 11.0 * k, band_rect.position.y + band_rect.size.y - 6.0 * k),
				"嫁接", HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(12.0 * k)), accent)
		# 稀有度（右下角）：稀有一枚、传说两枚金色菱形
		for i in def.rarity:
			var c := Vector2(o.x + csize.x - (12.0 + i * 11.0) * k, band_rect.position.y + band_rect.size.y - 11.0 * k)
			var d := maxf(3.0, 4.2 * k)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]),
				Palette.GOLD if def.rarity >= 2 else Palette.STONE)

	# ---------- 边框与角饰 ----------
	_draw_frame(o, csize, accent, up, k)
	_draw_rarity(o, csize, def.rarity, k)

	# ---------- 左上角序号 ----------
	if index >= 0 and index < 9:
		_draw_index_badge(o, index + 1, accent, k)

	if disabled and not price_mode:
		# 整张卡退成一层淡影，题名带上的小红牌说明原因
		draw_rect(Rect2(o.x, art_rect.position.y, csize.x, art_h), Color(Palette.PAPER, 0.42))
		draw_rect(r, Color(Palette.PAPER, 0.18))

	if has_focus():
		PrintStyle.dashed_rect(self, Rect2(o - Vector2(4, 4), csize + Vector2(8, 8)), Palette.WATER, 2.0, 7.0)

	# 选中：金色粗框
	if selected:
		draw_rect(Rect2(o - Vector2(3, 3), csize + Vector2(6, 6)), Palette.GOLD, false, maxf(3.0, 4.0 * k))

	# 手牌在扇形里时牌顶的名字条（牌下半截常被屏幕底边或收起挡住）
	if name_on_top > 0.01:
		_draw_name_strip(def, o, csize, k)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 牌顶名字条的字号（按 W=200 的卡宽计；手牌 150 宽时约为 21 / 16 视口像素，
## 1600×900 窗口下牌名约 17.5px）。放不下先缩数值、再缩牌名，牌名不低于 NAME_STRIP_MIN。
const NAME_STRIP_FS := 28.0
const NAME_STRIP_MIN := 26.0
const NAME_STRIP_VAL := 21.0


func _draw_name_strip(def: CardDef, o: Vector2, csize: Vector2, k: float) -> void:
	var a := name_on_top
	var strip := Rect2(o.x, o.y, csize.x, 36.0 * k)
	draw_rect(strip, Color(Palette.SHEET, 0.96 * a))
	draw_line(strip.position + Vector2(0, strip.size.y), strip.end, Color(Palette.GOLD, a), maxf(1.0, 1.5 * k))
	var nf := Palette.title_for(def.display_name)
	var vf := Palette.numeric()
	var vtext := _value_text(def)
	var avail := csize.x - name_inset_right - 12.0 * k
	var gap := 7.0 * k
	var nfs := int(round(NAME_STRIP_FS * k))
	var vfs := int(round(NAME_STRIP_VAL * k))
	var nw := nf.get_string_size(def.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x
	var vw := 0.0 if vtext == "" else vf.get_string_size(vtext, HORIZONTAL_ALIGNMENT_LEFT, -1, vfs).x
	if nw + gap + vw > avail and nfs > int(round(NAME_STRIP_MIN * k)):
		nfs = int(round(NAME_STRIP_MIN * k))
		nw = nf.get_string_size(def.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x
	if vtext != "" and nw + gap + vw > avail:
		vtext = ""   # 实在放不下就只写牌名，数值悬停看
		vw = 0.0
	var total := nw + (gap + vw if vtext != "" else 0.0)
	var x0 := o.x + 6.0 * k + maxf(0.0, (avail - total) * 0.5)
	var base_y := o.y + 27.0 * k
	draw_string(nf, Vector2(x0, base_y), def.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs,
		Color(Palette.TERRA if disabled else Palette.INK, a))
	if vtext != "":
		draw_string(vf, Vector2(x0 + nw + gap, base_y), vtext, HORIZONTAL_ALIGNMENT_LEFT, -1, vfs,
			Color(Palette.card_color(def.color_key).darkened(0.25), a))


## 效果说明的字号：先用大号，放不下缩一档；再放不下就在末尾省略（悬停看全文）。
## 最小档在 1600×900 下约 12.5px，不再更小。
const DESC_FS := [17, 16, 15]


## 效果说明：一块浅底，写完整的效果文字。
func _draw_desc(def: CardDef, rect: Rect2) -> void:
	# 不透明米色衬底 + 墨色字：INK / CREAM ≈ 12.2:1
	draw_rect(rect, Palette.CREAM)
	draw_rect(rect, Color(Palette.INK, 0.25), false, 1.0)
	var f := Palette.body()
	var txt := def.desc
	if def.rarity >= 2:
		txt = "【传说】" + txt
	var fit := fit_desc(f, txt, Vector2(rect.size.x - 16, rect.size.y - 8), desc_sizes)
	draw_multiline_string(f, rect.position + Vector2(8, 4 + f.get_ascent(fit[1])), fit[0], HORIZONTAL_ALIGNMENT_LEFT,
		rect.size.x - 16, fit[1], -1, Palette.INK)


## 让一段说明放进 box：返回 [文字, 字号]。字号按 DESC_FS 逐档缩小，最小档仍放不下就截断加「…」。
static func fit_desc(f: Font, txt: String, box: Vector2, sizes: Array = DESC_FS) -> Array:
	for fs in sizes:
		if f.get_multiline_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, box.x, fs).y <= box.y:
			return [txt, fs]
	var fs_min: int = sizes[-1]
	var n := txt.length() - 1
	while n > 0 and f.get_multiline_string_size(txt.left(n) + "…", HORIZONTAL_ALIGNMENT_LEFT, box.x, fs_min).y > box.y:
		n -= 1
	return [txt.left(n) + "…", fs_min]


## 紧凑版（图鉴）：博物馆展签——衬纸里装一幅图版，下面一块展签写牌名和类别。
func _draw_compact(def: CardDef, accent: Color) -> void:
	var hov := is_hovered() and not disabled
	var up := 3.0 if (hov or selected) else 0.0
	var r := Rect2(Vector2(0, -up), size)
	# 投影：悬停时离墙更远
	draw_rect(Rect2(r.position + Vector2(3, 4 + up), r.size), Color(Palette.INK, 0.18 + up * 0.04))
	# 衬纸
	draw_rect(r, Palette.CREAM)
	draw_rect(r, Color(Palette.INK, 0.55), false, 1.0)
	# 图版 + 金色双线框
	var pad := 8.0
	var art_rect := Rect2(r.position + Vector2(pad, pad), Vector2(size.x - pad * 2, size.x - pad * 2))
	CardArt.draw_plate(self, def.art_id(), art_rect)
	draw_rect(art_rect.grow(2.0), Palette.GOLD, false, 1.2)
	draw_rect(art_rect.grow(4.0), Color(Palette.GOLD, 0.45), false, 1.0)
	# 展签
	var ly := art_rect.end.y + 8.0
	var title := Palette.title_for(def.display_name)
	draw_string(title, Vector2(r.position.x + pad, ly + 18), def.display_name,
		HORIZONTAL_ALIGNMENT_LEFT, size.x - pad * 2, 18, Palette.INK)
	draw_line(Vector2(r.position.x + pad, ly + 25), Vector2(r.position.x + pad + 26, ly + 25), Palette.GOLD, 1.2)
	draw_string(Palette.caption(), Vector2(r.position.x + pad, ly + 41), def.category_name(),
		HORIZONTAL_ALIGNMENT_LEFT, size.x - pad * 2, 12, accent.darkened(0.15))
	_draw_rarity(r.position, r.size, def.rarity, size.x / W)
	if selected:
		draw_rect(r.grow(2.0), accent, false, 2.5)
	if disabled:
		draw_rect(r, Color(Palette.PAPER, 0.5))


## 卡片外框：细双线，像拓印出来的。
## 稀有度边：稀有一圈银线，传说一圈金线加四角小菱形；精炼版在右上角压一枚金色「+」印。
func _draw_rarity(o: Vector2, sz: Vector2, rarity: int, k: float) -> void:
	var def := Cards.get_def(card_id)
	if rarity >= 1:
		var col := Palette.GOLD if rarity >= 2 else Color("#B9BDC2")
		var r := Rect2(o, sz).grow(-2.0 * k)
		draw_rect(r, col, false, maxf(1.5, (2.4 if rarity >= 2 else 1.6) * k))
		if rarity >= 2:
			var d := maxf(3.0, 4.5 * k)
			for c in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
				draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]), col)
	if def and def.is_plus():
		var c := o + Vector2(sz.x - 16.0 * k, 16.0 * k)
		draw_circle(c, 10.0 * k, Palette.GOLD)
		draw_circle(c, 8.5 * k, Palette.INK)
		var w := 6.0 * k
		draw_line(c - Vector2(w, 0), c + Vector2(w, 0), Palette.GOLD, maxf(1.5, 2.0 * k))
		draw_line(c - Vector2(0, w), c + Vector2(0, w), Palette.GOLD, maxf(1.5, 2.0 * k))


func _draw_frame(o: Vector2, sz: Vector2, accent: Color, up: float, k: float) -> void:
	var r := Rect2(o, sz)
	draw_rect(r, Palette.INK, false, maxf(1.0, 1.6 * k))
	draw_rect(r.grow(-4.0 * k), Color(accent, 0.55 - up * 0.25), false, maxf(1.0, k))
	# 四角的角饰
	var L := 7.0 * k
	var inset := 8.0 * k
	var pts := [
		[Vector2(o.x + inset, o.y + inset), Vector2(1, 0), Vector2(0, 1)],
		[Vector2(o.x + sz.x - inset, o.y + inset), Vector2(-1, 0), Vector2(0, 1)],
		[Vector2(o.x + inset, o.y + sz.y - inset), Vector2(1, 0), Vector2(0, -1)],
		[Vector2(o.x + sz.x - inset, o.y + sz.y - inset), Vector2(-1, 0), Vector2(0, -1)],
	]
	for p in pts:
		var q: Vector2 = p[0]
		var d1: Vector2 = p[1]
		var d2: Vector2 = p[2]
		draw_line(q, q + d1 * L, Color(accent, 0.75), maxf(1.0, 1.2 * k), true)
		draw_line(q, q + d2 * L, Color(accent, 0.75), maxf(1.0, 1.2 * k), true)


## 牌面底部显示的主要效果值。
func _value_text(def: CardDef) -> String:
	match def.effect:
		CardDef.Effect.ADD:
			return "" if def.value == 0.0 else "+%s" % Pulse.num(def.value)
		CardDef.Effect.ADD_DEPTH:
			return "+深度"
		CardDef.Effect.MUL:
			return "" if def.value == 1.0 else "×%s" % Pulse.num(def.value)
		CardDef.Effect.SUB_CLAMP:
			return "−%s" % Pulse.num(def.value)
		CardDef.Effect.GRAFT:
			if def.graft_sum:
				return "和×%s" % Pulse.num(def.value)
			return "×%s" % Pulse.num(def.value) if def.value != 0.0 else "嫁接"
	return ""


## 左上角的序号徽章（对应键盘 1-9）。
func _draw_index_badge(o: Vector2, n: int, accent: Color, k: float) -> void:
	var c := o + Vector2(18.0 * k, 16.0 * k)
	draw_circle(c, 11.0 * k, Palette.INK)
	draw_circle(c, 11.0 * k, Color(accent, 0.9), false, maxf(1.0, 1.5 * k))
	var s := str(n)
	var fs := Palette.numeric()
	var fs_size := int(round(13.0 * k))
	var sz := fs.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_size)
	draw_string(fs, c - Vector2(sz.x * 0.5, -4.5 * k), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_size, Palette.SHEET)


func _get_drag_data(_at: Vector2) -> Variant:
	if disabled or not draggable:
		return null
	var holder := Control.new()
	var p := CardView.make(card_id)
	p.draggable = false
	p.selected = true
	p.modulate = Color(1, 1, 1, 0.9)
	p.size = size
	p.position = -size * 0.5
	holder.add_child(p)
	set_drag_preview(holder)
	drag_started.emit(index)
	return {"hand_index": index, "type": String(card_id)}
