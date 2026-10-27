extends Control

## 통합(2026-10-27): 핵심 건물 호버 설명(HUD 오버레이).
## 건물 구별은 월드 안의 간판 문양·지붕색·실루엣이 맡고(글자 이름표는 띄우지 않는다),
## 마우스를 건물 위에 올렸을 때만 이름(강조색)·용도·이용 방법을 담은 설명 상자를 띄운다.
## 화면 좌표는 현재 3D 카메라로 투영한다. 입력은 받지 않는다(월드 클릭을 막지 않음).

const INFO := {
	"keep": {"ko": ["영주 저택", "마을 운영 · 건물 업그레이드"], "en": ["Manor", "Village management · upgrades"]},
	"tavern": {"ko": ["주점", "용병 고용"], "en": ["Tavern", "Hire mercenaries"]},
	"inn": {"ko": ["여관", "주민·용병 숙소와 배치"], "en": ["Inn", "Lodging · worker assignment"]},
	"grocery": {"ko": ["식료품점", "식량 사고팔기"], "en": ["Grocery", "Buy and sell food"]},
	"equipment": {"ko": ["장비점", "장비 사고팔기 · 교체"], "en": ["Armory", "Buy, sell and swap equipment"]},
}
const HINT := {"ko": "클릭하여 이용", "en": "Click to use"}
## 마우스 판정용 건물 높이
const BODY_HEIGHT := 8.0
const PLATE_EDGE := Color(0.3, 0.31, 0.33, 0.9)
const TEXT := Color(0.92, 0.92, 0.9)
const ACCENT := Color(0.96, 0.84, 0.46)
const MUTED := Color(0.66, 0.67, 0.66)

var _hovered: Node3D = null
var _mouse := Vector2(-1000, -1000)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 마우스 위치는 이동 이벤트에서 받아 둔다(이벤트는 소비하지 않음). 카메라가 움직여도 같은 자리로 다시 판정한다.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouseMotion).position


func _process(_delta: float) -> void:
	queue_redraw()


func get_hovered_building() -> Node3D:
	return _hovered


func _draw() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var font := get_theme_default_font()
	var mouse := _mouse
	var best_depth := INF
	_hovered = null
	for b in get_tree().get_nodes_in_group("core_buildings_3d"):
		var building := b as Node3D
		var t: String = building.get("core_type")
		if not INFO.has(t) or not building.is_visible_in_tree():
			continue
		var pos := building.global_position
		if cam.is_position_behind(pos):
			continue
		var rect := _screen_rect(cam, building, t)
		if rect.has_point(mouse):
			var depth := cam.global_position.distance_to(pos)
			if depth < best_depth:
				best_depth = depth
				_hovered = building
	if _hovered != null:
		_draw_tooltip(font, mouse, _hovered.get("core_type"))


func _text(t: String) -> Array:
	return INFO[t].get(GameSettings.locale, INFO[t]["en"])


## 건물 몸체 상자(높이 BODY_HEIGHT)의 8개 꼭짓점을 화면에 투영한 경계 사각형
func _screen_rect(cam: Camera3D, building: Node3D, t: String) -> Rect2:
	var foot: Vector2 = BuildingDressing3D.CONFIG.get(t, [Vector2(6, 5)])[0]
	var body: Rect2 = BuildingDressing3D.BODY.get(t, Rect2(-foot / 2.0, foot))
	var r := Rect2(cam.unproject_position(building.global_position), Vector2.ZERO)
	for x in [body.position.x, body.end.x]:
		for z in [body.position.y, body.end.y]:
			for y in [0.0, BODY_HEIGHT]:
				r = r.expand(cam.unproject_position(building.global_position + Vector3(x, y, z)))
	return r


func _draw_tooltip(font: Font, mouse: Vector2, t: String) -> void:
	var lines := _text(t)
	var hint: String = HINT.get(GameSettings.locale, HINT["en"])
	var w := maxf(font.get_string_size(lines[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x,
		font.get_string_size(lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x) + 20.0
	var r := Rect2(mouse + Vector2(18, 14), Vector2(maxf(w, 140.0), 64))
	if r.end.x > size.x:
		r.position.x = mouse.x - r.size.x - 12.0
	if r.end.y > size.y - 36.0:
		r.position.y = mouse.y - r.size.y - 8.0
	draw_rect(r, Color(0.07, 0.075, 0.08, 0.92))
	draw_rect(r, PLATE_EDGE, false, 1.0)
	draw_string(font, r.position + Vector2(10, 20), lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ACCENT)
	draw_string(font, r.position + Vector2(10, 39), lines[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT)
	draw_string(font, r.position + Vector2(10, 56), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MUTED)
