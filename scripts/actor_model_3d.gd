extends RefCounted
class_name ActorModel3D

## 통합(2026-10-27): 용병/적 캡슐 placeholder를 low-poly 캐릭터 GLB로 교체한다.
## - 캡슐(BodyVisual)은 숨기기만 한다. 기존 hit flash 재질 경로와 테스트 계약은 그대로 둔다.
## - 아트 GLB는 +Z를 정면으로 export되고, 액터의 yaw 규약(atan2(-x, -z))은 -Z가 정면이므로
##   180도 회전한 피벗 아래에 붙인다. 피벗은 Visual의 자식이라 회전은 기존 코드가 그대로 맡는다.
## - 재질은 툰 확산 + 개별 복제본이라, 같은 모델을 쓰는 다른 액터에 피격 발광이 번지지 않는다.

const MERC := "res://assets/production/lowpoly_chars/merc.glb"
const RAIDER := "res://assets/production/lowpoly_chars/raider.glb"
const VILLAGER := "res://assets/production/lowpoly_chars/villager.glb"
const PIVOT_NAME := "ArtModel"


## visual 아래에 모델을 붙이고 body_mesh를 숨긴다. 실패하면 캡슐을 그대로 둔다.
static func attach(visual: Node3D, body_mesh: MeshInstance3D, glb_path: String) -> Node3D:
	if visual == null or not ResourceLoader.exists(glb_path):
		return null
	var scene := load(glb_path) as PackedScene
	if scene == null:
		return null
	var pivot := Node3D.new()
	pivot.name = PIVOT_NAME
	pivot.rotation.y = PI
	pivot.add_child(scene.instantiate())
	visual.add_child(pivot)
	_toon(pivot)
	if body_mesh != null:
		body_mesh.visible = false
	return pivot


## 피격 발광을 모델 재질에도 반영한다(모델이 없으면 아무것도 안 한다).
static func set_flash(visual: Node3D, on: bool, color: Color = Color(0.9, 0.15, 0.1)) -> void:
	var pivot := visual.get_node_or_null(PIVOT_NAME) if visual != null else null
	if pivot != null:
		_flash(pivot, on, color)


static func _flash(node: Node, on: bool, color: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var mat := mi.get_surface_override_material(s) as StandardMaterial3D
			if mat != null:
				mat.emission_enabled = on
				mat.emission = color
	for c in node.get_children():
		_flash(c, on, color)


static func _toon(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var base := mi.mesh.surface_get_material(s)
				var mat := (base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
				mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				mat.roughness = 1.0
				mi.set_surface_override_material(s, mat)
	for c in node.get_children():
		_toon(c)
