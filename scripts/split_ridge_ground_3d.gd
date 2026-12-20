extends RefCounted

## 고정 지면 위를 움직이는 단면이다. 실제 벽이나 항법 장애물을 만들지 않는다.
const Sight := preload("res://scripts/path_snare_3d.gd")
const Body := preload("res://scripts/melee_contact_3d.gd")
const Y := Vector3.UP
const EPS := 0.00001
const SKIN := 0.003
const PITCH := 0.12


static func grounded(node: Node3D, enemy: Variant) -> bool:
	return Body.ground_enemy(enemy) and enemy.current_hp > 0 and enemy.get_world_3d() == node.get_world_3d() \
		and absf(enemy.global_position.y) <= Body.HEIGHT_EPSILON \
		and (enemy._climber == null or enemy._climber.phase != WallClimber3D.Phase.TOP)


## 한 물리 틱 중 적의 발과 움직이는 단면이 겹친 최초 비율. 예측과 실전에서 같은 폭을 쓴다.
static func contact(a: Vector3, b: Vector3, axis: Vector3, front: float, end: float, half: float) -> float:
	var side := axis.cross(Y)
	var d := a.dot(axis) - front
	var delta := (b - a).dot(axis) - (end - front)
	if absf(delta) > EPS:
		var t := -d / delta
		if t >= -EPS and t <= 1.0 + EPS and absf(a.lerp(b, t).dot(side)) <= half + EPS:
			return clampf(t, 0.0, 1.0)
		return INF
	if absf(d) > EPS:
		return INF
	var x := a.dot(side)
	if absf(x) <= half + EPS:
		return 0.0
	var vx := (b - a).dot(side)
	if absf(vx) <= EPS:
		return INF
	var entry := (signf(x) * half - x) / vx
	return clampf(entry, 0.0, 1.0) if entry >= -EPS and entry <= 1.0 + EPS else INF


static func _down(space: PhysicsDirectSpaceState3D, p: Vector3) -> Dictionary:
	if not WorldCoords3D.is_in_bounds_xz(p):
		return {}
	var ray := PhysicsRayQueryParameters3D.create(p + Y * 0.38, p - Y * 0.18, CollisionLayers3D.GROUND)
	ray.hit_from_inside = true
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y < 0.95 or absf(hit.position.y - p.y) > Body.HEIGHT_EPSILON:
		return {}
	return hit


static func supported(node: Node3D, p: Vector3) -> bool:
	return not _down(node.get_world_3d().direct_space_state, p).is_empty()


## 본편 바닥은 평평한 큰 상자 하나다. 사각형 전체가 그 위에 있는 경우만 추가 표본 검사를 생략한다.
static func _one_floor(hit: Dictionary, a: Vector3, b: Vector3, wing: Vector3) -> bool:
	if not hit.collider is StaticBody3D:
		return false
	var body: StaticBody3D = hit.collider
	var col := body.shape_owner_get_owner(body.shape_find_owner(hit.shape)) as CollisionShape3D
	if not col or not col.shape is BoxShape3D or not col.global_basis.is_equal_approx(Basis.IDENTITY):
		return false
	var ext: Vector3 = col.shape.size * 0.5
	for p: Vector3 in [a + wing, a - wing, b + wing, b - wing]:
		var d := p - col.global_position
		if absf(d.x) > ext.x or absf(d.z) > ext.z or not WorldCoords3D.is_in_bounds_xz(p):
			return false
	return true


static func _floor_limit(space: PhysicsDirectSpaceState3D, start: Vector3, dir: Vector3, wing: Vector3, size: float) -> float:
	var hit := _down(space, start)
	if hit.is_empty():
		return 0.0
	if _one_floor(hit, start, start + dir * size, wing):
		return size
	var steps := maxi(1, ceili(size / PITCH))
	for i in steps + 1:
		var p := start + dir * (size * i / steps)
		if _down(space, p).is_empty() or _down(space, p + wing).is_empty() or _down(space, p - wing).is_empty():
			return size * maxi(i - 1, 0) / steps
	return size


## 닫힘 신호가 물리 서버보다 한 틱 앞설 수 있다. 회전된 문 상자와 전면 선분을 네 축에 투영한다.
static func _gate_limit(col: CollisionShape3D, start: Vector3, dir: Vector3, wing: Vector3, size: float) -> float:
	var offset := start - col.global_position
	var ext: Vector3 = col.shape.size * 0.5
	var basis := col.global_basis
	if absf(offset.y + 0.6) > ext.y * basis.y.length() + 0.5:
		return size
	var lo := 0.0
	var hi := size
	for n: Vector3 in [dir, dir.cross(Y), basis.x.normalized(), basis.z.normalized()]:
		var r := absf(basis.x.dot(n)) * ext.x + absf(basis.z.dot(n)) * ext.z + absf(wing.dot(n))
		var x := offset.dot(n)
		var v := dir.dot(n)
		if absf(v) < EPS:
			if absf(x) > r:
				return size
			continue
		var u := (-r - x) / v
		var w := (r - x) / v
		lo = maxf(lo, minf(u, w))
		hi = minf(hi, maxf(u, w))
		if lo > hi:
			return size
	return maxf(0.0, lo - SKIN)


## 양쪽 가장자리도 지형 충돌에 포함한다. 높이 차가 있거나 지면이 끊긴 쪽만 멈춘다.
static func limit(node: Node3D, start: Vector3, dir: Vector3, size: float, half: float) -> float:
	if size <= EPS:
		return 0.0
	var world := node.get_world_3d()
	var space := world.direct_space_state
	var side := dir.cross(Y)
	var wing := side * half
	var q := PhysicsShapeQueryParameters3D.new()
	var edge := BoxShape3D.new()
	edge.size = Vector3(SKIN * 2.0, 1.0, half * 2.0)
	q.shape = edge
	q.transform = Transform3D(Basis(dir, Y, side), start + Y * (0.5 + Body.HEIGHT_EPSILON))
	q.collision_mask = CollisionLayers3D.MASK_ACTOR_SOLID
	if not space.intersect_shape(q, 1).is_empty():
		return 0.0
	q.motion = dir * size
	var safe := size * space.cast_motion(q)[0]
	for gate in node.get_tree().get_nodes_in_group(&"gates_3d"):
		if gate is Gate3D and gate.is_closed() and gate.get_world_3d() == world:
			var col := gate.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
			if col and col.shape is BoxShape3D:
				safe = _gate_limit(col, start, dir, wing, safe)
	return _floor_limit(space, start, dir, wing, safe)


static func connected(node: Node3D, a: Vector3, b: Vector3) -> bool:
	if not Sight.path_open(node, a, b):
		return false
	var dir := b - a
	return _floor_limit(node.get_world_3d().direct_space_state, a, dir.normalized(), Vector3.ZERO, dir.length()) >= dir.length() - EPS \
		and supported(node, b)
