extends CanvasLayer

## The paused settlement overview and the live battle view share temporary render materials.
const SURFACE_SHADER := preload("res://shaders/village_overview_surface.gdshader")
const STONE := 0
const ROOF := 1
const PLASTER := 2
const TIMBER := 3
const THATCH := 4

@onready var _world: Node3D = $"../World3D"
@onready var _pixels: PixelView3D = $"../PixelView3D"
@onready var _ground: GroundTiles3D = _world.find_child("GroundTiles3D", true, false)
@onready var _town_wall: Node3D = _world.find_child("TownWall3D", true, false)
@onready var _controller: CameraController3D = $"../CameraController3D"
@onready var _sun: DirectionalLight3D = $"../Environment3D/SunLight"
@onready var _world_environment: WorldEnvironment = $"../Environment3D/WorldEnvironment"

var _camera: Camera3D
var _return_camera: Camera3D
var _enter: Button
var _compare: Button
var _battle: Button
var _modal: Control
var _previous_pause := false
var _previous_pixels := true
var _previous_msaa: Viewport.MSAA
var _previous_camera_updates := Vector2i.ZERO
var _previous_sun_rotation: Vector3
var _previous_sun_color: Color
var _previous_sun_energy: float
var _previous_shadow_opacity: float
var _detailed := false
var _battle_detailed := false
var _perimeter := PackedVector2Array(FortressLayout3D.TOWN_WALL)
var _surfaces: Array[Array] = []
var _materials: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_enter = Button.new()
	_enter.name = "OpenVillageOverview"
	_enter.text = "마을 전경 3D"
	_enter.tooltip_text = "마을과 성벽을 함께 보는 일시정지 전경"
	_enter.focus_mode = Control.FOCUS_NONE
	add_child(_enter)
	_enter.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_enter.offset_left = -166
	_enter.offset_right = -24
	_enter.offset_top = -60
	_enter.offset_bottom = -24
	_enter.pressed.connect(_open)

	_battle = Button.new()
	_battle.name = "ToggleBattleDetail"
	_battle.text = "전투 상세 3D"
	_battle.tooltip_text = "전투 중 지형과 건물의 상세 재질 보기"
	_battle.focus_mode = Control.FOCUS_NONE
	add_child(_battle)
	_battle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_battle.offset_left = -306
	_battle.offset_right = -176
	_battle.offset_top = -60
	_battle.offset_bottom = -24
	_battle.pressed.connect(func() -> void: _set_battle_detail(not _battle_detailed))
	_battle.hide()

	_modal = Control.new()
	_modal.name = "VillageOverviewControls"
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal.mouse_force_pass_scroll_events = false
	add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.hide()

	var panel := PanelContainer.new()
	_modal.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.offset_left = -432
	panel.offset_right = -24
	panel.offset_top = -74
	panel.offset_bottom = -24
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	var status := Label.new()
	status.text = "마을 전경 · 일시정지"
	row.add_child(status)
	_compare = Button.new()
	_compare.name = "CompareVillageLook"
	_compare.focus_mode = Control.FOCUS_NONE
	row.add_child(_compare)
	_compare.pressed.connect(func() -> void: _set_detailed(not _detailed))
	var close := Button.new()
	close.name = "CloseVillageOverview"
	close.text = "돌아가기 (Esc)"
	close.focus_mode = Control.FOCUS_NONE
	row.add_child(close)
	close.pressed.connect(_close)
	get_viewport().size_changed.connect(_frame_village)


func _process(_delta: float) -> void:
	if not _modal.visible:
		_enter.disabled = not _can_open()
		var can_preview_battle := UnitCommand3D.battle_on(get_tree()) and not _controller.is_focus_active()
		if _battle_detailed and not can_preview_battle:
			_set_battle_detail(false)
		_battle.visible = can_preview_battle


func _can_open() -> bool:
	if _controller.is_focus_active() or $"../BuildingPlacement3D".is_active():
		return false
	var builder := get_tree().get_first_node_in_group("town_builder_3d") as TownBuilder3D
	if builder != null and builder.is_active():
		return false
	for blocker in get_tree().get_nodes_in_group("blocks_world_input"):
		if blocker.has_method("is_open") and blocker.is_open():
			return false
	var world_map := get_tree().get_first_node_in_group("world_map_overlay")
	return world_map == null or not world_map.is_open()


func is_open() -> bool:
	return _modal != null and _modal.visible


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()


