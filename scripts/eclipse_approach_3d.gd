extends RefCounted

const CONTACT := preload("res://scripts/melee_contact_3d.gd")
const ROLE := MonsterRoles3D.Role
const Y := Vector3.UP
const PAIR_ALIGNMENT := 0.9510565  # 같은 행렬을 이루는 두 진행 벡터의 허용차 cos(18°)
const EPS := 0.00001


## 예고가 끝날 때의 예상 위치와 접근 방향. 실제 입장 기록과는 독립적이다.
class Stream:
	var lead: EnemyActor3D
	var mate: EnemyActor3D
	var armed: Vector3
	var velocity: Vector3
	var axis: Vector3


static func eligible(enemy: Variant, height: float) -> bool:
	if not CONTACT.ground_enemy(enemy) or enemy.current_hp <= 0 or absf(enemy.global_position.y - height) > CONTACT.HEIGHT_EPSILON:
		return false
	if enemy.get_meta("tier", "common") != "common" or enemy.is_in_group(&"ghosts_3d"):
		return false
	if enemy.role not in [-1, ROLE.CHARGER, ROLE.ASSASSIN, ROLE.BERSERKER, ROLE.GUARD, ROLE.DISRUPTOR]:
		return false
	return enemy.attack_range > 0.0 and enemy.attack_range <= EnemyActor3D.ATTACK_RANGE \
		and (enemy._climber == null or enemy._climber.phase != WallClimber3D.Phase.TOP)


static func clear_path(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, exclude: Array[RID] = []) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from + CONTACT.LIFT, to + CONTACT.LIFT, CONTACT.BLOCKERS)
	ray.hit_from_inside = true
	if not exclude.is_empty():
		ray.exclude = exclude
	return space.intersect_ray(ray).is_empty()


static func _ahead(foe: EnemyActor3D, delay: float) -> Vector3:
	return (foe.global_position + foe.velocity * delay).slide(Y)


static func _streams(foes: Array[EnemyActor3D], delay: float, radius: float) -> Array[Stream]:
	var pairs: Array[Stream] = []
	var points := PackedVector3Array()
	var headings := PackedVector3Array()
	var partners := PackedInt32Array()
	for foe in foes:
		points.append(_ahead(foe, delay))
		headings.append(foe.velocity.slide(Y).normalized())
	# 접근 방향이 비슷한 이웃과 묶어 후보 수가 적 수를 넘지 않게 한다.
	for i in foes.size():
		var closest := -1
		var score := INF
		for j in foes.size():
			if j == i or headings[i].dot(headings[j]) < PAIR_ALIGNMENT:
				continue
			var gap := points[i].distance_squared_to(points[j])
			if gap <= 4.0 * radius * radius and gap < score:
				score = gap
				closest = j
		partners.append(closest)
		if closest < 0 or (closest < i and partners[closest] == i):
			continue
		var a := foes[i]
		var b := foes[closest]
		var pair := Stream.new()
		pair.lead = a
		pair.mate = b
		pair.armed = (points[i] + points[closest]) * 0.5
		pair.velocity = (a.velocity + b.velocity).slide(Y) * 0.5
		pair.axis = pair.velocity.normalized()
		pairs.append(pair)
	return pairs


static func _crossing(a: Stream, b: Stream) -> Vector3:
	var offset := b.armed - a.armed
	var det := a.axis.cross(b.axis).y
	if absf(det) > 0.1:
		return a.armed + a.axis * (offset.cross(b.axis).y / det)
	# 정면에 가까운 두 축은 교점이 불안정해 가장 가까워지는 순간의 중점을 쓴다.
	var closing := a.velocity - b.velocity
	var t := offset.dot(closing) / closing.length_squared()
	return (a.armed + b.armed + (a.velocity + b.velocity) * t) * 0.5


static func _gate(pair: Stream, center: Vector3, minimum: float) -> Vector3:
	var remaining := (center - pair.armed).dot(pair.axis)
	var distance := clampf(remaining - 1.15, minimum, 8.5)
	return center - pair.axis * distance


## 예고 종료를 0초로 보아 이동선이 판정 원에 들어오고 나가는 시각을 돌려준다.
static func _interval(foe: EnemyActor3D, point: Vector3, radius: float, delay: float) -> Vector2:
	var offset := point - _ahead(foe, delay)
	var v := foe.velocity.slide(Y)
	var speed := v.length()
	var along := offset.dot(v) / speed
	var chord := radius * radius - (offset.length_squared() - along * along)
	if chord < -EPS:
		return Vector2(-1.0, -1.0)
	var half := sqrt(maxf(0.0, chord))
	return Vector2(maxf(0.0, (along - half) / speed), (along + half) / speed)


