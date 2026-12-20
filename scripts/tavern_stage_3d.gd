extends Control

## 마을과 분리된 실내 카메라. 클릭 영역과 명패는 매 프레임 같은 카메라로 투영한다.
const Room := preload("res://scripts/tavern_room_3d.gd")
const Guest := preload("res://scripts/tavern_guest_3d.gd")
const Art := preload("res://scripts/tavern_style.gd")
const KEEP := "@keeper"
const BOARD := "@board"
const ASPECT := 16.0 / 9.0

signal picked(id: String)
signal hovered(id: String)
signal board_requested

var world := SubViewport.new()
var room: Node3D
var camera: Camera3D
var actors := {}
var targets := {}
var _surface := TextureRect.new()
var _home: Transform3D
var _from: Transform3D
var _to: Transform3D
var _chosen := ""
var _focus_width := 0.0
var _progress := 0.0
var _duration := 0.0
var _attributes := CameraAttributesPractical.new()
var _depth_start := 0.0
var _depth_end := 0.0
var _aim := Vector3.ZERO
var _aim_from := Vector3.ZERO
var notice := Notice.new()


## 의뢰판의 나무틀을 그대로 따라가므로 전환·창 조절 중에도 클릭 영역이 맞는다.
class Notice extends Control:
	var corners := PackedVector2Array()
	var hot := false

	func _init() -> void:
		name = "NoticeBoard"
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		mouse_entered.connect(heat.bind(true))
		mouse_exited.connect(heat.bind(false))

	func heat(active: bool) -> void:
		hot = active
		queue_redraw()

	func place(points: PackedVector2Array) -> void:
		var bounds := Rect2(points[0], Vector2.ZERO)
		for p in points:
			bounds = bounds.expand(p)
		position = bounds.position
		size = bounds.size
		corners = points
		for i in corners.size():
			corners[i] -= position
		queue_redraw()

	func _has_point(point: Vector2) -> bool:
		return Geometry2D.is_point_in_polygon(point, corners)

	func _draw() -> void:
		if not hot or corners.is_empty():
			return
		draw_colored_polygon(corners, Color("ffd27c28"))
		var border := corners.duplicate()
		border.append(corners[0])
		draw_polyline(border, Color("f4bb5580"), 5, true)
		draw_polyline(border, Color("ffe5aa"), 1.8, true)


class Place extends Control:
	var person: Guest
	var candidate: Dictionary
	var hot := false
	var focused := false
	var style: StyleBoxFlat
	var rim: Color
	var mark: Texture2D
	var caption: String
	var feet := Vector2.ZERO
	var font: Font
	var badge_width: float

	func setup(c: Dictionary, guest: Guest) -> void:
		person = guest
		candidate = c
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		mouse_filter = MOUSE_FILTER_STOP
		font = Art.typeface(true)
		caption = str(c.get("name", "주점 주인"))
		rim = Color(MercCandidates.GRADE_COLORS.get(c.get("grade", ""), "d5ac6d")).lightened(0.19)
		mark = Art.symbol("mug" if c.is_empty() else Art.CLASS_ICONS[int(c.merc_class)])
		badge_width = ceilf(font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x) + 54.0
		style = Art.box(Color("191311ef"), rim.darkened(0.22), 0, 3)
		style.shadow_size = 4
		style.shadow_color = Color(0, 0, 0, 0.56)
		style.shadow_offset = Vector2(0, 2)
		mouse_entered.connect(heat.bind(true))
		mouse_exited.connect(heat.bind(false))

	func heat(value: bool) -> void:
		hot = value
		if is_instance_valid(person):
			person.face_player(value or focused)
		queue_redraw()

	func place(head: Vector2, foot: Vector2, factor: float) -> void:
		scale = Vector2.ONE * factor
		var h := maxf(12, (foot.y - head.y) / factor)
		var w := maxf(badge_width, h * 0.63)
		size = Vector2(w, h + 47.0)
		position = Vector2(foot.x - w * factor * 0.5, head.y - 3).round()
		feet = Vector2(w * 0.5, h + 3.0 / factor)
		queue_redraw()

	func _has_point(point: Vector2) -> bool:
		if point.y > feet.y:
			return absf(point.x - feet.x) < badge_width * 0.5 and point.y < size.y
		return point.y >= 0.0 and absf(point.x - feet.x) <= size.x * 0.5

	func _draw() -> void:
		if feet == Vector2.ZERO:
			return
		if hot and not candidate.is_empty():
			draw_set_transform(feet, 0, Vector2(1, 0.32))
			draw_arc(Vector2.ZERO, size.x * 0.48, 0.0, TAU, 60, Color("ffcf7288"), 4, true)
			draw_arc(Vector2.ZERO, size.x * 0.50, 0.0, TAU, 60, Color("ffe3a9"), 1.8, true)
			draw_set_transform(Vector2.ZERO)
		if candidate.is_empty() and not hot:
			return
		var r := Rect2((feet + Vector2(-badge_width * 0.5, 12)).round(), Vector2(badge_width, 29))
		style.bg_color = Color("502f19") if hot else Color("191311ef")
		style.border_color = Art.GOLD if hot else rim.darkened(0.25)
		draw_style_box(style, r)
		draw_texture_rect(mark, Rect2(r.position + Vector2(10, 5), Vector2(19, 19)), false, rim)
		draw_string(font, r.position + Vector2(35, 20), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Art.PAPER)
		if hot:
			var center := Vector2(feet.x, -9)
			draw_colored_polygon(PackedVector2Array([center + Vector2(-6, -4), center + Vector2(6, -4), center + Vector2(0, 3)]), Art.GOLD)


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	clip_contents = true
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	world.name = "InteriorViewport"
	world.own_world_3d = true
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	world.gui_disable_input = true
	world.msaa_3d = Viewport.MSAA_2X
	add_child(world)
	_surface.name = "Interior"
	_surface.texture_filter = TEXTURE_FILTER_LINEAR
	_surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_surface.mouse_filter = MOUSE_FILTER_IGNORE
	_surface.texture = world.get_texture()
	add_child(_surface)
	add_child(notice)
	notice.hide()
	notice.gui_input.connect(_point.bind(BOARD))
	notice.mouse_entered.connect(func(): hovered.emit(BOARD))
	notice.mouse_exited.connect(func(): hovered.emit(""))
	resized.connect(_fit)
	_fit()
	set_process(false)


