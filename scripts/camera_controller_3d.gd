extends Node3D
class_name CameraController3D

## TASK-3D-001-3 Orthographic Camera3D Pan / Zoom / Screen-to-World.
## 기존 camera_controller(Node2D + Camera2D)의 관리 조작을 고정 사선 Top-down
## Orthographic Camera3D로 이전한다. 기존 2D 컨트롤러는 reference로 유지한다(LOCK 12).
##
## - 낮과 밤, 건설 배치 모두 같은 수동 시점을 유지한다.
## - WASD = XZ camera pan. 속도는 logical px/s로 export하고 WorldCoords3D.PX_TO_UNIT으로
##   변환해 적용한다(기존 2D pan 감각 비율 보존, 파편적 하드코딩 금지 규칙 준수).
## - Mouse Wheel = orthographic size 기반 zoom. zoom 값은 기존 2D 배율 의미를 유지한다
##   (값이 클수록 확대). size = 화면 높이(unit 환산) / zoom 이므로 zoom=1에서 세로 가시
##   범위가 기존 2D zoom 1.0과 동일하다.
## - 최소/최대 zoom clamp + World boundary clamp. bounds는 WorldCoords3D 단일 소스를 사용.
## - Screen mouse position -> 3D ground/world ray 변환을 제공한다(Interaction3D 001-4 소비).
## - 월드 우클릭은 먼저 클릭과 드래그를 구분한다. 휠은 GUI 처리 이후에 받는다.
## - DAY/NIGHT zoom policy(phase_changed 구독)를 유지해 Tactical Migration(CMB-001-2)에서
##   재사용 가능하다.

signal view_pitch_changed

const GROUND_Y := WorldCoords3D.GROUND_Y

## 카메라 pivot과 Camera3D의 거리(unit). orthographic 투영에서 거리는 화면 크기에
## 영향 없이 near/far 클리핑 여유만 결정한다.
const CAMERA_DISTANCE := 1400.0   # 2026-11-15: 서쪽 거대 포탈 판(출현 지점보다 ~800 남쪽에 섬)이 근평면에 잘리지 않게

## focus_area가 영역 세로에 더하는 여유 배율.
const FOCUS_MARGIN := 1.2
var _previous_west_limit := -INF

## F6은 지면 초점과 줌을 유지하고 씬의 기본 각도로 복귀한다.
@export var pitch_degrees: float = -38.0
@export var yaw_degrees: float = 0.0
## 기본 사선 각도와 건물 배치 각도. 서쪽 균열 정렬에서 두 export 이름을 참조한다.
@export var day_pitch_degrees: float = -38.0
@export var night_pitch_degrees: float = -85.0
@export var pitch_transition_speed: float = 2.5

## 마을과 전장은 화면 높이에 관계없이 같은 월드 범위를 보여 준다.
const DAY_SIZE := 195.0
const NIGHT_SIZE := 165.0
const BUILD_SIZE := 210.0   # 건물을 놓을 때는 성벽 앞까지 넓게 본다
const FAR_SIZE := 290.0   # 두 문의 도시 전체가 한 화면에 들어오는 크기
const NEAR_SIZE := 84.0
## 싸움터를 멀리서 볼 때만 병력과 적의 그림을 키운다. UNIT_NEAR보다 가까우면 건물과 맞춘 제 크기다. 판정은 그대로다.
const UNIT_NEAR := 110.0
const UNIT_NIGHT := 1.35
const UNIT_MAX := 1.6
const WHEEL_REFERENCE_HEIGHT := 1080.0

## 기존 입력·검사에서 쓰는 배율은 현재 뷰포트에 맞춰 환산한다.
var day_zoom: float:
	get: return _zoom_for_size(DAY_SIZE)
var night_zoom: float:
	get: return _zoom_for_size(NIGHT_SIZE)
@export var zoom_transition_speed: float = 3.0

