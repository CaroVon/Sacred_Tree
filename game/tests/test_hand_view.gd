extends "res://tests/base_test.gd"
## 手牌扇形可读性：收起时每张牌都露出 ≥40%，悬停的牌整张可见，减少动效时直接到位。

const VIEW_H := 1080.0   # 视口高（1600×900 窗口按 canvas_items 拉伸）


func test_tucked_fan_shows_40_percent() -> void:
	for n in range(1, 13):
		for i in n:
			var o := float(i) - (n - 1) * 0.5
			var f := HandView.visible_fraction(o, VIEW_H, 1.0)
			check(f >= 0.4, "hand %d card %d shows %.2f when tucked" % [n, i, f])
	check_eq(HandView.visible_fraction(0.0, VIEW_H, 0.0), 1.0, "untucked centre card fully visible")


func test_hover_card_fully_visible() -> void:
	var bottom := VIEW_H - HandView.REST_GAP - HandView.HOVER_LIFT
	var top := bottom - HandView.CARD_H * HandView.HOVER_SCALE
	check(bottom <= VIEW_H and top >= 0.0, "hovered card %.0f..%.0f inside view" % [top, bottom])


func test_reduce_motion_snaps() -> void:
	check_eq(HandView.follow_rate(0.016, true), 1.0, "reduce motion: no easing")
	var r := HandView.follow_rate(0.016, false)
	check(r > 0.0 and r < 1.0, "motion on: eases toward target")