func _open() -> void:
	if is_open() or not _can_open():
		return
	if _battle_detailed:
		_set_battle_detail(false)
	add_to_group("blocks_world_input")
	_previous_pause = get_tree().paused
	_previous_pixels = _pixels.enabled
	_previous_msaa = get_viewport().msaa_3d
	_previous_camera_updates = Vector2i(int(_controller.is_processing()), int(_controller.is_physics_processing()))
	_previous_sun_rotation = _sun.rotation_degrees
	_previous_sun_color = _sun.light_color
	_previous_sun_energy = _sun.light_energy
	_previous_shadow_opacity = _sun.shadow_opacity
	_return_camera = get_viewport().get_camera_3d()
	_camera = Camera3D.new()
	_camera.name = "VillageOverviewCamera"
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 0.5
	_camera.far = 1800.0
	_camera.set_cull_mask_value(20, false)
	add_child(_camera)

	get_tree().paused = true
	_controller.set_process(false)
	_controller.set_physics_process(false)
	layer = 40
	_enter.hide()
	_battle.hide()
	_modal.show()
	_frame_village()
	_camera.make_current()
	_pixels.overview_camera = _camera
	_set_detailed(true)


func _close() -> void:
	_detailed = false
	_set_surface_detail(false)
	_set_overview_light(false)
	_pixels.overview_camera = null
	if is_instance_valid(_return_camera):
		_return_camera.make_current()
	remove_child(_camera)
	_camera.queue_free()
	_camera = null
	_pixels.set_enabled(_previous_pixels)
	_controller.set_process(bool(_previous_camera_updates.x))
	_controller.set_physics_process(bool(_previous_camera_updates.y))
	get_tree().paused = _previous_pause
	remove_from_group("blocks_world_input")
	layer = 11
	_modal.hide()
	_enter.show()


func _frame_village() -> void:
	if not _modal.visible:
		return
	# Frame the existing wall ring in camera space, with room for towers and the approach.
	var village_center := Vector3(3, 0, 3)
	var camera_offset := Vector3(-0.39, 0.68, 0.53).normalized() * 350.0
	_camera.look_at_from_position(village_center + camera_offset, village_center)
	var inverse := _camera.global_transform.affine_inverse()
	var bounds := Rect2(Vector2.ZERO, Vector2.ZERO)
	for corner in _perimeter:
		for height: float in [0.0, 16.0]:
			var point := inverse * Vector3(corner.x, height, corner.y)
			bounds = bounds.expand(Vector2(point.x, point.y))
	var center := bounds.get_center()
	_camera.position += _camera.basis.x * center.x + _camera.basis.y * (center.y - 5.0)
	var aspect := get_viewport().get_visible_rect().size.aspect()
	_camera.size = maxf(bounds.size.y + 40.0, (bounds.size.x + 46.0) / aspect)


func _set_detailed(enabled: bool) -> void:
	_detailed = enabled
	_set_surface_detail(enabled)
	_set_overview_light(enabled)
	_pixels.set_enabled(not enabled)
	_compare.text = "픽셀 화면 비교" if enabled else "상세 3D로 전환"


func _set_battle_detail(enabled: bool) -> void:
	_battle_detailed = enabled
	if enabled:
		_previous_pixels = _pixels.enabled
		_previous_msaa = get_viewport().msaa_3d
		get_tree().node_added.connect(_on_battle_node_added)
	else:
		get_tree().node_added.disconnect(_on_battle_node_added)
	_set_surface_detail(enabled)
	_pixels.set_enabled(false if enabled else _previous_pixels)
	if enabled:
		_battle.text = "기본 화면 복귀"
		_battle.tooltip_text = "전투의 기본 화면으로 돌아가기"
	else:
		_battle.text = "전투 상세 3D"
		_battle.tooltip_text = "전투 중 지형과 건물의 상세 재질 보기"


func _set_surface_detail(enabled: bool) -> void:
	if enabled:
		_apply_materials()
		get_viewport().msaa_3d = Viewport.MSAA_2X
	else:
		_restore_materials()
		get_viewport().msaa_3d = _previous_msaa
	_ground.set_village_overview_detail(enabled)


func _on_battle_node_added(node: Node) -> void:
	if node is MeshInstance3D and _world.is_ancestor_of(node):
		# Gate and wall replacements finish setting up their base materials after add_child().
		_style_battle_mesh.call_deferred(node.get_instance_id())


func _style_battle_mesh(instance_id: int) -> void:
	var model := instance_from_id(instance_id) as MeshInstance3D
	if _battle_detailed and model != null and model.is_inside_tree() and _world.is_ancestor_of(model):
		_apply_mesh_materials(model)


