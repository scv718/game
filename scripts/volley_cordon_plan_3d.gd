extends RefCounted

## 발사 표식에서 한 번만 예측한다. 낙하 중에는 어떤 적도 따라가지 않는다.
const Ground := preload("res://scripts/path_snare_3d.gd")
const Body := preload("res://scripts/melee_contact_3d.gd")
const Y := Vector3.UP
const MIN_COLUMN := 4
const HEADING := 0.70710678  # 방어점을 향하는 45도 이내의 움직임
const STEP := 0.5

var points := PackedVector3Array()
var forecast := PackedInt32Array([0, 0, 0])


class Runner:
	var at: Vector3
	var heading: Vector3
	var distance: float
	var id: int
	var ahead := PackedVector3Array()


static func grounded(node: Node3D, enemy: Variant) -> bool:
	return Body.ground_enemy(enemy) and enemy.current_hp > 0 and enemy.get_world_3d() == node.get_world_3d() \
		and absf(enemy.global_position.y) <= Body.HEIGHT_EPSILON \
		and (enemy._climber == null or enemy._climber.phase != WallClimber3D.Phase.TOP)


## 바닥 높이가 달라지거나 두 지점 사이에 틈이 있으면 한 길목으로 묶지 않는다.
static func connected(node: Node3D, a: Vector3, b: Vector3) -> bool:
	if not Ground.path_open(node, a, b):
		return false
	var space := node.get_world_3d().direct_space_state
	var down := PhysicsRayQueryParameters3D.new()
	down.collision_mask = CollisionLayers3D.GROUND
	down.hit_from_inside = true
	var n := maxi(1, ceili(a.distance_to(b) / STEP))
	for i in range(n, 0, -1):
		var p := a.lerp(b, float(i) / n)
		down.from = p + Y * 0.4
		down.to = p - Y * 0.2
		var hit := space.intersect_ray(down)
		if hit.is_empty() or hit.normal.y < 0.95 or absf(hit.position.y) > Body.HEIGHT_EPSILON:
			return false
		# 본편의 평평한 바닥 한 상자 안에 양 끝이 있으면 중간에도 바닥이 있다.
		if i == n and n > 1 and hit.collider is StaticBody3D:
			var body: StaticBody3D = hit.collider
			var shape := body.shape_owner_get_owner(body.shape_find_owner(hit.shape)) as CollisionShape3D
			if shape != null and shape.shape is BoxShape3D and shape.global_basis.is_equal_approx(Basis.IDENTITY):
				var local := a - shape.global_position
				var half_size: Vector3 = shape.shape.size * 0.5
				if absf(local.x) <= half_size.x and absf(local.z) <= half_size.z:
					return true
	return true


static func sight(caster: MercenaryActor3D, origin: Vector3, p: Vector3) -> bool:
	if caster.on_wall:
		return Ground.path_open(caster, origin, p)
	return connected(caster, WorldCoords3D.flatten(origin), p)


static func _column(caster: MercenaryActor3D, origin: Vector3, reach: float, def: Dictionary) -> Array[Runner]:
	var group: Array[Runner] = []
	for enemy in EnemyGrid3D.near(caster.get_tree(), origin, reach):
		if not grounded(caster, enemy) or ElementSkills3D.is_stunned(enemy):
			continue
		var e: EnemyActor3D = enemy
		var at := WorldCoords3D.flatten(e.global_position)
		if WorldCoords3D.distance_xz(origin, at) > caster._attack_range(e):
			continue
		var v := e.velocity.slide(Y)
		if v.length_squared() <= 0.01:
			continue
		if e.get_slide_collision_count() > 0:
			v = e.get_real_velocity().slide(Y)
		var toward := WorldCoords3D.flatten(caster.defense_point) - at
		if v.length_squared() <= 0.01 or v.normalized().dot(toward.normalized()) < HEADING:
			continue
		var runner := Runner.new()
		runner.at = at
		runner.heading = v.normalized()
		runner.id = e.get_instance_id()
		runner.distance = toward.length_squared()
		# 방어점에 가장 가까워진 뒤 계속 뚫고 들어간다고 가정하지 않는다.
		var nearest := toward.dot(v) / v.length_squared()
		for i in 3:
			runner.ahead.append(at + v * minf(nearest, def.delay + def.gap * i))
		group.append(runner)
	if group.size() < MIN_COLUMN:
		return []
	var bounds := AABB(group[0].ahead[0], Vector3.ZERO)
	for runner in group:
		bounds = bounds.expand(runner.ahead[0])
	if bounds.size.length_squared() <= float(def.radius) * float(def.radius):
		return []  # 모두 한 곳에 모이면 사선과 구역 조합을 검사할 필요가 없다.
	group = group.filter(func(r: Runner): return sight(caster, origin, r.at))
	group.sort_custom(func(a: Runner, b: Runner):
		return a.distance < b.distance if a.distance != b.distance else a.id < b.id)
	return group