func _fit() -> void:
	if size.x < 2 or size.y < 2:
		return
	# 4:3에서는 가장자리 소품 일부만 자르고, 넓은 화면에서는 손님을 중앙에 둔다.
	var h := maxf(size.y, size.x / 2.1)
	_surface.size = Vector2(h * maxf(ASPECT, size.x / h), h)
	_surface.position = (size - _surface.size) / 2.0
	world.size = Vector2i((_surface.size * minf(1.0, 2560.0 / _surface.size.x)).round())
	if camera != null:
		focus(_chosen, _focus_width, true)


func enter() -> void:
	world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	room = Room.new()
	room.name = "TavernRoom"
	world.add_child(room)
	camera = room.get_node("Camera")
	_home = camera.transform
	_attributes.dof_blur_far_enabled = false
	_attributes.dof_blur_far_transition = 2.4
	camera.attributes = _attributes
	_spawn(KEEP, {}, -1)
	camera.position += _home.basis.z * 1.45
	_chosen = ""
	_begin_move(_home, 0.52, 0.0)
	set_process(true)


func leave() -> void:
	set_process(false)
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for target in targets.values():
		target.hide()
		target.queue_free()
	targets.clear()
	actors.clear()
	notice.hide()
	camera = null
	if room != null:
		world.remove_child(room)
		room.queue_free()
		room = null


func sync(candidates: Array, plan: Dictionary) -> void:
	var remaining := targets.keys()
	remaining.erase(KEEP)
	for c in candidates:
		var id := str(c.id)
		if not plan.has(id):
			continue
		remaining.erase(id)
		if targets.has(id):
			if targets[id].candidate == c and targets[id].get_meta("seat").index == plan[id]:
				continue
			_remove(id)
		_spawn(id, c, plan[id])
	for id in remaining:
		_remove(id)
	_project()


func _spawn(id: String, c: Dictionary, index: int) -> void:
	var slot := "Keeper" if id == KEEP else "Guest%d" % index
	var marker := room.get_node(slot) as Marker3D
	var actor := Guest.new()
	marker.add_child(actor)
	actor.setup(str(c.get("look", Guest.HOST)), index)
	if id == KEEP:
		actor.position.y = 0.12
	actors[id] = actor
	var target := Place.new()
	target.name = "KeeperTarget" if id == KEEP else "Candidate_" + id
	target.set_meta("seat", {"index": index, "name": slot, "kind": "bar" if index < 2 else "table"})
	target.set_meta("candidate", c)
	target.setup(c, actor)
	add_child(target)
	targets[id] = target
	target.gui_input.connect(_point.bind(id))
	target.mouse_entered.connect(func(): hovered.emit(id))
	target.mouse_exited.connect(func(): hovered.emit(""))


