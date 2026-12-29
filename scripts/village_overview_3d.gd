extends CanvasLayer

## 야간 전투 중 지형과 건물의 상세 재질을 전환한다.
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

var _battle_detailed := false
var _previous_pixels := true
var _previous_msaa: Viewport.MSAA
var _perimeter := PackedVector2Array(FortressLayout3D.TOWN_WALL)
var _surfaces: Array[Array] = []
var _materials: Dictionary = {}


func _ready() -> void:
	_perimeter = PackedVector2Array(FortressLayout3D.rings_for(self)[0].points)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	if _battle_detailed and not battle_detail_available():
		set_battle_detail(false)


func battle_detail_available() -> bool:
	return UnitCommand3D.battle_on(get_tree()) and is_instance_valid(_controller) and not _controller.is_focus_active()


func is_battle_detailed() -> bool:
	return _battle_detailed


## 설정의 화면 탭에서만 고른다. 전투가 끝나면 원래 화질로 돌아간다.
func set_battle_detail(enabled: bool) -> void:
	if enabled == _battle_detailed or (enabled and not battle_detail_available()):
		return
	_battle_detailed = enabled
	if enabled:
		_previous_pixels = _pixels.enabled
		_previous_msaa = get_viewport().msaa_3d
		get_tree().node_added.connect(_on_battle_node_added)
	else:
		get_tree().node_added.disconnect(_on_battle_node_added)
	_set_surface_detail(enabled)
	_pixels.set_enabled(false if enabled else _previous_pixels)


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
