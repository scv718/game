extends RefCounted

const DIRECTORY := "res://assets/production/map_trees/"
const FILES := [
	"tree_small_pine_01", "tree_medium_pine_01", "tree_large_pine_01",
	"tree_small_broadleaf_01", "tree_medium_broadleaf_01", "tree_large_broadleaf_01",
]
static var _meshes := {}

static func species_at(world_z: float) -> int:
	return 0 if world_z < 0.0 else 3

static func mesh_for(variant: int, ash := false) -> QuadMesh:
	var key := variant + (FILES.size() if ash else 0)
	if not _meshes.has(key):
		var material := StandardMaterial3D.new()
		material.albedo_texture = load(DIRECTORY + FILES[variant] + ".png")
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		material.alpha_scissor_threshold = 0.5
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.billboard_keep_scale = true
		material.roughness = 1.0
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.albedo_color = Color(0.80, 0.80, 0.76) if variant < 3 else Color(0.77, 0.68, 0.76)
		if ash:
			material.albedo_color = Color(0.46, 0.36, 0.56)
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		quad.center_offset.y = 0.45
		quad.material = material
		_meshes[key] = quad
	return _meshes[key]

static func add_batch(parent: Node3D, transforms: Array, variant: int, ash := false) -> void:
	if transforms.is_empty():
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh_for(variant, ash)
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
