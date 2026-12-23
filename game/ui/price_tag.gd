class_name PriceTag
extends Control
## 集市价签：米色衬底上的墨色加粗字，左边一枚金币点。
## 买不起时字改成土红、边框和金币点灰化，牌本身不调淡。
## 牌面（CardView）直接调 draw_tag；器物摊位把它当一个控件塞进行里。
##
## 对比度（WCAG 相对亮度公式，衬底不透明）：
##   买得起  INK #2B2925 / CREAM #F2EBD8 ≈ 12.2:1
##   买不起  TERRA #B04A2A / CREAM #F2EBD8 ≈ 4.6:1

const BG := Palette.CREAM
## 最小字号（设计分辨率下的像素），按卡宽缩放后也不低于它。
const MIN_FS := 15

var price: int = 0:
	set(v):
		price = v
		_resize()
var affordable: bool = true:
	set(v):
		affordable = v
		queue_redraw()
var font_size: int = 18:
	set(v):
		font_size = v
		_resize()

static var _font: Font


static func font() -> Font:
	if _font == null:
		var v := FontVariation.new()
		v.base_font = Palette.body()
		v.variation_embolden = 0.6
		_font = v
	return _font


static func text_of(p: int) -> String:
	return "%d 养分" % p


## 价签的外框尺寸。
static func tag_size(p: int, fs: int) -> Vector2:
	var tsz := font().get_string_size(text_of(p), HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pad := fs * 0.55
	var dot := fs * 0.62
	return Vector2(pad + dot + pad * 0.6 + tsz.x + pad, fs * 1.5)


## 在 ci 上以 pos 为左上角画一枚价签，返回它的矩形。
static func draw_tag(ci: CanvasItem, pos: Vector2, p: int, ok: bool, fs: int) -> Rect2:
	fs = maxi(fs, MIN_FS)
	var r := Rect2(pos, tag_size(p, fs))
	var lw := maxf(1.0, fs / 12.0)
	# 投影 + 米色衬底
	ci.draw_rect(Rect2(r.position + Vector2(0, lw * 1.5), r.size), Color(Palette.INK, 0.22 if ok else 0.1))
	ci.draw_rect(r, BG)
	if ok:
		ci.draw_rect(r, Palette.GOLD, false, lw * 1.5)
	else:
		# 灰化：边框换石灰色虚线、金币点变灰、投影变淡。
		# 衬底不蒙灰，否则土红字对比度会掉到 4.5:1 以下。
		PrintStyle.dashed_rect(ci, r, Palette.STONE, lw, fs * 0.4)
	var pad := fs * 0.55
	var dot := fs * 0.62
	var c := Vector2(r.position.x + pad + dot * 0.5, r.position.y + r.size.y * 0.5)
	ci.draw_circle(c, dot * 0.5, Palette.GOLD if ok else Palette.STONE)
	ci.draw_circle(c, dot * 0.22, BG)
	var f := font()
	var base := r.position.y + (r.size.y - f.get_height(fs)) * 0.5 + f.get_ascent(fs)
	ci.draw_string(f, Vector2(c.x + dot * 0.5 + pad * 0.6, base), text_of(p), HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Palette.INK if ok else Palette.TERRA)
	return r


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_resize()


func _resize() -> void:
	custom_minimum_size = tag_size(price, maxi(font_size, MIN_FS)) + Vector2(0, 3)
	queue_redraw()


func _draw() -> void:
	var sz := tag_size(price, maxi(font_size, MIN_FS))
	draw_tag(self, Vector2(0, (size.y - sz.y - 2.0) * 0.5), price, affordable, font_size)
