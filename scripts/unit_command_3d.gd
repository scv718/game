extends Node
class_name UnitCommand3D

## 밤 전투 유닛 지휘 (2026-11-06 사용자 요청).
## "스타크래프트처럼 골라서 부리되, 움직임은 림월드 전투 정도로."
##
## 선택
##   - 좌클릭: 유닛 하나(부대 병사를 누르면 그 부대 전체). 빈 땅 클릭 = 선택 해제.
##   - 좌드래그: 상자 안 유닛 모두. Shift를 누르고 있으면 기존 선택에 더한다(클릭은 넣고 빼기).
##   - 더블클릭: 화면 안의 같은 종류(같은 직업 정예 / 부대 병사 전체) 모두.
##   - Ctrl+1~5: 지금 선택을 부대 번호로 저장, 1~5: 불러오기(같은 번호 두 번이면 카메라 이동).
## 명령(선택이 있을 때)
##   - 우클릭 땅: 이동해 그 자리를 지킨다(징집). 여럿이면 클릭 지점 둘레로 대형을 짓는다.
##   - Shift+우클릭 드래그: 드래그한 선을 따라 한 줄로 선다.
##   - 우클릭 적: 그 적을 쫓아가 공격.
##   - R 징집/해제, F 자유 사격 켜기/끄기, H 정지(그 자리 지키기), Esc 선택 해제.
## 낮에는 유닛이 없으므로 아무것도 하지 않는다. 다른 명령 모드(집중·지점 집결)가 켜져 있으면 비켜 준다.

signal selection_changed
signal units_selected
signal order_issued

## 2026-11-15 사용자 결정: 우클릭 이동·공격과 징집 단축키(R/F/H)는 쓰지 않는다(스타식 컨트롤 싸움 금지).
## 용병 명령은 HUD의 집결(이동)·퇴각·퇴각 지점·공격(적 또는 지점)만. 선택(좌클릭·드래그·부대 번호)은 유지.
## 2026-11-18 사용자: 우클릭 봉인은 플레이할 때 불쾌하다 → 우클릭 이동·공격(드래그=줄 대형)을 되살린다.
## 징집 단축키(R/F/H)는 그대로 끈다.
const RIGHT_CLICK_ORDERS := true
const HOTKEY_ORDERS := false

const PICK_PX := 30.0
const DRAG_PX := 8.0
const GATE_PICK_PX := 60.0
const FORMATION_SPACING := UnitSpacing3D.SAME_GAP
const FORMATION_ROW := 5
const RING_GREEN := Color(0.45, 1.0, 0.45)
const RING_GOLD := Color(1.0, 0.82, 0.3)

enum TargetOrder { NONE, RALLY, ATTACK }

var selected: Array = []
var groups := {}
var target_order := TargetOrder.NONE
var _left_down := false
var _left_start := Vector2.ZERO
var _left_now := Vector2.ZERO
var _right_down := false
var _right_start := Vector2.ZERO
var _last_group := -1
var _last_group_time := 0.0
var _box: Panel = null
var _layer: CanvasLayer = null


func _ready() -> void:
	add_to_group("unit_command_3d")
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	_box = Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.45, 1.0, 0.45, 0.12)
	style.border_color = Color(0.45, 1.0, 0.45, 0.9)
	style.set_border_width_all(1)
	_box.add_theme_stylebox_override("panel", style)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.visible = false
	_layer.add_child(_box)
	_time().phase_changed.connect(func(_p, _d): if not UnitCommand3D.battle_on(get_tree()): clear_selection())


# ── 조회 ─────────────────────────────────────────────────────

func _time() -> Node:
	return get_node("/root/GameTime")


## 2026-12-11 사용자: 아침에 적이 남아 있으면 유닛 지휘도 밤처럼 그대로 쓴다. 밤이거나 남은 적과 싸우는 중인가.
static func battle_on(tree: SceneTree) -> bool:
	var time := tree.root.get_node("GameTime")
	if time.get_phase() == time.Phase.NIGHT:
		return true
	var spawner := tree.get_first_node_in_group("first_encounter_spawner_3d")
	return spawner != null and spawner.has_lingering()