## DAY 일반 camera pan 속도(logical px/s). PX_TO_UNIT으로 unit 변환해 적용한다.
## 2026-11-05 사용자: 옆 이동이 너무 느림 → 기본 속도 배율.
const PAN_SPEED_SCALE := 1.8
const PAN_REFERENCE_ZOOM := 2.0  # 기존 이동 속도 기준
@export var day_pan_speed: float = 480.0

## NIGHT tactical pan 속도(logical px/s).
@export var night_pan_speed: float = 480.0

## 원정 전용 카메라의 배율·휠은 기존 규칙을 유지한다.
var min_zoom: float:
	get: return 0.15 if _focus_active else _zoom_for_size(FAR_SIZE)
var max_zoom: float:
	get: return 3.0 if _focus_active else _zoom_for_size(NEAR_SIZE)
var wheel_zoom_step: float:
	get: return 0.1 if _focus_active else 0.1 * get_viewport().get_visible_rect().size.y / WHEEL_REFERENCE_HEIGHT

## RTS-style edge scrolling. Values are viewport pixels and share the same
## speed policy as keyboard panning.
@export var edge_scroll_enabled := true
@export_range(4.0, 64.0, 1.0) var edge_scroll_margin := 20.0

var _night_mode := false
var _unit_scale := 1.0
var _target_size := DAY_SIZE
var _focus_zoom := 1.0
var _zoom_target: float:
	get: return _focus_zoom if _focus_active else _zoom_for_size(_target_size)
	set(value):
		if _focus_active:
			_focus_zoom = clampf(value, min_zoom, max_zoom)
		else:
			_target_size = clampf(_ortho_size_for_zoom(value), NEAR_SIZE, FAR_SIZE)
var _anchor_build_zoom := false
var _cursor := Vector2.INF
var _pitch_target := -38.0
var _camera: Camera3D = null
## 별도 공간(던전 arena 등)을 보여주는 동안의 pan 범위. 비어 있으면 world bounds를 쓴다.
var _focus_bounds := AABB()
var _focus_active := false
var _pre_focus_position := Vector3.ZERO


## 오른쪽 버튼의 월드 입력은 놓을 때까지 보류한다. 짧은 클릭만 기존
## _unhandled_input 순서로 전달해 건설·목표 취소와 명령의 우선순위를 유지한다.
const DRAG_PIXELS := 8.0
const YAW_PER_PIXEL := 0.25
const PITCH_PER_PIXEL := 0.18
const LOW_PITCH := -28.0
const HIGH_PITCH := -70.0
var _initial_yaw: float
var _world_angles: Vector2
var _right_press: InputEventMouseButton
var _last_drag: Vector2
var _rotating := false
var _formation := false
var _sending_click := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("camera_controller_3d")
	_camera = $Camera3D
	_camera.make_current()
	_initial_yaw = yaw_degrees
	get_window().focus_exited.connect(_cancel_drag)
	get_window().mouse_exited.connect(_cancel_drag)
	get_viewport().size_changed.connect(_cancel_drag)
	GameTime.phase_changed.connect(_on_phase_changed)
	_apply_phase(GameTime.get_phase())
	_camera.size = _target_size
	_pitch_target = day_pitch_degrees
	pitch_degrees = _pitch_target
	_apply_fixed_orientation()
	_connect_build_mode.call_deferred()


## 2026-11-24 사용자: "건물 모드 들어가면 전장이랑 뷰 똑같이 만들어, 성벽 앞쪽에 설치를 못 해".
## 건물 배치 중에는 전장 카메라 설정을 쓰고, 나오면 평소 설정으로 돌아간다.
var _build_view := false
var _pre_build_size := DAY_SIZE


func _connect_build_mode() -> void:
	var placement := get_tree().get_first_node_in_group("building_placement_3d")
	if placement != null and placement.has_signal("mode_changed") 			and not placement.is_connected("mode_changed", set_build_view):
		placement.connect("mode_changed", set_build_view)


func set_build_view(active: bool) -> void:
	if _build_view == active:
		return
	_cancel_drag()
	_build_view = active
	if _focus_active:
		return
	_anchor_build_zoom = true
	if active:
		_pre_build_size = _target_size
		_target_size = BUILD_SIZE
	else:
		_target_size = NIGHT_SIZE if _night_mode else _pre_build_size