func _remove(id: String) -> void:
	targets[id].hide()
	targets[id].queue_free()
	targets.erase(id)
	actors[id].hide()
	actors[id].queue_free()
	actors.erase(id)


func _point(event: InputEvent, id: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if id == KEEP or id == BOARD:
			board_requested.emit()
		else:
			picked.emit(id)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if _chosen != "":
			picked.emit("")


func focus(id: String, panel_width: float, instant := false) -> void:
	var changing := _chosen != "" and id != "" and actors.has(_chosen)
	_aim_from = _aim
	_chosen = id
	_focus_width = panel_width
	for key in targets:
		targets[key].focused = key == id
		targets[key].heat(false)
	if id.is_empty() or not actors.has(id):
		_begin_move(_home, 0.0 if instant else 0.40, 0.0)
	else:
		# 용병의 눈높이 쪽으로 내려오며 얼굴과 전신을 정보창 왼쪽 중앙에 맞춘다.
		var center: Vector3 = actors[id].global_position + Vector3.UP * 0.87
		var orientation := Basis(Vector3.UP, _home.basis.get_euler().y) * Basis(Vector3.RIGHT, deg_to_rad(-11))
		var distance := 4.85
		var width := 2.0 * distance * tan(deg_to_rad(camera.fov * 0.5))
		var shift := width * panel_width / (2.0 * _surface.size.y)
		var eye := center + orientation.z * distance + orientation.x * shift
		_aim = center
		if not changing:
			_aim_from = _aim
		_begin_move(Transform3D(orientation, eye), 0.0 if instant else 0.48, 0.18)
	_project()


func _begin_move(destination: Transform3D, seconds: float, blur: float) -> void:
	_progress = 0.0
	_duration = seconds
	_from = camera.transform
	_to = destination
	_depth_start = _attributes.dof_blur_amount if _attributes.dof_blur_far_enabled else 0.0
	_depth_end = blur
	_process(0.0)


func _process(delta: float) -> void:
	if camera == null or _progress >= 1.0:
		return
	_progress = 1.0 if _duration <= 0 else minf(1.0, _progress + delta / _duration)
	var t := smoothstep(0, 1, _progress)
	camera.transform = _from.interpolate_with(_to, t)
	var amount := lerpf(_depth_start, _depth_end, t)
	_attributes.dof_blur_far_enabled = amount > 0.001
	_attributes.dof_blur_amount = amount
	# 이동 중에도 선택 인물을 지나 배경부터 흐려지게 한다.
	_attributes.dof_blur_far_distance = maxf(0.5, -camera.to_local(_aim_from.lerp(_aim, t)).z + 0.55)
	_project()


func _project() -> void:
	var labels := _chosen.is_empty()
	var opacity := smoothstep(0.42, 1.0, _progress)
	notice.visible = labels and opacity > 0.5
	if notice.visible:
		var corners := PackedVector2Array()
		for point: Vector3 in Room.BOARD_CORNERS:
			corners.append(project(room.to_global(point)))
		notice.place(corners)
	var factor := clampf(minf(size.x / 1280.0, size.y / 720.0), 0.72, 1.65)
	for key in targets:
		var target: Place = targets[key]
		var person: Guest = actors[key]
		var foot := person.global_position
		# 앞줄을 통과해 바 쪽 인물을 볼 때 등이나 모자가 시야를 가리지 않도록 한다.
		var depth := -camera.to_local(foot + Vector3.UP * 0.8).z
		person.visible = key == _chosen or depth > 3.65
		target.visible = labels and person.visible
		if not target.visible:
			continue
		var head_px := project(foot + Vector3.UP * Guest.HEIGHT)
		var feet_px := project(foot)
		if key == KEEP:
			feet_px = head_px.lerp(feet_px, 0.56)
		target.place(head_px, feet_px, factor)
		target.modulate.a = opacity


func project(at: Vector3) -> Vector2:
	return _surface.position + camera.unproject_position(at) * _surface.size / Vector2(world.size)
