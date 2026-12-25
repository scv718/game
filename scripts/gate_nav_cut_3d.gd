extends RefCounted

## 성문 길목을 큰 길 지도에서 떼어 내는 계산(2026-12-26, NavigationManager3D 전용).
## 성문 자리(직사각형)에 걸친 다각형을 큰 지도에서 빼서 성문마다 지도 두 장으로 돌려준다.
##  - 열림: 빼낸 다각형 그대로. 큰 지도와 합치면 떼기 전과 똑같은 지도다.
##  - 닫힘: 같은 다각형에서 성문 자리만 도려낸 조각.
## 노드를 건드리지 않아 일꾼 스레드에서 불러도 된다.
## shortcut: 다각형 하나는 성문 하나에만 속한다. 두 성문이 한 다각형을 나눌 만큼 가까워지면 함께 묶어야 한다.

const ON_LINE := 0.01
const TOP := 3.0   # 성문 바닥보다 이만큼 높은 면(성문 탑 꼭대기)은 성문이 막지 않는다


## boxes: [{"xf": 성문 → 지도 Transform3D, "half": Vector2(로컬 x·z 반폭)}]. mesh에서 길목을 빼고 성문마다 [열림, 닫힘]을 돌려준다.
static func cut(mesh: NavigationMesh, boxes: Array) -> Array:
	var verts := mesh.vertices
	var kept: Array = mesh.get("polygons")
	var out := []
	for box in boxes:
		var inv: Transform3D = (box.xf as Transform3D).affine_inverse()
		var half: Vector2 = box.half
		var reach := half.length()
		var at: Vector3 = box.xf.origin
		var sides := [[0, 1.0, half.x], [0, -1.0, half.x], [2, 1.0, half.y], [2, -1.0, half.y]]
		var splits := {}   # 나뉜 변(작은 번호, 큰 번호) → 새 꼭짓점. 변을 함께 쓰는 조각끼리 같은 점을 쓴다
		var whole := []
		var rest := []
		var far := []
		for poly: PackedInt32Array in kept:
			if _is_far(poly, verts, at, reach):
				far.append(poly)
				continue
			var inside := poly
			var outside := []
			for side in sides:
				var parts := _split(inside, verts, inv, side, splits)
				inside = parts[0]
				if parts[1].size() >= 3:
					outside.append(parts[1])
				if inside.size() < 3:
					break
			if inside.size() < 3:
				far.append(poly)   # 성문 자리 옆을 스치기만 한다
				continue
			whole.append(poly)
			rest.append_array(outside)
		kept = far
		out.append([_mesh_of(whole, verts, mesh), _mesh_of(rest.map(func(p): return _with_splits(p, splits)), verts, mesh)])
	mesh.set("polygons", kept)
	return out


static func _is_far(poly: PackedInt32Array, verts: PackedVector3Array, at: Vector3, reach: float) -> bool:
	var west := true
	var east := true
	var north := true
	var south := true
	var above := true
	for i in poly:
		var d := verts[i] - at
		west = west and d.x < -reach
		east = east and d.x > reach
		north = north and d.z < -reach
		south = south and d.z > reach
		above = above and d.y > TOP
	return west or east or north or south or above


## 볼록 다각형을 직선 하나로 나눈다 → [안쪽, 바깥쪽].
static func _split(poly: PackedInt32Array, verts: PackedVector3Array, inv: Transform3D, side: Array, splits: Dictionary) -> Array:
	var dist := PackedFloat32Array()
	for i in poly:
		var d: float = (inv * verts[i])[side[0]] * side[1] - side[2]
		dist.append(0.0 if absf(d) < ON_LINE else d)
	var inside := PackedInt32Array()
	var outside := PackedInt32Array()
	var has_in := false
	var has_out := false
	for n in poly.size():
		var a := poly[n]
		var b := poly[(n + 1) % poly.size()]
		var da := dist[n]
		var db := dist[(n + 1) % poly.size()]
		if da <= 0.0:
			inside.append(a)
			has_in = has_in or da < 0.0
		if da >= 0.0:
			outside.append(a)
			has_out = has_out or da > 0.0
		if da * db < 0.0:
			var key := Vector2i(mini(a, b), maxi(a, b))
			if not splits.has(key):
				splits[key] = verts.size()
				verts.append(verts[a].lerp(verts[b], da / (da - db)))
			inside.append(splits[key])
			outside.append(splits[key])
	return [inside if has_in else PackedInt32Array(), outside if has_out else PackedInt32Array()]


## 옆 조각이 나눈 변에 같은 점을 넣는다(변이 똑같아야 한 지도 안에서 이어진다).
static func _with_splits(poly: PackedInt32Array, splits: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	for n in poly.size():
		out.append(poly[n])
		_between(poly[n], poly[(n + 1) % poly.size()], splits, out)
	return out


static func _between(a: int, b: int, splits: Dictionary, out: PackedInt32Array) -> void:
	var mid: int = splits.get(Vector2i(mini(a, b), maxi(a, b)), -1)
	if mid < 0:
		return
	_between(a, mid, splits, out)
	out.append(mid)
	_between(mid, b, splits, out)


static func _mesh_of(polys: Array, verts: PackedVector3Array, like: NavigationMesh) -> NavigationMesh:
	var out := NavigationMesh.new()
	out.cell_size = like.cell_size
	out.cell_height = like.cell_height
	var own := {}
	var points := PackedVector3Array()
	var faces := []
	for poly: PackedInt32Array in polys:
		var mine := PackedInt32Array()
		for i in poly:
			if not own.has(i):
				own[i] = points.size()
				points.append(verts[i])
			mine.append(own[i])
		faces.append(mine)
	out.vertices = points
	out.set("polygons", faces)
	return out
