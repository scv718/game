extends RefCounted

## One palette per world. The material used on a stand never changes when a
## worker fells one of the interactive trees next to it.
const ROOT := "res://assets/production/countryside/"
const CRAFT := preload("res://shaders/countryside/craft.gdshader")
const LEAVES := preload("res://shaders/countryside/leaves.gdshader")
const LAND := preload("res://shaders/countryside/meadow.gdshader")
const WATER := preload("res://shaders/countryside/current.gdshader")
const DISTANT := preload("res://shaders/countryside/crowns.gdshader")

var woodwork: ShaderMaterial
var foliage: ShaderMaterial
var land: ShaderMaterial
var water: ShaderMaterial
var detailed: ShaderMaterial
var middle: ShaderMaterial
var cards: QuadMesh
var stands: Dictionary
var smaller: Dictionary
var shade: Dictionary
var shadow_regions: Array[Array] = []
var _lights: Array[Array] = []
var _assets: Dictionary = {}
var _night := -1.0
var _span := -1.0


func _init(whole_land := true) -> void:
	var grain := _library("grain")
	woodwork = _make(CRAFT)
	foliage = _make(LEAVES)
	land = _make(LAND)
	water = _make(WATER)
	if DisplayServer.get_name() != "headless":
		var grain_map := ImageTexture.create_from_image(grain.get_meta("grain"))
		for surface: ShaderMaterial in [woodwork, foliage, land, water]:
			surface.set_shader_parameter("texture_noise", grain_map)
		foliage.set_shader_parameter("leaf_cover", ImageTexture.create_from_image(grain.get_meta("fronds")))
	if whole_land and DisplayServer.get_name() != "headless":
		var meadow := _library("meadows")
		for field in ["loam", "routes"]:
			land.set_shader_parameter(field, ImageTexture.create_from_image(meadow.get_meta(field)))
		_assets.erase("meadows")
	_assets.erase("grain")
	detailed = foliage.duplicate()
	middle = foliage.duplicate()
	var trees := _library("woodland")
	stands = trees.get_meta("plants").duplicate()
	stands.merge(trees.get_meta("botany"))
	smaller = trees.get_meta("grove_lod")
	shade = trees.get_meta("dapple")
	if whole_land and DisplayServer.get_name() != "headless":
		_build_horizon()


func _library(key: String) -> Resource:
	if not _assets.has(key):
		_assets[key] = load(ROOT + key + ".res")
	return _assets[key]


func _make(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


func _build_horizon() -> void:
	var crowns := _library("crowns")
	var mat := _make(DISTANT)
	for plane in ["colours", "normals"]:
		mat.set_shader_parameter(plane, ImageTexture.create_from_image(crowns.get_meta(plane)))
	cards = QuadMesh.new()
	var width: float = crowns.get_meta("span")
	cards.size = Vector2(width, width * sqrt(2.0))
	cards.center_offset = Vector3(0, 8.0, 0)
	cards.material = mat
	_assets.erase("crowns")


## The same dither threshold is used for both sides of an overlap.
func set_lens(size: float) -> Vector3i:
	var mid := smoothstep(112.0, 147.0, size)
	var far := smoothstep(213.0, 267.0, size)
	if size != _span:
		_span = size
		detailed.set_shader_parameter("span", Vector2(mid, 1.0))
		middle.set_shader_parameter("span", Vector2(far, mid))
		if cards:
			cards.material.set_shader_parameter("weight", far)
	return Vector3i(int(mid < 1.0), int(mid > 0.0 and far < 1.0), int(far > 0.0))


func set_season(quarter: float) -> void:
	# 0 spring, 1 summer (default), 2 autumn, 3 winter. No calendar or game state.
	var values := [Vector3.RIGHT, Vector3.ZERO, Vector3.UP, Vector3.BACK]
	var i := floori(quarter)
	var first: Vector3 = values[posmod(i, 4)]
	var weather := first.lerp(values[posmod(i + 1, 4)], quarter - floorf(quarter))
	for material: ShaderMaterial in [foliage, detailed, middle, land, water]:
		material.set_shader_parameter("weather", weather)
	if cards:
		cards.material.set_shader_parameter("weather", weather)


func set_night(weight: float) -> void:
	if is_equal_approx(weight, _night):
		return
	_night = weight
	for material: ShaderMaterial in [woodwork, foliage, detailed, middle, land, water]:
		material.set_shader_parameter("night", weight)
	if cards:
		cards.material.set_shader_parameter("night", weight)
	for entry in _lights:
		if is_instance_valid(entry[0]):
			(entry[0] as OmniLight3D).light_energy = lerpf(entry[1], entry[2], weight)


static func part(parent: Node, label: StringName, mesh: Mesh, mat: Material, casts := true) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	item.material_override = mat
	if not casts:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item


## Local anchors for production sites, world space for terrain landmarks.
func _fixed(item: MeshInstance3D) -> void:
	var box := (item.global_transform * item.mesh.get_aabb()).grow(.5)
	shadow_regions.append([item, box.get_center(), box.size * .5])


func install(parent: Node3D, collection: String, group: String) -> void:
	var art := _library(collection)
	var models: Dictionary = art.get_meta(group)
	for label: String in models:
		var soft := label in ["ShingleBar", "RiffleStones", "RubbleVerge", "FoldedRidge"]
		var mat := land if label == "FoldedRidge" else woodwork
		var instance := part(parent, label, models[label], mat, not soft)
		if not soft and collection == "outlands":
			_fixed(instance)
	for data: Dictionary in art.get_meta("lamps", {}).get(group, []):
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(data.at[0], data.at[1], data.at[2])
		lamp.omni_range = data.range
		lamp.omni_attenuation = 1.47
		lamp.light_color = Color(1.0, .758, .479) if data.kind == "flame" else Color(1.0, .685, .392)
		lamp.shadow_enabled = false
		lamp.light_specular = .36
		lamp.light_energy = lerpf(data.day, data.power, maxf(_night, 0.0))
		parent.add_child(lamp)
		_lights.append([lamp, data.day, data.power])


func stones() -> Dictionary:
	return _library("stones").get_meta("wild")


func garden() -> Dictionary:
	return _library("garden").get_meta("garden")


func land_sheets(parent: Node3D, water_parent: Node3D, first: MeshInstance3D) -> void:
	# A closed ring is cut out of the mesh. The city owns every triangle across it.
	for i in 4:
		var sheet := _library("landform_" + str(i))
		var terrain: Dictionary = sheet.get_meta("basin")
		for label: String in terrain:
			if first and label == "Grassx0z0":
				# WorldRoot3D sizes its initial PlaneMesh in its own _ready.
				var world := first.get_parent()
				if world.is_node_ready():
					_anchor_sheet(first, terrain[label])
				else:
					world.ready.connect(_anchor_sheet.bind(first, terrain[label]), CONNECT_ONE_SHOT)
			else:
				var ridge := label.begins_with("Ridge")
				var tile := part(parent, label, terrain[label], land, ridge)
				if ridge:
					_fixed(tile)
		var rivers: Dictionary = sheet.get_meta("rivers", {})
		for label: String in rivers:
			part(water_parent, label, rivers[label], water, false)


func _anchor_sheet(first: MeshInstance3D, tile: Mesh) -> void:
	first.mesh = tile
	first.material_override = land
	first.global_transform = Transform3D.IDENTITY
	first.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
