extends Control
class_name StructureHealth3D

## 성벽·목책·성문 체력 표시(2026-11-22 사용자: "목책이나 성문·성벽 누르면 HP가 보이게").
## - 다친(또는 무너진) 구간과 성문 위에 작은 체력 바를 띄운다(낮·밤 모두). 다 나은 것은 띄우지 않는다.
## - 성벽을 가리키면 이름과 체력이 보이고 낮에 누르면 수리창이 열린다.
## 화면 좌표는 3D 카메라로 투영한다. 창과 HUD가 쓰지 않은 클릭만 처리한다.

const BAR_W := 46.0
const BAR_H := 6.0
const HOVER_PX := 14.0
const GATE_TOP := 7.5
const GATE_HOVER_PX := 34.0
const TORCH_TOP := 4.4
const TORCH_HOVER_PX := 18.0
const OK := Color(0.42, 0.82, 0.38)
const WARN := Color(0.95, 0.78, 0.3)
const BAD := Color(0.92, 0.3, 0.24)
const PLATE := Color(0.07, 0.075, 0.08, 0.92)
const EDGE := Color(0.3, 0.31, 0.33, 0.9)
const TEXT := Color(0.92, 0.92, 0.9)
const ACCENT := Color(0.96, 0.84, 0.46)
const MUTED := Color(0.66, 0.67, 0.66)

var hovered: Node3D = null
var _mouse := Vector2(-1000, -1000)


func _ready() -> void:
	name = "StructureHealth"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouseMotion).position


# 창이나 HUD가 먼저 사용한 클릭으로 뒤쪽 성벽이 선택되지 않도록 한다.
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if not _can_click():
		return
	_mouse = get_global_transform_with_canvas().affine_inverse() * event.position
	scan(_mouse)
	if not is_instance_valid(hovered) or hovered is Gate3D:
		return
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null and hud.has_method("select_structure"):
		hud.select_structure(hovered)
		get_viewport().set_input_as_handled()


func _can_click() -> bool:
	var sel := get_tree().get_first_node_in_group("world_selection_3d")
	if sel != null and sel.has_method("can_handle_world_click"):
		return sel.can_handle_world_click()
	var time := get_node_or_null("/root/GameTime")
	return time != null and time.get_phase() == time.Phase.DAY


var _seen := []


## 카메라나 마우스가 움직이면 바로, 아니면 여섯 화면마다 다시 그린다(성벽 84구간을 매 화면 훑던 것, 2026-12-25).
func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var now := [cam.global_transform, cam.size, _mouse, size] if cam != null else []
	if now != _seen or Engine.get_process_frames() % 6 == 0:
		_seen = now
		queue_redraw()


static func ratio_of(node: Node) -> float:
	if node is Gate3D:
		return float((node as Gate3D).current_hp) / maxf((node as Gate3D).max_hp, 1)
	return float(SiegeTarget3D.current_hp(node)) / maxf(SiegeTarget3D.max_hp(node), 1)


static func is_down(node: Node) -> bool:
	return (node as Gate3D).is_breached() if node is Gate3D else SiegeTarget3D.is_destroyed(node)


static func name_of(node: Node) -> String:
	if node is Gate3D:
		var title := DefensePosts3D.gate_name((node as Gate3D).get_direction())
		return title if not title.is_empty() else "성문"
	if node.is_in_group(TorchPost3D.GROUP):
		return "횃불대"
	if SiegeTarget3D.can_upgrade_wall(node):
		return "목책" if SiegeTarget3D.can_reinforce(node) else "강화 목책"
	return "돌 성벽"


func _draw() -> void:
	for bar in scan(_mouse):
		_bar(bar[0], bar[1], bar[2])
	if hovered != null:
		_tooltip(hovered)