func active() -> bool:
	if not UnitCommand3D.battle_on(get_tree()):
		return false
	var roster := get_tree().get_first_node_in_group("mercenary_roster_3d")
	if roster != null and (roster.is_move_order_active() or roster.is_focus_mode_active() or roster.retreat_pick_active):
		return false
	return true


func units() -> Array:
	return get_tree().get_nodes_in_group("mercenaries_3d").filter(func(a): return is_instance_valid(a) and a.alive and SquadRoster3D.commandable_actor(get_tree(), a))


func _camera() -> Camera3D:
	var ctl := get_tree().get_first_node_in_group("camera_controller_3d")
	return ctl.get_camera() if ctl != null and ctl.has_method("get_camera") else null


## 화면에서 유닛 몸통 위치. 카메라가 거의 내려다봐서 몸은 발밑에서 화면 위쪽(-Z)으로 서 있다.
func screen_pos(unit: Node3D) -> Vector2:
	var cam := _camera()
	if cam == null:
		return Vector2.INF
	return cam.unproject_position(unit.global_position + Vector3(0, 0.5, -1.2))


func unit_at(pos: Vector2, pool: Array) -> Node3D:
	var best: Node3D = null
	var best_d := PICK_PX
	for u in pool:
		var d := screen_pos(u).distance_to(pos)
		if d < best_d:
			best_d = d
			best = u
	return best


func enemy_at(pos: Vector2) -> Node3D:
	return unit_at(pos, get_tree().get_nodes_in_group("enemies_3d").filter(func(e): return is_instance_valid(e) and e.alive))


## 화면 좌표 근처의 성문(무너지지 않은 것). 성문은 크므로 고르는 반경을 넓게 잡는다.
func gate_at(pos: Vector2) -> Node3D:
	var cam := _camera()
	if cam == null:
		return null
	var best: Node3D = null
	var best_d := GATE_PICK_PX
	for g in get_tree().get_nodes_in_group("gates_3d"):
		if not is_instance_valid(g) or (g.has_method("is_breached") and g.is_breached()):
			continue
		var d := cam.unproject_position(g.global_position + Vector3(0, 1.0, 0)).distance_to(pos)
		if d < best_d:
			best_d = d
			best = g
	return best


## 부대 병사·부대장이면 그 부대 전원으로 넓힌다.
func _expand_squads(list: Array) -> Array:
	var out: Array = []
	var squads := get_tree().get_first_node_in_group("squad_roster_3d")
	for u in list:
		if u.has_meta("squad_id") and squads != null:
			for a in squads.get_actors(String(u.get_meta("squad_id"))):
				if not a in out:
					out.append(a)
		elif not u in out:
			out.append(u)
	return out


func _kind(u: Node) -> String:
	if u.has_meta("squad_id"):
		return "squad"
	var data = u.get("merc_data")
	return "elite_%d" % (data.merc_class if data != null else 0)


# ── 선택 ─────────────────────────────────────────────────────

func select(list: Array, add := false) -> void:
	var next: Array = selected.duplicate() if add else []
	for u in _expand_squads(list):
		if not u in next:
			next.append(u)
	_set_selection(next)


func toggle(unit: Node3D) -> void:
	var group := _expand_squads([unit])
	if group.all(func(u): return u in selected):
		_set_selection(selected.filter(func(u): return not u in group))
	else:
		select(group, true)


func select_box(rect: Rect2, add := false) -> void:
	select(units().filter(func(u): return rect.has_point(screen_pos(u))), add)


func select_same_kind(unit: Node3D) -> void:
	var kind := _kind(unit)
	var view := get_viewport().get_visible_rect()
	select(units().filter(func(u): return _kind(u) == kind and view.has_point(screen_pos(u))))


func clear_selection() -> void:
	_set_selection([])


