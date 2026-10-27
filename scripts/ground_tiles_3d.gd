extends Node3D
class_name GroundTiles3D

## 통합(2026-10-27): 마을 중심부 지면을 low-poly 잔디 타일(4 x 4)로 덮는다.
## 기존 절차적 지면 셰이더의 고주파 노이즈가 픽셀 렌더에서 지글거리므로, 사람이 오가는
## 마을 범위만 평평한 색면 타일로 바꾼다. 바깥(숲·강·부패지)은 기존 지면을 그대로 쓴다.
## - MultiMesh 하나(GLB 메시 단위)로 그려 드로우콜을 늘리지 않는다.
## - 가장자리는 타원 + 결정적 해시로 들쭉날쭉하게 잘라 사각 경계가 보이지 않게 한다.
## - 시각 전용: 충돌·내비게이션은 기존 Ground(StaticBody3D)가 맡는다.

const GRASS := preload("res://assets/production/lowpoly_env/ground_grass.glb")
const TILE := 4.0
const CENTER := Vector2(2.0, 0.0)
## 기본 카메라(낮 줌 2.0, 밤 줌 1.5) 화면 밖까지 덮어 경계가 거의 보이지 않게 한다.
const RADIUS := Vector2(110.0, 80.0)
const Y := 0.006


func _ready() -> void:
	var cells: Array[Transform3D] = []
	var nx := int(ceil(RADIUS.x / TILE)) + 1
	var nz := int(ceil(RADIUS.y / TILE)) + 1
	for iz in range(-nz, nz + 1):
		for ix in range(-nx, nx + 1):
			var c := CENTER + Vector2(ix, iz) * TILE
			var e := Vector2((c.x - CENTER.x) / RADIUS.x, (c.y - CENTER.y) / RADIUS.y).length()
			if e > 1.0 - 0.18 * _hash(ix, iz, 1):
				continue
			# 90도 단위 회전으로 반복 패턴을 흐린다.
			var basis := Basis(Vector3.UP, PI * 0.5 * float(int(_hash(ix, iz, 2) * 4.0) % 4))
			cells.append(Transform3D(basis, Vector3(c.x, Y, c.y)))
	var src := GRASS.instantiate() as Node3D
	_build(src, Transform3D.IDENTITY, cells)
	src.free()


func get_tile_count() -> int:
	var mmi := get_child(0) as MultiMeshInstance3D if get_child_count() > 0 else null
	return mmi.multimesh.instance_count if mmi != null else 0


func _build(node: Node, parent_xf: Transform3D, cells: Array[Transform3D]) -> void:
	var xf := parent_xf
	if node is Node3D:
		xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh := ((node as MeshInstance3D).mesh as Mesh).duplicate() as Mesh
		for s in mesh.get_surface_count():
			var base := mesh.surface_get_material(s)
			var mat := (base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
			mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			mat.roughness = 1.0
			mesh.surface_set_material(s, mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = cells.size()
		for i in cells.size():
			mm.set_instance_transform(i, cells[i] * xf)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "GrassTiles"
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	for c in node.get_children():
		_build(c, xf, cells)


static func _hash(x: int, z: int, salt: int) -> float:
	var h := (x * 73856093) ^ (z * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 13)) * 1274126177
	return float(h & 0xFFFF) / 65535.0