func is_build_view() -> bool:
	return _build_view


## 현재 Pitch/Yaw를 적용한다. pivot(이 노드)이 항상 화면 중심에 오도록
## Camera3D를 시선 반대 방향으로 CAMERA_DISTANCE만큼 띄운다. 지면 초점을 회전축으로 유지한다.
func _apply_fixed_orientation() -> void:
	var basis := Basis(Vector3.UP, deg_to_rad(yaw_degrees)) \
		* Basis(Vector3.RIGHT, deg_to_rad(pitch_degrees))
	_camera.basis = basis
	MercSprite3D.view_yaw = deg_to_rad(yaw_degrees)  # 8방향 그림은 화면 기준으로 고른다
	if not _focus_active:
		var extent_per_unit := _ground_half_extent_per_unit()
		var view_size := _world_view_rect().size
		var max_size := (view_size * 0.5) / extent_per_unit
		_camera.size = minf(_camera.size, minf(max_size.x, max_size.y))
	var distance := maxf(CAMERA_DISTANCE, _camera.size / maxf(tan(deg_to_rad(absf(pitch_degrees))), 0.2))
	_camera.position = basis * Vector3(0.0, 0.0, distance)


## zoom 배율 -> orthographic size(unit). viewport 세로 px를 unit 환산한 값이 기준이라
## zoom=1일 때 세로 가시 범위가 기존 2D zoom 1.0의 px 높이와 일치한다.
func _ortho_size_for_zoom(zoom_value: float) -> float:
	var viewport_height_px := get_viewport().get_visible_rect().size.y
	var base_height_units := viewport_height_px * WorldCoords3D.PX_TO_UNIT
	return base_height_units / maxf(zoom_value, 0.0001)


func _zoom_for_size(size: float) -> float:
	return get_viewport().get_visible_rect().size.y * WorldCoords3D.PX_TO_UNIT / size


func show_world_view(battle: bool, deployment: bool, immediate: bool) -> void:
	if _focus_active or _build_view:
		return
	_anchor_build_zoom = false
	_target_size = NIGHT_SIZE if battle else (FAR_SIZE if deployment else DAY_SIZE)
	if immediate:
		_camera.size = _target_size
		_apply_fixed_orientation()


func _cancel_drag() -> void:
	_right_press = null
	_rotating = false
	_formation = false


func _world_input_blocked() -> bool:
	if _focus_active or not _camera.current or get_tree().paused or _is_map_overlay_open():
		return true
	var board := get_tree().get_first_node_in_group("operations_board_3d") as Control
	if board != null and board.is_visible_in_tree():
		return true
	var options := get_tree().get_first_node_in_group("options_menu")
	if options != null and options.has_method("_other_window"):
		var window = options._other_window()
		var hud := get_tree().get_first_node_in_group("command_hud_3d")
		if window != null and (hud == null or window != hud.context_panel):
			return true
	return false


func _set_angles(yaw: float, pitch: float) -> void:
	yaw_degrees = wrapf(yaw, -180.0, 180.0)
	pitch_degrees = pitch
	_pitch_target = pitch
	_apply_fixed_orientation()
	if not _focus_active:
		_clamp_position(position, _world_pan_rect())
		_previous_west_limit = -INF
	view_pitch_changed.emit()


func _drag_to(point: Vector2) -> void:
	var pixels := get_viewport().get_screen_transform().basis_xform(point - _last_drag)
	if not _rotating and pixels.length() < DRAG_PIXELS:
		return
	_anchor_build_zoom = false
	_rotating = true
	_last_drag = point
	if not _formation:
		_set_angles(yaw_degrees - pixels.x * YAW_PER_PIXEL,
			clampf(pitch_degrees - pixels.y * PITCH_PER_PIXEL, HIGH_PITCH, LOW_PITCH))