func _set_selection(next: Array) -> void:
	var changed := next != selected
	cancel_target_order()
	for u in selected:
		if is_instance_valid(u) and not u in next:
			_ring(u, false)
	selected = next
	for u in selected:
		_ring(u, true)
	selection_changed.emit()
	if changed and not selected.is_empty():
		units_selected.emit()


func alive_selected() -> Array:
	var keep := selected.filter(func(u): return is_instance_valid(u) and u.alive and SquadRoster3D.commandable_actor(get_tree(), u))
	if keep.size() != selected.size():
		selected = keep
		if selected.is_empty():
			cancel_target_order()
		selection_changed.emit()
	return selected


func save_group(n: int) -> void:
	groups[n] = alive_selected().duplicate()


func recall_group(n: int) -> void:
	var list: Array = (groups.get(n, []) as Array).filter(func(u): return is_instance_valid(u) and u.alive)
	var now := Time.get_ticks_msec() / 1000.0
	if n == _last_group and now - _last_group_time < 0.4 and not list.is_empty():
		var ctl := get_tree().get_first_node_in_group("camera_controller_3d")
		if ctl != null:
			var c := Vector3.ZERO
			for u in list:
				c += u.global_position
			ctl.position = Vector3(c.x / list.size(), ctl.position.y, c.z / list.size())
	_last_group = n
	_last_group_time = now
	_set_selection(list)


# ── 명령 ─────────────────────────────────────────────────────

## 선택한 유닛을 point 둘레 대형으로 보낸다. facing = 대형이 바라볼 방향(없으면 무리 중심→목적지).
func order_move(point: Vector3, facing := Vector3.ZERO, attack := false) -> void:
	var list := alive_selected()
	if list.is_empty():
		return
	if facing == Vector3.ZERO:
		var c := Vector3.ZERO
		for u in list:
			c += u.global_position
		facing = point - c / list.size()
	facing.y = 0.0
	facing = facing.normalized() if facing.length_squared() > 0.01 else Vector3.FORWARD
	var spots := formation(point, facing, list.size())
	_assign(list, spots, attack)
	order_issued.emit()
	_marker(point, Color(1.0, 0.3, 0.25) if attack else RING_GOLD)


## 드래그한 선(a→b)을 따라 한 줄로 세운다.
func order_line(a: Vector3, b: Vector3) -> void:
	var list := alive_selected()
	if list.is_empty():
		return
	var center := a.lerp(b, 0.5)
	var drag := WorldCoords3D.flatten(b - a)
	if drag.is_zero_approx():
		order_move(center)
		return
	var span := maxf(drag.length(), FORMATION_SPACING * (list.size() - 1))
	var half_line := drag.normalized() * span * 0.5
	var spots: Array = []
	for i in list.size():
		var t := 0.5 if list.size() == 1 else float(i) / float(list.size() - 1)
		spots.append(center + half_line * (2.0 * t - 1.0))
	_assign(list, spots)
	order_issued.emit()
	_marker(center, RING_GOLD)


func order_attack(enemy: Node3D) -> void:
	var list := alive_selected()
	for u in list:
		u.order_attack(enemy)
	if not list.is_empty():
		order_issued.emit()
	_marker(enemy.global_position, Color(1.0, 0.3, 0.25))


func order_hold() -> void:
	var list := alive_selected()
	for u in list:
		u.order_hold()
	if not list.is_empty():
		order_issued.emit()


## 하나라도 징집 안 됐으면 전부 징집, 전부 징집돼 있으면 전부 해제.
func toggle_draft() -> void:
	var list := alive_selected()
	var on := list.any(func(u): return not u.drafted)
	for u in list:
		if on:
			u.order_hold()
		else:
			u.set_drafted(false)
	_refresh_rings()
	selection_changed.emit()
	if not list.is_empty():
		order_issued.emit()


func toggle_fire() -> void:
	var list := alive_selected()
	var on := list.any(func(u): return not u.fire_at_will)
	for u in list:
		u.set_fire_at_will(on)
	selection_changed.emit()
	if not list.is_empty():
		order_issued.emit()