## 화면에 띄울 체력 바([화면 위치, 비율, 무너짐])를 모으고, mouse 아래의 구간·성문을 hovered로 정한다.
func scan(mouse: Vector2) -> Array:
	var out := []
	hovered = null
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return out
	var best := INF
	var screen := Rect2(Vector2(-40, -40), get_viewport_rect().size + Vector2(80, 80))
	for seg in get_tree().get_nodes_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP):
		var n := seg as Node3D
		if n == null or not n.is_inside_tree() or not n.is_visible_in_tree():
			continue
		var st: Dictionary = TownWall3D.STYLES.get(str(n.get_meta("wall_style", "palisade")), TownWall3D.STYLES["palisade"])
		var h := float(st["wall_h"]) * float(n.get_meta("wall_scale", FortressLayout3D.BUILDING_SCALE))
		var top := n.global_position + Vector3.UP * (h + 0.8)
		if cam.is_position_behind(top):
			continue
		var p := cam.unproject_position(top)
		if not screen.has_point(p):
			continue
		var half := float(n.get_meta("wall_length", 12.0)) / 2.0
		var ax := n.global_transform.basis.x.normalized() * half
		var a := cam.unproject_position(n.global_position - ax + Vector3.UP * h * 0.5)
		var b := cam.unproject_position(n.global_position + ax + Vector3.UP * h * 0.5)
		var d := _seg_dist(mouse, a, b)
		if d < HOVER_PX and d < best:
			best = d
			hovered = n
		var r := ratio_of(n)
		if r < 0.999 or is_down(n):
			out.append([p, r, is_down(n)])
	for g in get_tree().get_nodes_in_group("gates_3d"):
		var gate := g as Gate3D
		if gate == null or not gate.is_inside_tree():
			continue
		var top := gate.global_position + Vector3.UP * GATE_TOP
		if cam.is_position_behind(top):
			continue
		var p := cam.unproject_position(top)
		if not screen.has_point(p):
			continue
		var d := mouse.distance_to(cam.unproject_position(gate.global_position + Vector3.UP * 3.0))
		if d < GATE_HOVER_PX and d < best:
			best = d
			hovered = gate
		var r := ratio_of(gate)
		if r < 0.999 or gate.is_breached():
			out.append([p, r, gate.is_breached()])
	# 2026-11-23 횃불대: 마우스를 올리면 체력, 꺼지거나 다치면 막대.
	for t in get_tree().get_nodes_in_group(TorchPost3D.GROUP):
		var torch := t as Node3D
		if torch == null or not torch.is_inside_tree():
			continue
		var top := torch.global_position + Vector3.UP * TORCH_TOP
		if cam.is_position_behind(top):
			continue
		var p := cam.unproject_position(top)
		if not screen.has_point(p):
			continue
		var d := mouse.distance_to(cam.unproject_position(torch.global_position + Vector3.UP * 1.6))
		if d < TORCH_HOVER_PX and d < best:
			best = d
			hovered = torch
		var r := ratio_of(torch)
		if r < 0.999 or is_down(torch):
			out.append([p, r, is_down(torch)])
	return out


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _bar(center: Vector2, r: float, down: bool) -> void:
	var rect := Rect2(center - Vector2(BAR_W / 2.0, BAR_H / 2.0), Vector2(BAR_W, BAR_H))
	draw_rect(rect.grow(1.0), Color(0, 0, 0, 0.75))
	if down:
		draw_rect(rect, Color(0.25, 0.06, 0.05, 0.9))
		draw_line(rect.position, rect.end, BAD, 2.0)
		draw_line(Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.position.y), BAD, 2.0)
		return
	draw_rect(rect, Color(0.15, 0.15, 0.15, 0.9))
	var col := OK if r > 0.6 else (WARN if r > 0.3 else BAD)
	draw_rect(Rect2(rect.position, Vector2(BAR_W * clampf(r, 0.0, 1.0), BAR_H)), col)


## 알림이나 명령 위에 성벽 설명이 덧그려지지 않게 포인터 주위의 빈 곳을 찾는다.
func _tooltip_rect(at: Vector2, extent: Vector2) -> Rect2:
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	var pc := hud != null and hud.has_method("covered")
	if pc and (hud._modal_open() or hud.covered(Rect2(at, Vector2.ONE))):
		return Rect2()
	var bounds := Rect2(Vector2.ZERO, size).grow(-3)
	var alerts := Rect2()
	if pc and is_instance_valid(hud.events) and hud.events.is_visible_in_tree() and hud.events.size.y > 0:
		alerts = hud.events.get_global_rect()
	for y in [at.y + 14, at.y - extent.y - 10]:
		for x in [at.x + 18, at.x - extent.x - 12]:
			var r := Rect2(Vector2(x, y), extent)
			if bounds.encloses(r) and not r.intersects(alerts) and not (pc and hud.covered(r)):
				return r
	return Rect2()


func _tooltip(node: Node3D) -> void:
	var font := get_theme_default_font()
	var title := name_of(node)
	var line := ("꺼짐" if node.is_in_group(TorchPost3D.GROUP) else "무너짐") if is_down(node) and not node is Gate3D else ("뚫림" if is_down(node) else "")
	if line == "":
		var hp: int = (node as Gate3D).current_hp if node is Gate3D else SiegeTarget3D.current_hp(node)
		var mx: int = (node as Gate3D).max_hp if node is Gate3D else SiegeTarget3D.max_hp(node)
		line = "체력 %d / %d" % [hp, mx]
	var hint := "클릭으로 수리·업그레이드" if not node is Gate3D and _can_click() else ""
	var w := maxf(font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
	if not hint.is_empty():
		w = maxf(w, font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x)
	var r := _tooltip_rect(_mouse, Vector2(maxf(w + 24, 130.0), 64.0 if hint != "" else 48.0))
	if not r.has_area():
		return
	draw_rect(r, PLATE)
	draw_rect(r, EDGE, false, 1.0)
	draw_string(font, r.position + Vector2(10, 20), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ACCENT)
	var ratio := ratio_of(node)
	draw_string(font, r.position + Vector2(10, 39), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, BAD if is_down(node) else (TEXT if ratio > 0.3 else BAD))
	if hint != "":
		draw_string(font, r.position + Vector2(10, 56), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MUTED)