func _exit_tree() -> void:
	if _battle_detailed:
		get_viewport().msaa_3d = _previous_msaa


func _set_overview_light(enabled: bool) -> void:
	if enabled and GameTime.get_phase() == GameTime.Phase.DAY:
		# Shorter daylight shadows make the streets behind the curtain wall readable.
		var environment := _world_environment.environment.duplicate() as Environment
		environment.ambient_light_color = Color("#b9c6df")
		environment.ambient_light_energy = 0.83
		_camera.environment = environment
		_sun.rotation_degrees = Vector3(-53.0, -42.0, 0.0)
		_sun.light_color = Color("#fff1dc")
		_sun.light_energy = 1.08
		_sun.shadow_opacity = 0.72
	else:
		_camera.environment = null
		_sun.rotation_degrees = _previous_sun_rotation
		_sun.light_color = _previous_sun_color
		_sun.light_energy = _previous_sun_energy
		_sun.shadow_opacity = _previous_shadow_opacity


func _apply_materials() -> void:
	for node in _world.find_children("*", "MeshInstance3D", true, false):
		_apply_mesh_materials(node)


func _apply_mesh_materials(model: MeshInstance3D) -> void:
	if model.mesh == null or model.material_override != null:
		return
	var center := model.to_global(model.get_aabb().get_center())
	var wall := _town_wall.is_ancestor_of(model)
	if not _inside_village(Vector2(center.x, center.z), wall):
		return
	for surface in model.mesh.get_surface_count():
		var base := model.get_active_material(surface) as StandardMaterial3D
		if base == null or base.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var material := _detail_material(base.resource_name, wall)
		if material != null:
			_surfaces.append([model, surface, model.get_surface_override_material(surface), material])
			model.set_surface_override_material(surface, material)


func _restore_materials() -> void:
	for entry in _surfaces:
		var model: MeshInstance3D = entry[0] if is_instance_valid(entry[0]) else null
		var surface: int = entry[1]
		if model != null and model.mesh != null and surface < model.mesh.get_surface_count() \
				and model.get_surface_override_material(surface) == entry[3]:
			model.set_surface_override_material(surface, entry[2])
	_surfaces.clear()


func _inside_village(point: Vector2, wall: bool) -> bool:
	if Geometry2D.is_point_in_polygon(point, _perimeter):
		return true
	if wall:
		for edge in _perimeter.size():
			var nearest := Geometry2D.get_closest_point_to_segment(
				point, _perimeter[edge], _perimeter[(edge + 1) % _perimeter.size()])
			if nearest.distance_squared_to(point) < 120.0:
				return true
	return false


func _detail_material(material_name: String, wall: bool) -> ShaderMaterial:
	var name_lower := material_name.to_lower()
	var cache_key := [name_lower, wall]
	if _materials.has(cache_key):
		return _materials[cache_key]
	var variant := _surface_palette(name_lower, wall)
	if variant.is_empty():
		_materials[cache_key] = null
		return null
	var color: Color = variant[1]
	if name_lower.contains("dark"):
		color = color.darkened(0.19)
	elif name_lower.contains("light") or name_lower.contains("bright"):
		color = color.lightened(0.15)
	var material := ShaderMaterial.new()
	material.shader = SURFACE_SHADER
	material.set_shader_parameter("surface_kind", variant[0])
	material.set_shader_parameter("pigment", color)
	material.set_shader_parameter("curtain_stone", wall)
	_materials[cache_key] = material
	return material


func _surface_palette(material_name: String, wall: bool) -> Array:
	if material_name.contains("thatch"):
		return [THATCH, Color("#bb8c43")]
	if material_name.contains("plank_roof"):
		return [ROOF, Color("#8f6941")]
	if material_name.contains("roof"):
		if material_name.contains("slate") or material_name.contains("steel"):
			return [ROOF, Color("#576674")]
		if material_name.contains("green"):
			return [ROOF, Color("#697650")]
		return [ROOF, Color("#b06544")]
	if material_name.contains("plaster"):
		return [PLASTER, Color("#d1b98d")]
	if material_name.contains("wood") or material_name.contains("plank") or material_name.contains("oak"):
		return [TIMBER, Color("#775034")]
	if material_name.contains("brick"):
		return [STONE, Color("#a57357")]
	if material_name.contains("marble"):
		return [STONE, Color("#bcaa8d")]
	if material_name.contains("stone") or (wall and material_name.contains("slate")):
		return [STONE, Color("#a49379") if wall else Color("#a49883")]
	if material_name.contains("mortar"):
		return [PLASTER, Color("#776d60")]
	return []