## 대형 자리: 바라보는 방향에 가로로 FORMATION_ROW명씩 줄을 세운다(첫 줄이 point).
static func formation(point: Vector3, facing: Vector3, count: int) -> Array:
	var side := Vector3(-facing.z, 0.0, facing.x)
	var out: Array = []
	for i in count:
		var row := i / FORMATION_ROW
		var in_row := mini(FORMATION_ROW, count - row * FORMATION_ROW)
		var col := i % FORMATION_ROW
		var lateral := (float(col) - float(in_row - 1) / 2.0) * FORMATION_SPACING
		out.append(point + side * lateral - facing * (row * FORMATION_SPACING))
	return out


## 가까운 유닛부터 가까운 자리를 고른다(서로 엇갈려 지나가지 않게).
func _assign(list: Array, spots: Array, attack := false) -> void:
	var free := spots.duplicate()
	var order := list.duplicate()
	var centroid := Vector3.ZERO
	for s in spots:
		centroid += s
	centroid /= spots.size()
	order.sort_custom(func(x, y): return x.global_position.distance_to(centroid) < y.global_position.distance_to(centroid))
	for u in order:
		var best := 0
		for k in free.size():
			if u.global_position.distance_to(free[k]) < u.global_position.distance_to(free[best]):
				best = k
		if attack:
			u.attack_move_to(free[best])
		else:
			u.order_move(free[best])
		free.remove_at(best)
	_refresh_rings()
	selection_changed.emit()


# ── 입력 ─────────────────────────────────────────────────────

func begin_target_order(attack: bool) -> bool:
	if not active() or alive_selected().is_empty():
		return false
	target_order = TargetOrder.ATTACK if attack else TargetOrder.RALLY
	_left_down = false
	_right_down = false
	_box.hide()
	return true


func cancel_target_order() -> void:
	target_order = TargetOrder.NONE


## Esc: 선택이 있으면 선택만 풀고 메뉴는 열지 않는다(림월드처럼 선택이 없을 때만 메뉴).
func _input(event: InputEvent) -> void:
	var options := get_tree().get_first_node_in_group("options_menu")
	if options != null and (options.visible or options._other_window() != null):
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE 			and active() and not alive_selected().is_empty():
		if target_order != TargetOrder.NONE:
			cancel_target_order()
		else:
			clear_selection()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not active():
		_left_down = false
		_box.visible = false
		return
	if event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventMouseMotion and _left_down:
		_left_now = event.position
		if _left_now.distance_to(_left_start) > DRAG_PX:
			_box.visible = true
			var r := Rect2(_left_start, Vector2.ZERO).expand(_left_now)
			_box.position = r.position
			_box.size = r.size
	elif event is InputEventKey and event.pressed and not event.echo:
		_key(event)


func _mouse_button(event: InputEventMouseButton) -> void:
	if target_order != TargetOrder.NONE:
		if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			cancel_target_order()
			get_viewport().set_input_as_handled()
			return
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_apply_target_order(event.position)
			get_viewport().set_input_as_handled()
			return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if event.double_click:
				var u := unit_at(event.position, units())
				if u != null:
					select_same_kind(u)
					get_viewport().set_input_as_handled()
					return
			_left_down = true
			_left_start = event.position
			_left_now = event.position
			get_viewport().set_input_as_handled()
		elif _left_down:
			_left_down = false
			_box.visible = false
			if event.position.distance_to(_left_start) > DRAG_PX:
				select_box(Rect2(_left_start, Vector2.ZERO).expand(event.position), event.shift_pressed)
			else:
				var u := unit_at(event.position, units())
				if u == null:
					if not event.shift_pressed:
						clear_selection()
						# 밤에는 건물 선택이 꺼져 있으므로 성문은 여기서 골라 열기/닫기 창을 띄운다.
						var gate := gate_at(event.position)
						var hud := get_tree().get_first_node_in_group("command_hud_3d")
						if gate != null and hud != null and hud.has_method("select_gate"):
							hud.select_gate(gate)
				elif event.shift_pressed:
					toggle(u)
				else:
					select([u])
			get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_RIGHT and not alive_selected().is_empty() and RIGHT_CLICK_ORDERS:
		if event.pressed:
			_right_down = true
			_right_start = event.position
		elif _right_down:
			_right_down = false
			var enemy := enemy_at(_right_start)
			var ctl := get_tree().get_first_node_in_group("camera_controller_3d")
			if enemy != null:
				order_attack(enemy)
			elif ctl != null:
				var a: Vector3 = ctl.ground_point_from_screen(_right_start)
				var b: Vector3 = ctl.ground_point_from_screen(event.position)
				if a != Vector3.INF and b != Vector3.INF and event.position.distance_to(_right_start) > DRAG_PX * 2.0 and alive_selected().size() > 1:
					order_line(a, b)
				elif a != Vector3.INF:
					order_move(a)
		get_viewport().set_input_as_handled()