func _input(event: InputEvent) -> void:
	if _sending_click or not event is InputEventMouse:
		return
	_cursor = event.position
	if event is InputEventMouseMotion and _right_press != null:
		if not (event.button_mask & MOUSE_BUTTON_MASK_RIGHT) or _world_input_blocked() or not get_viewport().get_visible_rect().has_point(_cursor):
			_cancel_drag()
			return
		_drag_to(_cursor)
		if _rotating:
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_RIGHT:
		return
	var viewport := get_viewport()
	if event.pressed:
		_cancel_drag()
		if _world_input_blocked():
			return
		# 입력을 부모에 넘기는 HUD도 뒤쪽 부대에 명령을 보내면 안 된다.
		if _is_pointer_over_ui() or not viewport.get_visible_rect().has_point(_cursor):
			viewport.set_input_as_handled()
			return
		_right_press = event.duplicate()
		_last_drag = _cursor
		_formation = event.shift_pressed and _formation_units() != null
		viewport.set_input_as_handled()
	elif _right_press != null:
		if not event.canceled and not _world_input_blocked() and viewport.get_visible_rect().has_point(_cursor):
			_drag_to(_cursor)
			if not _is_pointer_over_ui():
				_finish_right(event)
		_cancel_drag()
		viewport.set_input_as_handled()


func _formation_units() -> UnitCommand3D:
	var units := get_tree().get_first_node_in_group("unit_command_3d") as UnitCommand3D
	if units == null or not units.RIGHT_CLICK_ORDERS or not units.active():
		return null
	if units.target_order != UnitCommand3D.TargetOrder.NONE or units.alive_selected().size() < 2:
		return null
	return units


func _finish_right(up: InputEventMouseButton) -> void:
	var start := _right_press.position
	if not _rotating:
		# 같은 뷰포트에서 원래 한 쌍만 재생한다. 취소 시 모드 변경으로 상태가 초기화될 수 있다.
		_sending_click = true
		get_viewport().push_input(_right_press, true)
		get_viewport().push_input(up, true)
		_sending_click = false
	elif _formation:
		var units := _formation_units()
		var a := ground_point_from_screen(start)
		var b := ground_point_from_screen(up.position)
		if units != null and a.is_finite() and b.is_finite() and not a.is_equal_approx(b):
			units.order_line(a, b)


## 건설 줌이 움직이는 동안 커서가 가리키던 지면을 같은 화면 위치에 둔다.
func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.0001)
	if _camera == null:
		return
	if absf(pitch_degrees - _pitch_target) > 0.01:
		pitch_degrees = lerpf(pitch_degrees, _pitch_target, clampf(pitch_transition_speed * delta, 0.0, 1.0))
		if absf(pitch_degrees - _pitch_target) <= 0.05:
			pitch_degrees = _pitch_target
		view_pitch_changed.emit()
	var target_size := _ortho_size_for_zoom(_focus_zoom) if _focus_active else _target_size
	var cursor := _cursor
	var anchor := Vector3.INF
	if _anchor_build_zoom and not _focus_active and not _is_pointer_over_ui() and get_viewport().get_visible_rect().has_point(cursor):
		anchor = ground_point_from_screen(cursor)
	var next_size := lerpf(_camera.size, target_size, clampf(zoom_transition_speed * delta, 0.0, 1.0))
	if absf(next_size - target_size) < 0.01:
		next_size = target_size
		_anchor_build_zoom = false
	_camera.size = next_size
	_apply_fixed_orientation()
	_size_units(delta)
	if anchor.is_finite():
		position += anchor - ground_point_from_screen(cursor)

	if _focus_active:
		_previous_west_limit = -INF
		return
	var bounds := _world_pan_rect()
	if is_finite(_previous_west_limit) and is_equal_approx(position.x, _previous_west_limit):
		position.x = bounds.position.x
	_clamp_position(position, bounds)
	_previous_west_limit = bounds.position.x


func unit_scale_for(size: float) -> float:
	return clampf(remap(size, UNIT_NEAR, NIGHT_SIZE, 1.0, UNIT_NIGHT), 1.0, UNIT_MAX)


