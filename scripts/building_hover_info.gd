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
## 마을 시설(TownFill3D, 그룹 service_buildings_3d). 연결 화면이 없는 시설은 "준비 중" 안내를 띄운다.
const SERVICE_INFO := {
	"svc_kitchen": {"ko": ["주방 · 식당", "식재료로 요리"], "en": ["Kitchen", "Cook meals"]},
	"svc_alchemy": {"ko": ["연금술 길드", "포션 제조 · 업그레이드로 새 물약"], "en": ["Alchemists' Guild", "Brew potions, upgrade for new brews"]},
	"svc_trading": {"ko": ["시장", "자원·연금술 재료 사고팔기"], "en": ["Market", "Buy and sell resources and reagents"]},
	"svc_expedition": {"ko": ["원정대 회관", "원정 준비 · 출정"], "en": ["Expedition Hall", "Prepare expeditions"]},
	"svc_memorial": {"ko": ["추모관 · 기록소", "사망 기록부 열람"], "en": ["Memorial Hall", "Read the death ledger"]},
	"svc_smithy": {"ko": ["대장간", "장비 제작 · 강화"], "en": ["Smithy", "Craft and upgrade gear"]},
	"svc_warehouse": {"ko": ["창고", "자원 보관"], "en": ["Warehouse", "Resource storage"]},
	"svc_runesmith": {"ko": ["룬 공방", "룬 합치기 · 나누기 · 보관함"], "en": ["Rune Workshop", "Fuse, split and store runes"]},
	"svc_training": {"ko": ["훈련장", "업그레이드하면 일반병 상한 증가"], "en": ["Training Ground", "Upgrade to raise the soldier cap"]},
	"svc_infirmary": {"ko": ["치료소", "다친 용병을 병상에 눕혀 빨리 낫게"], "en": ["Infirmary", "Treat the wounded"]},
	"svc_bathhouse": {"ko": ["목욕탕", "원정 피로 풀기"], "en": ["Bathhouse", "Wash off fatigue"]},
	"svc_engineer": {"ko": ["건축 길드", "강화 목책 · 돌 성벽 연구"], "en": ["Builders' Guild", "Unlock reinforced palisades and stone walls"]},
	"svc_farm": {"ko": ["농가", "곡물 생산"], "en": ["Farmstead", "Grow crops"]},
}
const HINT := {"ko": "클릭하여 이용", "en": "Click to use"}
const HINT_SOON := {"ko": "기능 준비 중", "en": "Coming soon"}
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


var _seen := []
var _sign_building: Node3D


## 카메라나 마우스가 움직이면 바로, 아니면 여섯 화면마다 다시 그린다(2026-12-25 성능).
func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	# 위치가 보정된 간판은 건물의 화면 투영 범위 밖에 있을 수 있다.
	var control := get_viewport().gui_get_hovered_control()
	var building: Node3D = control.get_meta("service_building") if control != null and control.has_meta("service_building") else null
	if building != _sign_building:
		_sign_building = building
		z_index = 1 if is_instance_valid(building) else 0
		queue_redraw()
	var now := [cam.global_transform, cam.size, _mouse, size] if cam != null else []
	if now != _seen or Engine.get_process_frames() % 6 == 3:
		_seen = now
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
	for b in get_tree().get_nodes_in_group("service_buildings_3d"):
		var svc := b as Node3D
		var st: String = svc.get_meta("service_type", "")
		if not SERVICE_INFO.has(st) or not svc.is_visible_in_tree() or cam.is_position_behind(svc.global_position):
			continue
		var foot: Vector2 = svc.get_meta("footprint", Vector2(8, 8)) * 0.8
		if _rect_of(cam, svc.global_position, Rect2(-foot / 2.0, foot)).has_point(mouse):
			var d := cam.global_position.distance_to(svc.global_position)
			if d < best_depth:
				best_depth = d
				_hovered = svc
	if is_instance_valid(_sign_building) and SERVICE_INFO.has(_sign_building.get_meta("service_type")):
		_hovered = _sign_building
	if _hovered != null:
		if _hovered.has_meta("service_type"):
			var st: String = _hovered.get_meta("service_type")
			var lines: Array = SERVICE_INFO[st].get(GameSettings.locale, SERVICE_INFO[st]["en"])
			var hint: Dictionary = HINT if ServiceInteractable3D.has_target(st) else HINT_SOON
			_draw_box(font, mouse, lines, hint.get(GameSettings.locale, hint["en"]))
		else:
			_draw_tooltip(font, mouse, _hovered.get("core_type"))


