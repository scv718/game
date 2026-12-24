extends Control

## 통합(2026-10-27) 미니맵: 분지(FortressLayout3D) 범위만 확대해 그린다.
## 산맥·개울·길·마을 성벽과 성문·고개 관문·핵심 건물(머리글자)·용병(파랑)·적(빨강)·
## 오염 출현 지점(보라/붉은)·카메라 시야를 한눈에 읽게 한다. 장식은 넣지 않는다(RimWorld식 평평한 판).

const MAP_MARGIN := 6.0
## 미니맵이 보여 주는 월드 범위(마을과 분지 안쪽). 범위 밖 출현 지점·적은 가장자리에 붙여 방향만 보인다.
const VIEW := Rect2(-WorldCoords3D.WORLD_HALF_UNITS, -WorldCoords3D.WORLD_HALF_UNITS, WorldCoords3D.WORLD_HALF_UNITS * 2, WorldCoords3D.WORLD_HALF_UNITS * 2)
const BG := Color(0.07, 0.075, 0.08, 0.92)
const GROUND := Color(0.24, 0.30, 0.18, 1.0)
const TOWN := Color(0.33, 0.33, 0.26, 1.0)
const MOUNTAIN := Color(0.36, 0.35, 0.32, 1.0)
const ROAD := Color(0.55, 0.47, 0.33, 1.0)
const WATER := Color(0.25, 0.48, 0.6, 1.0)
const WALL := Color(0.82, 0.8, 0.74, 1.0)
const GATE := Color(0.98, 0.86, 0.46, 1.0)
const CORRUPT_WEST := Color(0.55, 0.18, 0.75, 1.0)
const CORRUPT_NORTH := Color(0.8, 0.2, 0.16, 1.0)
const ALLY := Color(0.38, 0.62, 1.0, 1.0)
const ENEMY := Color(1.0, 0.3, 0.24, 1.0)
## 핵심 건물 머리글자(언어별)
const CORE_MARK := {
	"keep": {"ko": "영", "en": "K"}, "tavern": {"ko": "주", "en": "T"}, "inn": {"ko": "여", "en": "I"},
	"grocery": {"ko": "식", "en": "G"}, "equipment": {"ko": "장", "en": "E"},
}
## 표식 바탕색은 월드 지붕색과 맞춘다(주점 붉은, 여관 푸른, 식료품점 초록, 장비점 강철빛).
const CORE_COLOR := {
	"keep": Color(0.55, 0.27, 0.22), "tavern": Color(0.62, 0.18, 0.15), "inn": Color(0.22, 0.36, 0.56),
	"grocery": Color(0.2, 0.46, 0.32), "equipment": Color(0.40, 0.47, 0.54),
}

var _camera_controller: Node = null
var _redraw_elapsed := 0.0
var _base := Control.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_base.show_behind_parent = true
	_base.set_anchors_preset(Control.PRESET_FULL_RECT)
	_base.draw.connect(_draw_base)
	add_child(_base, false, Node.INTERNAL_MODE_FRONT)
	GameSettings.language_changed.connect(_on_language_changed)
	_resolve_camera()
	queue_redraw()


func _process(delta: float) -> void:
	_redraw_elapsed += delta
	if _redraw_elapsed >= 0.12:
		_redraw_elapsed = 0.0
		queue_redraw()


func _on_language_changed(_locale: String) -> void:
	queue_redraw()


func _resolve_camera() -> void:
	if is_instance_valid(_camera_controller):
		return
	_camera_controller = get_tree().get_first_node_in_group("camera_controller_3d")


func _world_to_map(pos: Vector3) -> Vector2:
	return _xz_to_map(Vector2(pos.x, pos.z))


func _xz_to_map(p: Vector2) -> Vector2:
	var area := size - Vector2.ONE * MAP_MARGIN * 2.0
	var s := minf(area.x / VIEW.size.x, area.y / VIEW.size.y)
	var off := Vector2(MAP_MARGIN, MAP_MARGIN) + (area - VIEW.size * s) * 0.5
	return off + (p - VIEW.position) * s


func _clamp_to_map(p: Vector2, inset: float) -> Vector2:
	var a := _xz_to_map(VIEW.position) + Vector2.ONE * inset
	var b := _xz_to_map(VIEW.end) - Vector2.ONE * inset
	return p.clamp(a, b)


func _scale() -> float:
	var area := size - Vector2.ONE * MAP_MARGIN * 2.0
	return minf(area.x / VIEW.size.x, area.y / VIEW.size.y)


