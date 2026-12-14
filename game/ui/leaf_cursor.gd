class_name LeafCursor
extends RefCounted
## 叶形鼠标光标：代码逐像素画一片小叶子（叶尖就是热点），不占生图额度。
##
## 四种状态：
##   ARROW          —— 橄榄绿叶片（平时）
##   POINTING_HAND  —— 赭金叶片、略微张开（悬停在按钮 / 手牌 / 可点的格子上）
##   CAN_DROP       —— 鲜绿叶片（拖牌到可放的格子）
##   FORBIDDEN      —— 灰叶片（拖牌到不可放的地方）

const SIZE := 32
## 叶尖（热点）与叶柄端在图里的位置。
const TIP := Vector2(2.0, 2.0)
const BASE := Vector2(25.0, 25.0)

static var _installed: bool = false


## 换上叶形光标；无窗口（headless）时什么也不做。可重复调用。
static func install() -> void:
	if _installed or DisplayServer.get_name() == "headless":
		return
	_installed = true
	var hot := TIP
	Input.set_custom_mouse_cursor(make(Color("#8C9A5B"), 0.30), Input.CURSOR_ARROW, hot)
	Input.set_custom_mouse_cursor(make(Color("#D9A24E"), 0.36), Input.CURSOR_POINTING_HAND, hot)
	Input.set_custom_mouse_cursor(make(Color("#8DB255"), 0.36), Input.CURSOR_CAN_DROP, hot)
	Input.set_custom_mouse_cursor(make(Color("#9A958A"), 0.30), Input.CURSOR_FORBIDDEN, hot)


## 画一片叶子。fill：叶面颜色；width：叶片半宽占叶长的比例。
static func make(fill: Color, width: float) -> ImageTexture:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := Color("#2B2925")
	var axis := BASE - TIP
	var length := axis.length()
	var ax := axis / length
	var nx := ax.orthogonal()
	var half_w := length * width
	for y in SIZE:
		for x in SIZE:
			var p := Vector2(x + 0.5, y + 0.5) - TIP
			var u := p.dot(ax) / length
			var v := p.dot(nx)
			var col := Color(0, 0, 0, 0)
			# 叶柄：叶片后面一小截
			if u > 0.82 and u < 1.08 and absf(v) < 1.3:
				col = ink
			if u >= 0.0 and u <= 0.86:
				var t := u / 0.86
				# 叶形：叶尖尖、叶基圆，最宽处偏后
				var w := half_w * pow(sin(PI * t), 0.75) * (0.75 + 0.25 * t)
				var d := w - absf(v)      # 到叶缘的距离（像素，正 = 在里面）
				if d > -1.0:
					var face := fill.lerp(fill.darkened(0.25), clampf(v / maxf(w, 0.01) * 0.5 + 0.5, 0.0, 1.0))
					if absf(v) < 0.55 and t > 0.08:
						face = fill.darkened(0.45)          # 叶脉
					var c := face if d > 1.6 else ink       # 描边
					c.a = clampf(d + 1.0, 0.0, 1.0)
					col = c if col.a == 0.0 else col.blend(c)
			# 叶尖再补一个墨点，保证热点处清楚
			if p.length() < 1.2:
				col = ink
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)