static func predict(caster: MercenaryActor3D, origin: Vector3, reach: float, def: Dictionary):
	if not is_instance_valid(caster) or not caster.is_inside_tree() or not caster.alive \
			or caster.is_queued_for_deletion() or caster.get_tree().paused or caster.merc_data == null \
			or caster.merc_data.merc_class != MercenaryData.MercClass.ARCHER \
			or (not caster.on_wall and absf(origin.y) > Body.HEIGHT_EPSILON):
		return null
	var column := _column(caster, origin, reach, def)
	if column.size() < MIN_COLUMN:
		return null
	# 가장 가까운 유효 선두부터 검사한다. 이미 지난 선두를 후속 구역에 다시 세지 않는다.
	for lead in column:
		var plan := new()
		var axis := -lead.heading
		for i in 3:
			plan.points.append(lead.ahead[0] + axis * float(def.spacing) * i)
		if not plan._has_tail(column, lead, def.radius):
			continue
		if plan._clear(caster, origin, reach) and plan._occupied(caster, column, lead, def.radius):
			return plan
	return null


## 첫 반경을 벗어난 후속 대열이 없으면 지면 조회를 반복하지 않는다.
func _has_tail(group: Array[Runner], lead: Runner, radius: float) -> bool:
	for runner in group:
		if runner.distance < lead.distance or (points[0] - runner.ahead[0]).dot(lead.heading) <= radius:
			continue
		if runner.heading.dot(lead.heading) >= HEADING and (points[1].distance_squared_to(runner.ahead[1]) <= radius * radius \
				or points[2].distance_squared_to(runner.ahead[2]) <= radius * radius):
			return true
	return false


func _occupied(caster: MercenaryActor3D, group: Array[Runner], lead: Runner, radius: float) -> bool:
	# 네 명 조건은 방어점으로 오는 사거리 내의 전체 대열에 한 번만 적용한다.
	var zones := 0
	for runner in group:
		if runner.distance < lead.distance or runner.heading.dot(lead.heading) < HEADING:
			continue
		# 방어점의 반대편에서 접근하거나 다른 길로 지나가는 대열은 합치지 않는다.
		if (runner.ahead[0] - points[0]).slide(lead.heading).length_squared() > 4.0 * radius * radius:
			continue
		for i in 3:
			if points[i].distance_squared_to(runner.ahead[i]) > radius * radius:
				continue
			# 같은 횡대의 양 끝을 억지로 두 구역으로 나누지 않는다.
			if i > 0 and (points[0] - runner.ahead[0]).dot(lead.heading) <= radius:
				continue
			if not connected(caster, runner.at, runner.ahead[i]) or not Ground.path_open(caster, points[i], runner.ahead[i]):
				continue
			if forecast[i] == 0:
				zones += 1
			forecast[i] += 1
			break
	return zones >= 2 and forecast[0] > 0


func _clear(caster: MercenaryActor3D, origin: Vector3, reach: float) -> bool:
	for i in points.size():
		var p := points[i]
		var allowed := reach if NightLight3D.lit_at(caster.get_tree(), p) else reach * NightLight3D.DARK_RANGE
		if WorldCoords3D.distance_xz(origin, p) > allowed or not Ground.floor_clear(caster, p, false):
			return false
		if not sight(caster, origin, p) or (i > 0 and not connected(caster, points[i - 1], p)):
			return false
	return true
