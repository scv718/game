extends RefCounted

const DIRECTORY := "res://assets/production/map_trees/"
## 2026-11-20 외부 고퀄 시안: PixelLab generate-with-style 나무(내부 그림 질감 참고). 끄면 예전 나무.
const HQ_DIRECTORY := "res://assets/production/map_trees_hq/"
const SELECTED_DIRECTORY := "res://assets/production/map_trees_selected/"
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
	var key := variant + (FILES.size() if ash else 0)
	if not _meshes.has(key):
		var material := ShaderMaterial.new()
		material.shader = WINTER if variant < 3 and not ash else WIND
		# 2026-12-11 사용자: 큰 HQ 소나무의 노란 광택이 튀어 어두운 중간 소나무 그림으로 대체(크기는 배치 배율 그대로).
		var hq: String = HQ_DIRECTORY + ("tree_medium_pine_01" if variant == 2 else FILES[variant]) + ".png"
		var selected: String = SELECTED_DIRECTORY + FILES[variant] + ".png"
		if variant >= 3 and ResourceLoader.exists(selected):
			hq = selected
		var high_detail := use_hq and ResourceLoader.exists(hq)
		material.set_shader_parameter("foliage", load(hq if high_detail else DIRECTORY + FILES[variant] + ".png"))
		var tint := Color(0.80, 0.80, 0.76) if variant < 3 else Color(0.77, 0.68, 0.76)
		if high_detail:
			tint = Color(0.86, 0.86, 0.84) if variant < 3 else Color(0.9, 0.88, 0.9)
		material.set_shader_parameter("tint", Color(0.46, 0.36, 0.56) if ash else tint)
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
