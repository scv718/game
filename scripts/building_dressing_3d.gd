extends RefCounted
class_name BuildingDressing3D

## low-poly 모델을 게임에 붙일 때 쓰는 공용 손질: 그림자 끄기·만화풍 재질·모양 그대로의 충돌.

static var _solid_shapes: Dictionary = {}


## 작업장·시설 low-poly 모델을 Visual 아래에 붙이고 기존 placeholder(상자·작물 줄)는 숨긴다.
## placeholder 노드는 남겨 둔다(크기를 읽는 테스트·도구 호환). 모델이 없으면 null.
static func attach_model(visual: Node3D, path: String) -> Node3D:
	if visual == null or not ResourceLoader.exists(path):
		return null
	for child in visual.get_children():
		if child is Node3D:
			(child as Node3D).visible = false
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.name = "ArtModel"
	visual.add_child(model)
	_toon_no_shadow(model)
	attach_solid_collision(model)
	return model

static func attach_solid_collision(node: Node3D) -> void:
	if node is MeshInstance3D and node.mesh != null and not node.has_node("SolidCollision"):
		var shape := _solid_shapes.get(node.mesh) as ConcavePolygonShape3D
		if shape == null:
			shape = node.mesh.create_trimesh_shape()
			if shape != null:
				shape.backface_collision = true
				_solid_shapes[node.mesh] = shape
		if shape != null:
			var body := StaticBody3D.new()
			body.name = "SolidCollision"
			body.collision_layer = CollisionLayers3D.BUILDING
			body.collision_mask = 0
			body.add_to_group("building_model_colliders_3d")
			var collision := CollisionShape3D.new()
			collision.shape = shape
			body.add_child(collision)
			node.add_child(body)
	for child in node.get_children():
		if child is Node3D:
			attach_solid_collision(child)


static func add_detail(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var detail := MeshInstance3D.new()
	detail.name = mesh.resource_name
	detail.mesh = mesh
	detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(detail)
	return detail


static func _toon_no_shadow(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var base := mi.mesh.surface_get_material(s)
				var mat := (base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
				mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				mat.roughness = 1.0
				mi.set_surface_override_material(s, mat)
	for c in node.get_children():
		_toon_no_shadow(c)