func _size_units(delta: float) -> void:
	var battle := not _focus_active and not _build_view and UnitCommand3D.battle_on(get_tree())
	_unit_scale = move_toward(_unit_scale, unit_scale_for(_camera.size) if battle else 1.0, delta * 1.5)
	for group in [&"enemies_3d", &"mercenaries_3d"]:
		for unit in get_tree().get_nodes_in_group(group):
			var visual := unit.get_node_or_null(^"Visual") as Node3D
			if visual != null and not is_equal_approx(visual.scale.x, _unit_scale):
				visual.scale = Vector3.ONE * _unit_scale
				visual.set_meta(&"grow", _unit_scale)   # 전역 방향을 직접 정하는 모델이 읽는다


func _ground_half_extent_per_unit() -> Vector2:
	var basis := _camera.basis
	var right_on_ground := basis.x - basis.z * (basis.x.y / basis.z.y)
	var up_on_ground := basis.y - basis.z * (basis.y.y / basis.z.y)
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var horizontal := Vector2(right_on_ground.x, right_on_ground.z).abs() * aspect
	var vertical := Vector2(up_on_ground.x, up_on_ground.z).abs()
	var half_extent := (horizontal + vertical) * 0.5
	if _camera.keep_aspect == Camera3D.KEEP_WIDTH:
		return half_extent / aspect
	return half_extent


func _world_view_rect() -> Rect2:
	var bounds := WorldCoords3D.world_bounds_aabb()
	var corner := Vector2(WorldCoords3D.WEST_VIEW_EDGE_X, WorldCoords3D.NORTH_VIEW_EDGE_Z)
	return Rect2(corner, Vector2(bounds.end.x, bounds.end.z) - corner)


func _world_pan_rect() -> Rect2:
	var view := _world_view_rect()
	var half_extent := (_ground_half_extent_per_unit() * _camera.size).min(view.size * 0.5)
	var first := view.position + half_extent
	var last := view.end - half_extent
	# Keep the camera pivot inside the playable map even when its view reaches the pass backdrop.
	first.y = minf(last.y, maxf(first.y, -WorldCoords3D.WORLD_HALF_UNITS))
	return Rect2(first, last - first)


## WASD와 화면 가장자리로 화면 기준 이동을 한다.
func _physics_process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.0001)
	if _right_press != null or _is_map_overlay_open():
		return
	var pan_speed := night_pan_speed if _night_mode else day_pan_speed
	pan_speed *= GameSettings.camera_speed_multiplier
	var pan_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	pan_dir += _edge_scroll_direction()
	if pan_dir.length_squared() > 1.0:
		pan_dir = pan_dir.normalized()
	if pan_dir == Vector2.ZERO:
		return
	# 2026-11-05: 줌에 비례해 빠르게(멀리 볼수록 넓게 이동). 기준 줌(PAN_REFERENCE_ZOOM)에서 예전보다 1.8배.
	# Shift를 누르면 2배.
	var zoom_factor := PAN_REFERENCE_ZOOM / maxf(_current_zoom(), 0.0001)
	var boost := 2.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0
	var world_dir := Vector3(pan_dir.x, 0.0, pan_dir.y).rotated(Vector3.UP, deg_to_rad(yaw_degrees))
	pan_camera(world_dir * pan_speed * PAN_SPEED_SCALE * zoom_factor * boost * WorldCoords3D.PX_TO_UNIT * delta)


## 지금 화면 줌(정사영 크기에서 거꾸로 계산). 카메라가 없으면 목표 줌.
func _current_zoom() -> float:
	if _camera == null:
		return _zoom_target
	return _zoom_for_size(_camera.size)


func _edge_scroll_direction() -> Vector2:
	if not edge_scroll_enabled or DisplayServer.get_name() == "headless" or not get_window().has_focus():
		return Vector2.ZERO
	var viewport_size := get_viewport().get_visible_rect().size
	var mouse := get_viewport().get_mouse_position()
	return edge_scroll_direction_for_position(mouse, viewport_size)