func _apply_target_order(screen: Vector2) -> void:
	var attack := target_order == TargetOrder.ATTACK
	if attack:
		var enemy := enemy_at(screen)
		if enemy != null:
			cancel_target_order()
			order_attack(enemy)
			return
	var controller := get_tree().get_first_node_in_group("camera_controller_3d")
	if controller != null:
		var point: Vector3 = controller.ground_point_from_screen(screen)
		if point != Vector3.INF:
			cancel_target_order()
			order_move(point, Vector3.ZERO, attack)


func _key(event: InputEventKey) -> void:
	var has := not alive_selected().is_empty()
	if event.keycode >= KEY_1 and event.keycode <= KEY_5 and not event.alt_pressed:
		var n := event.keycode - KEY_0
		if event.ctrl_pressed:
			if has:
				save_group(n)
		else:
			recall_group(n)
		get_viewport().set_input_as_handled()
	elif not has:
		return
	elif not HOTKEY_ORDERS:
		return   # 징집(R)·사격(F)·정지(H)도 끈다: 명령은 HUD의 집결·퇴각·퇴각 지점·공격 버튼으로만
	elif event.keycode == KEY_R:
		toggle_draft()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_F:
		toggle_fire()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_H:
		order_hold()
		get_viewport().set_input_as_handled()


# ── 표시 ─────────────────────────────────────────────────────

func _process(_delta: float) -> void:
	if not selected.is_empty():
		alive_selected()


func _refresh_rings() -> void:
	for u in selected:
		if is_instance_valid(u):
			_ring(u, true)


## 발밑 선택 고리: 초록 = 선택, 금색 = 징집(명령 대기).
func _ring(u: Node3D, on: bool) -> void:
	var ring := u.get_node_or_null("SelectRing") as MeshInstance3D
	if not on:
		if ring != null:
			ring.queue_free()
		return
	if ring == null:
		ring = MeshInstance3D.new()
		ring.name = "SelectRing"
		var mesh := TorusMesh.new()
		mesh.inner_radius = 0.75
		mesh.outer_radius = 0.95
		mesh.rings = 24
		ring.mesh = mesh
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring.material_override = mat
		ring.position = Vector3(0, 0.08, 0)
		ring.scale = Vector3(1.0, 0.15, 1.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		u.add_child(ring)
	(ring.material_override as StandardMaterial3D).albedo_color = RING_GOLD if u.drafted else RING_GREEN


func _marker(point: Vector3, color: Color) -> void:
	var world := get_tree().get_first_node_in_group("world3d")
	if world == null:
		return
	var ring := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.9
	mesh.outer_radius = 1.2
	ring.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	ring.material_override = mat
	ring.name = "OrderMarker"
	world.add_child(ring)
	ring.global_position = point + Vector3(0, 0.15, 0)
	ring.scale = Vector3(1.0, 0.2, 1.0)
	var tween := ring.create_tween()
	tween.tween_property(ring, "scale", Vector3(0.3, 0.2, 0.3), 0.6)
	tween.tween_callback(ring.queue_free)
