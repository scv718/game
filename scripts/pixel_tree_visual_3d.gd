extends RefCounted

const FOREST_CELL := 544.0
const DIRECTORY := "res://assets/production/map_trees/"
const CANOPY := preload("res://assets/production/landscape/woodland.res")
const WIND := preload("res://shaders/village_tree_wind.gdshader")
const WINTER := preload("res://assets/production/northern_terrain/winter_pines.gdshader")
static var use_hq := true
const FILES := [
	"tree_small_pine_01", "tree_medium_pine_01", "tree_large_pine_01",
	"tree_small_broadleaf_01", "tree_medium_broadleaf_01", "tree_large_broadleaf_01",
]
static var _meshes := {}

static func species_at(world_z: float) -> int:
	return 0 if world_z < 0.0 else 3

static func mesh_for(variant: int, ash := false) -> QuadMesh:
	var key := variant + (FILES.size() if ash else 0) + (0 if use_hq else 2 * FILES.size())
	if not _meshes.has(key):
		var material := ShaderMaterial.new()
		material.shader = WINTER if variant < 3 and not ash else WIND
		if use_hq:
			material.set_shader_parameter("foliage", CANOPY)
			material.set_shader_parameter("atlas_row", float(variant))
		else:
			material.set_shader_parameter("foliage", load(DIRECTORY + FILES[variant] + ".png"))
		var tint := Color.WHITE if use_hq else Color(0.80, 0.80, 0.76)
		material.set_shader_parameter("tint", Color(0.46, 0.36, 0.56) if ash else tint)
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		quad.center_offset.y = 0.457 if use_hq else 0.45
		quad.material = material
		_meshes[key] = quad
	return _meshes[key]

static func add_batch(parent: Node3D, transforms: Array, variant: int, ash := false) -> void:
	if transforms.is_empty():
		return
	# The outer forest covers the whole map. Small groups cull as before,
	# but a view of the town no longer submits every tree in the wilderness.
	if transforms.size() < 650:
		_draw(parent, transforms, mesh_for(variant, ash))
		return
	var cells := {}
	for xf: Transform3D in transforms:
		var key := Vector2i(roundi(xf.origin.x / FOREST_CELL), roundi(xf.origin.z / FOREST_CELL))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(xf)
	for group: Array in cells.values():
		_draw(parent, group, mesh_for(variant, ash))


static func _draw(parent: Node3D, transforms: Array, quad: QuadMesh) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = quad
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