func edge_scroll_direction_for_position(mouse: Vector2, viewport_size: Vector2) -> Vector2:
	if mouse.x < 0.0 or mouse.y < 0.0 or mouse.x > viewport_size.x or mouse.y > viewport_size.y:
		return Vector2.ZERO
	var direction := Vector2.ZERO
	if mouse.x <= edge_scroll_margin:
		direction.x = -1.0
	elif mouse.x >= viewport_size.x - edge_scroll_margin:
		direction.x = 1.0
	if mouse.y <= edge_scroll_margin:
		direction.y = -1.0
	elif mouse.y >= viewport_size.y - edge_scroll_margin:
		direction.y = 1.0
	return direction.normalized() if direction.length_squared() > 1.0 else direction


## 지정 offset(XZ)만큼 camera pivot을 이동하고 월드 경계로 clamp한다.
func pan_camera(offset: Vector3) -> void:
	var bounds := _world_pan_rect() if not _focus_active else Rect2(
		Vector2(_focus_bounds.position.x, _focus_bounds.position.z),
		Vector2(_focus_bounds.size.x, _focus_bounds.size.z))
	_clamp_position(position + offset, bounds)


func _clamp_position(desired: Vector3, bounds: Rect2) -> void:
	position = Vector3(
		clampf(desired.x, bounds.position.x, bounds.end.x),
		GROUND_Y,
		clampf(desired.z, bounds.position.y, bounds.end.y),
	)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F6 and not _world_input_blocked():
		_cancel_drag()
		_set_angles(_initial_yaw, day_pitch_degrees)
		get_viewport().set_input_as_handled()
		return
	if _is_map_overlay_open():
		return
	if event is InputEventMouseButton and event.pressed:
		# Left/Right click류는 STOP Control이 GUI 단계에서 소비하지만,
		# 휠 이벤트는 Godot 4에서 Control 위에서도 unhandled로 통과하므로
		# 포인터가 UI 위에 있으면 명시적으로 게이트한다(UI click-through 방지).
		if _is_pointer_over_ui():
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_adjust_zoom_target(wheel_zoom_step)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_adjust_zoom_target(-wheel_zoom_step)
			get_viewport().set_input_as_handled()


## 포인터가 입력을 받는 Control 위에 있으면 world 조작 입력을 게이트한다.
## 기존 world_selection의 모달 그룹 게이트와 동일한 명시 차단 철학을 따른다.
func _is_pointer_over_ui() -> bool:
	var hovered := get_viewport().gui_get_hovered_control()
	return hovered != null


func _adjust_zoom_target(amount: float) -> void:
	_anchor_build_zoom = _build_view
	_zoom_target += amount


func _on_phase_changed(phase: int, _day_number: int) -> void:
	_cancel_drag()
	if _focus_active:
		# focus 영역에 맞춘 zoom은 유지하고, 해제 시 현재 phase로 복원한다.
		_night_mode = (phase == GameTime.Phase.NIGHT)
		return
	_apply_phase(phase)


## DAY/NIGHT zoom policy 매핑. Tactical Migration(CMB-001-2)이 재사용하는 지점.
func _apply_phase(phase: int) -> void:
	_night_mode = (phase == GameTime.Phase.NIGHT)
	_anchor_build_zoom = false
	_target_size = BUILD_SIZE if _build_view else (NIGHT_SIZE if _night_mode else DAY_SIZE)


## 아래는 테스트/후속 태스크(Interaction3D, Tactical Migration)용 접근자.
func is_night_mode() -> bool:
	return _night_mode


## 현재 pitch_degrees가 부드럽게 수렴하는 목표 각도.
func get_pitch_target() -> float:
	return _pitch_target


func get_camera() -> Camera3D:
	return _camera


func get_zoom_target() -> float:
	return _zoom_target


func get_world_bounds_aabb() -> AABB:
	if _focus_active:
		return _focus_bounds
	return WorldCoords3D.world_bounds_aabb()