## 바뀌지 않는 바탕(땅·길·성벽). 0.12초마다 다시 그리면 GPU 버퍼를 그때마다 새로 만들어,
## 길 그물을 굽는 동안 한 번에 0.1~0.25초씩 멈췄다. 크기가 바뀔 때만 다시 그린다.
func _draw_base() -> void:
	_base.draw_rect(Rect2(Vector2.ZERO, size), BG)
	var a := _xz_to_map(VIEW.position)
	var b := _xz_to_map(VIEW.end)
	_base.draw_rect(Rect2(a, b - a), GROUND)
	# 오염 지대(서쪽 고개 너머, 북쪽 고개 너머)
	_base.draw_rect(Rect2(a, _xz_to_map(Vector2(MapLayout3D.CORRUPTION_EDGE_X, VIEW.end.y)) - a), CORRUPT_WEST.darkened(0.7))
	if preload("res://scripts/frontier_3d.gd").NORTH_PORTAL:
		var na := _xz_to_map(Vector2(-90, VIEW.position.y))
		_base.draw_rect(Rect2(na, _xz_to_map(Vector2(90, MapLayout3D.CORRUPTION_EDGE_Z)) - na), CORRUPT_NORTH.darkened(0.7))
	# 산맥(몸통 상자)
	var s := _scale()
	for m in FortressLayout3D.MOUNTAINS:
		var half: Vector2 = Mountains3D.body_half(m[0]) * float(m[3])
		var ang := deg_to_rad(float(m[2]))
		var pts := PackedVector2Array()
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			pts.append(_xz_to_map((m[1] as Vector2) + (c * half).rotated(-ang)))
		_base.draw_colored_polygon(pts, MOUNTAIN)
	# 마을 안 바닥, 개울, 밭, 길
	var town := PackedVector2Array()
	for p in FortressLayout3D.TOWN_WALL:
		town.append(_xz_to_map(p))
	_base.draw_colored_polygon(town, TOWN)
	var stream := PackedVector2Array()
	var z := VIEW.position.y
	while z <= VIEW.end.y:
		stream.append(_xz_to_map(Vector2(FortressLayout3D.stream_x(z), z)))
		z += 6.0
	_base.draw_polyline(stream, WATER, maxf(2.0, FortressLayout3D.STREAM_HALF * 2.0 * s))
	for f in FortressLayout3D.FIELDS:
		var fa := _xz_to_map((f[0] as Vector2) - (f[1] as Vector2))
		var fb := _xz_to_map((f[0] as Vector2) + (f[1] as Vector2))
		_base.draw_rect(Rect2(fa, fb - fa), Color(0.62, 0.52, 0.26, 1.0))
	for r in FortressLayout3D.ROADS:
		_base.draw_line(_xz_to_map(r[0]), _xz_to_map(r[1]), ROAD, maxf(1.0, float(r[2]) * s))
	# 성벽·담장(선) + 성문(밝은 점)
	for ring in FortressLayout3D.RINGS:
		var w := 2.0 if ring["style"] == "fortress" else 1.0
		for e in FortressLayout3D.ring_edges(ring):
			_base.draw_line(_xz_to_map(e[0]), _xz_to_map(e[1]), WALL, w)
		for g in ring["gates"]:
			_base.draw_rect(Rect2(_xz_to_map(g) - Vector2(2, 2), Vector2(4, 4)), GATE)


func _draw() -> void:
	# 적 출현 지점(포탈/균열)
	var spawns := MapLayout3D.outer_spawn_candidates()
	for dir in (["west", "north"] if preload("res://scripts/frontier_3d.gd").NORTH_PORTAL else ["west"]):
		var sp := _clamp_to_map(_world_to_map(WorldCoords3D.to_world_xz(spawns[dir])), 6.0)
		draw_circle(sp, 5.0, (CORRUPT_WEST if dir == "west" else CORRUPT_NORTH).darkened(0.2))
		draw_circle(sp, 2.5, Color(1, 0.85, 1, 1))
	# 핵심 건물: 머리글자 표식
	var font := ThemeDB.fallback_font
	for building in get_tree().get_nodes_in_group("core_buildings_3d"):
		var bp := _world_to_map((building as Node3D).global_position)
		var t: String = building.get("core_type")
		draw_rect(Rect2(bp - Vector2(5, 5), Vector2(10, 10)), CORE_COLOR.get(t, Color(0.12, 0.12, 0.13)))
		draw_rect(Rect2(bp - Vector2(5, 5), Vector2(10, 10)), GATE, false, 1.0)
		var mark: String = CORE_MARK.get(t, {}).get(GameSettings.locale, "?")
		draw_string(font, bp + Vector2(-4, 4), mark, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 1, 1))
	# 유닛: 용병(파랑)·적(빨강)
	for merc in get_tree().get_nodes_in_group("mercenaries_3d"):
		draw_circle(_world_to_map((merc as Node3D).global_position), 2.0, ALLY)
	for enemy in get_tree().get_nodes_in_group("enemies_3d"):
		draw_circle(_clamp_to_map(_world_to_map((enemy as Node3D).global_position), 3.0), 2.2, ENEMY)
	_draw_camera_view()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.3, 0.31, 0.33, 1.0), false, 1.0)
	draw_string(font, Vector2(8, 15), GameSettings.text("minimap"), HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
		Color(0.75, 0.76, 0.74, 1.0))


func _draw_camera_view() -> void:
	_resolve_camera()
	if _camera_controller == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var polygon := PackedVector2Array()
	for corner in [Vector2.ZERO, Vector2(viewport_size.x, 0.0), viewport_size, Vector2(0.0, viewport_size.y)]:
		var point: Vector3 = _camera_controller.ground_point_from_screen(corner)
		if not point.is_finite():
			return
		polygon.append(_world_to_map(point))
	polygon.append(polygon[0])
	draw_polyline(polygon, Color(1.0, 1.0, 1.0, 0.85), 1.0)