static func _passage(pair: Stream, gate: Vector3, center: Vector3, def: Dictionary) -> Array[Vector2]:
	var times: Array[Vector2] = []
	for foe in [pair.lead, pair.mate]:
		var entry := _interval(foe, gate, def.entry_radius, def.warning)
		var ring := _interval(foe, center, def.radius, def.warning)
		if entry.y < 0.0 or entry.x >= def.duration or ring.y < entry.x:
			return []
		# 입구를 지난 뒤 감속 구간에서 늦어진 시간만 더한다.
		for j in 2:
			var through := maxf(0.0, ring[j] - entry.x)
			ring[j] += minf(through / def.slow_factor, def.slow_time) * (1.0 - def.slow_factor)
		times.append(ring)
	return times


static func _meeting(a: Stream, b: Stream, origin: Vector3, reach: float, def: Dictionary) -> Dictionary:
	var dot := a.axis.dot(b.axis)
	if dot > cos(deg_to_rad(def.min_angle)) + EPS or a.lead == b.lead or a.lead == b.mate or a.mate == b.lead or a.mate == b.mate:
		return {}
	var center := _crossing(a, b)
	if center.distance_squared_to(origin) > reach * reach:
		return {}
	if (center - a.armed).dot(a.axis) <= 0.0 or (center - b.armed).dot(b.axis) <= 0.0:
		return {}
	var minimum := maxf(3.7, (def.entry_radius + 0.09) / sqrt((1.0 - dot) * 0.5))
	# 입구는 시전 시점의 무리보다 앞에 있으면서 두 판정 원이 겹치지 않아야 한다.
	var first := _gate(a, center, minimum)
	var second := _gate(b, center, minimum)
	if (first - a.armed + a.velocity * float(def.warning)).dot(a.axis) <= 0.0 \
			or (second - b.armed + b.velocity * float(def.warning)).dot(b.axis) <= 0.0:
		return {}
	if first.distance_to(second) <= 2.0 * def.entry_radius or first.distance_to(origin) > reach or second.distance_to(origin) > reach:
		return {}
	var left := _passage(a, first, center, def)
	if left.is_empty():
		return {}
	var right := _passage(b, second, center, def)
	var earliest := INF
	for p in left:
		for q in right:
			var t := maxf(p.x, q.x)
			if t < def.duration and t + def.tighten <= minf(p.y, q.y) + EPS:
				earliest = minf(earliest, t)
	if is_inf(earliest):
		return {}
	return {"center":center, "entries":[first,second], "eta":earliest, "angle":rad_to_deg(acos(clampf(dot, -1.0, 1.0)))}


static func _clear_plan(space: PhysicsDirectSpaceState3D, plan: Dictionary, origin: Vector3, a: Stream, b: Stream) -> bool:
	var center: Vector3 = plan.center
	if not clear_path(space, origin, center):
		return false
	for i in 2:
		var gate: Vector3 = plan.entries[i]
		var pair := a if i == 0 else b
		if not clear_path(space, gate, center) or not clear_path(space, origin, gate):
			return false
		if not clear_path(space, pair.lead.global_position, gate) or not clear_path(space, pair.mate.global_position, gate):
			return false
	return true


static func plan(caster: Node3D, reach: float, def: Dictionary) -> Dictionary:
	var origin := caster.global_position
	var space := caster.get_world_3d().direct_space_state
	var candidates: Array[EnemyActor3D] = []
	for e in EnemyGrid3D.near(caster.get_tree(), origin, reach):
		if not eligible(e, origin.y) or e.get_world_3d() != caster.get_world_3d():
			continue
		if e.state not in [EnemyActor3D.EnemyState.MOVE, EnemyActor3D.EnemyState.ATTACK]:
			continue
		if e.velocity.slide(Y).length_squared() < 0.01 or ElementSkills3D.is_stunned(e):
			continue
		if clear_path(space, origin, e.global_position):
			candidates.append(e)
	if candidates.size() < 4:
		return {}
	candidates.sort_custom(func(a, b): return a.get_instance_id() < b.get_instance_id())
	var packs := _streams(candidates, def.warning, def.entry_radius)
	var best := {}
	for i in packs.size():
		for j in range(i + 1, packs.size()):
			var proposal := _meeting(packs[i], packs[j], origin.slide(Y), reach, def)
			if proposal.is_empty() or (not best.is_empty() and proposal.eta >= best.eta - EPS):
				continue
			proposal.center.y = origin.y
			for side in 2:
				proposal.entries[side].y = origin.y
			if _clear_plan(space, proposal, origin, packs[i], packs[j]):
				best = proposal
	return best