## 마을 밖 별도 공간(던전 arena)을 화면에 띄운다. center 주변 half_extent(XZ unit)
## 범위로 pan을 제한하고, 화면에 영역 전체가 들어오도록 zoom을 맞춘다.
## 해제 시 원래 위치와 현재 phase의 zoom으로 돌아간다. 중첩 호출은 영역만 갱신한다.
func focus_area(center: Vector3, half_extent: Vector2) -> void:
	if not _focus_active:
		_cancel_drag()
		_pre_focus_position = position
		_world_angles = Vector2(yaw_degrees, pitch_degrees)
		_set_angles(_initial_yaw, day_pitch_degrees)
	_anchor_build_zoom = false
	_focus_active = true
	_focus_bounds = AABB(Vector3(center.x - half_extent.x, GROUND_Y, center.z - half_extent.y),
		Vector3(half_extent.x * 2.0, 0.0, half_extent.y * 2.0))
	position = Vector3(center.x, GROUND_Y, center.z)
	var screen_size := get_viewport().get_visible_rect().size
	var right := _camera.basis.x
	var up := _camera.basis.y
	var projected_half_width := half_extent.dot(Vector2(absf(right.x), absf(right.z)))
	var projected_half_height := half_extent.dot(Vector2(absf(up.x), absf(up.z)))
	var fit_height := maxf(projected_half_height, projected_half_width / screen_size.aspect())
	var fit_zoom := screen_size.y * WorldCoords3D.PX_TO_UNIT / maxf(fit_height * 2.0 * FOCUS_MARGIN, 0.0001)
	_zoom_target = fit_zoom


func clear_focus_area() -> void:
	if not _focus_active:
		return
	_focus_active = false
	_focus_bounds = AABB()
	position = _pre_focus_position
	_apply_phase(GameTime.get_phase())
	_set_angles(_world_angles.x, _world_angles.y)


func is_focus_active() -> bool:
	return _focus_active


## 모달 overlay(world_map_overlay 그룹)가 열려 있으면 world 조작 입력을 게이트한다.
## 기존 2D camera_controller._is_map_overlay_open과 동일 규약.
func _is_map_overlay_open() -> bool:
	var overlay := get_tree().get_first_node_in_group("world_map_overlay")
	if overlay != null and overlay.has_method("is_open") and overlay.is_open():
		return true
	for blocker in get_tree().get_nodes_in_group("blocks_world_input"):
		if blocker != self and blocker.has_method("is_open") and blocker.is_open():
			return true
	return false


## Screen 좌표 -> 3D world ray(Camera3D project_ray 기반).
## Interaction3D(001-4) 선택 광선 소비 전용. 카메라 미준비 시 빈 Dictionary.
func screen_to_world_ray(screen_pos: Vector2) -> Dictionary:
	if _camera == null:
		return {}
	return {
		"origin": _camera.project_ray_origin(screen_pos),
		"direction": _camera.project_ray_normal(screen_pos),
	}


## Screen 좌표 -> 지면(Y=GROUND_Y 평면) 교차점. 빈 ground 클릭/placement 좌표 등에 사용.
## 광선이 지면과 평행하거나 위쪽 향이면 교차하지 않으므로 Vector3.INF를 반환한다.
func ground_point_from_screen(screen_pos: Vector2) -> Vector3:
	var ray := screen_to_world_ray(screen_pos)
	if ray.is_empty():
		return Vector3.INF
	var origin: Vector3 = ray["origin"]
	var direction: Vector3 = ray["direction"]
	if absf(direction.y) < 0.0001 or direction.y >= 0.0:
		return Vector3.INF
	var t := (GROUND_Y - origin.y) / direction.y
	if t < 0.0:
		return Vector3.INF
	return origin + direction * t


## Screen 좌표 -> physics world raycast. 지정 mask의 최근접 hit을 반환하고
## 미스 시 빈 Dictionary. UI 차단 여부는 호출자가 unhandled input 계약으로 보장한다.
func raycast_from_screen(screen_pos: Vector2, collision_mask: int) -> Dictionary:
	var ray := screen_to_world_ray(screen_pos)
	if ray.is_empty():
		return {}
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		ray["origin"], ray["origin"] + ray["direction"] * 2000.0, collision_mask)
	return space.intersect_ray(query)