func _text(t: String) -> Array:
	return INFO[t].get(GameSettings.locale, INFO[t]["en"])


## 건물 몸체 상자(높이 BODY_HEIGHT)의 8개 꼭짓점을 화면에 투영한 경계 사각형
func _screen_rect(cam: Camera3D, building: Node3D, t: String) -> Rect2:
	var foot: Vector2 = BuildingDressing3D.CONFIG.get(t, [Vector2(6, 5)])[0]
	return _rect_of(cam, building.global_position, BuildingDressing3D.BODY.get(t, Rect2(-foot / 2.0, foot)))


func _rect_of(cam: Camera3D, origin: Vector3, body: Rect2) -> Rect2:
	var r := Rect2(cam.unproject_position(origin), Vector2.ZERO)
	for x in [body.position.x, body.end.x]:
		for z in [body.position.y, body.end.y]:
			for y in [0.0, BODY_HEIGHT]:
				r = r.expand(cam.unproject_position(origin + Vector3(x, y, z)))
	return r


func _draw_tooltip(font: Font, mouse: Vector2, t: String) -> void:
	_draw_box(font, mouse, _text(t), HINT.get(GameSettings.locale, HINT["en"]))


func _draw_box(font: Font, mouse: Vector2, lines: Array, hint: String) -> void:
	var w := maxf(font.get_string_size(lines[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x,
		font.get_string_size(lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x) + 20.0
	w = maxf(w, font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 20.0)
	var r := _tooltip_rect(mouse, Vector2(maxf(w, 140.0), 64))
	draw_rect(r, Color(0.07, 0.075, 0.08, 0.92))
	draw_rect(r, PLATE_EDGE, false, 1.0)
	draw_string(font, r.position + Vector2(10, 20), lines[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ACCENT)
	draw_string(font, r.position + Vector2(10, 39), lines[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, TEXT)
	draw_string(font, r.position + Vector2(10, 56), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MUTED)


func _tooltip_rect(mouse: Vector2, extent: Vector2) -> Rect2:
	var bounds := Rect2(Vector2.ZERO, Vector2(size.x, size.y - 36.0))
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	var map: Control = hud.map if hud != null else get_node_or_null("../MiniMap3D")
	var blocked := Rect2()
	if map != null and map.is_visible_in_tree():
		var local := get_global_transform_with_canvas().affine_inverse() * map.get_global_transform_with_canvas()
		blocked = (local * Rect2(Vector2.ZERO, map.size)).grow(6.0)
	var gap := 46.0 if is_instance_valid(_sign_building) else 18.0
	var right := mouse.x + gap
	var left := mouse.x - extent.x - gap
	var below := mouse.y + 14.0
	var above := mouse.y - extent.y - 8.0
	for y in [below, above]:
		for x in [right, left]:
			var box := Rect2(Vector2(x, y), extent)
			if bounds.encloses(box) and not blocked.intersects(box):
				return box
	# 화면 모서리와 미니맵 사이에 공간이 부족하면 미니맵 옆에 붙인다.
	var pos := Vector2(right, below).clamp(Vector2.ZERO, bounds.end - extent)
	if blocked.intersects(Rect2(pos, extent)):
		pos.x = maxf(0.0, blocked.position.x - extent.x)
	return Rect2(pos, extent)
