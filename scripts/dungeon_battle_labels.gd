extends Control

## 전투창 위에 뜨는 글자(기술 이름·상태). 무대 위 2D로 그려 서로 겹치지 않고 캐릭터도 가리지 않는 자리를 찾는다.
const STEP := Vector2(22, 9)
const EDGE := 4.0
const GAP := 3.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## anchor(글자 아래 가운데가 갈 곳)에서 가장 가까운 빈자리에 둔다. blocked = 비워 둘 캐릭터 자리.
func say(text: String, color: Color, anchor: Vector2, blocked: Array, area: Vector2) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", roundi(19 * preload("res://scripts/window_kit.gd").scale_for(get_viewport_rect().size)))
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("#120c0a"))
	label.add_theme_constant_override("outline_size", 6)
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color(0.07, 0.05, 0.05, 0.62)
	plate.set_corner_radius_all(3)
	plate.content_margin_left = 7
	plate.content_margin_right = 7
	label.add_theme_stylebox_override("normal", plate)
	add_child(label)
	label.size = label.get_combined_minimum_size()
	label.position = _spot(label.size, anchor, blocked + _taken(label), area)
	return label


## 잠깐 보였다가 사라진다.
func fade(label: Label, hold := 0.75) -> void:
	var tween := label.create_tween()
	tween.tween_interval(hold)
	tween.tween_property(label, "modulate:a", 0.0, 0.35)
	tween.tween_callback(label.queue_free)


func _taken(except: Label) -> Array:
	var out: Array = []
	for label in get_children():
		if label != except and not label.is_queued_for_deletion():
			out.append(Rect2(label.position, label.size).grow(GAP))
	return out


static func _spot(extent: Vector2, anchor: Vector2, taken: Array, area: Vector2) -> Vector2:
	var limit := (area - extent - Vector2.ONE * EDGE).max(Vector2.ONE * EDGE)
	var want := (anchor - Vector2(extent.x * 0.5, extent.y)).clamp(Vector2.ONE * EDGE, limit)
	var best := want
	var best_cost := INF
	for row in range(-14, 6):
		for column in range(-12, 13):
			var at := (want + Vector2(column, row) * STEP).clamp(Vector2.ONE * EDGE, limit)
			var cost := at.distance_to(want)
			if cost >= best_cost:
				continue
			var rect := Rect2(at, extent)
			for other: Rect2 in taken:
				cost += 40.0 * sqrt(rect.intersection(other).get_area())
			if cost < best_cost:
				best_cost = cost
				best = at
	return best
