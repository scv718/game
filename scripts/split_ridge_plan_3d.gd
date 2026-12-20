extends RefCounted

## 지팡이 표식에서 대열을 한 번 고른다. 시전 뒤에는 적이나 방어점이 이동해도 축을 다시 조준하지 않는다.
const Ground := preload("res://scripts/split_ridge_ground_3d.gd")
const Y := Vector3.UP
const TOWARD := 0.70710678
const PARALLEL := 0.8660254
const MIN_COUNT := 3

var start: Vector3
var axis: Vector3
var rays := PackedVector3Array()
var limits := PackedFloat32Array()
var forecast := PackedInt32Array()
var _score := 0


class Member:
	var id: int
	var at: Vector3
	var ahead: Vector3
	var finish: Vector3
	var moving_until: float
	var out: Vector3
	var distance: float
	var post: Node3D
	var incoming := false


## 같은 층의 수비수 또는 실제로 맞닿은 같은 성문을 공격하고 있으면 멈춘 선두도 인정한다.
static func _post(e: EnemyActor3D) -> Node3D:
	if e.state == EnemyActor3D.EnemyState.GATE_ATTACK:
		if not is_instance_valid(e.get_gate_target()):
			return null
		var gate := e.get_gate_target() as Gate3D
		if is_instance_valid(gate) and gate.is_inside_tree() and gate.is_closed() and not gate.is_queued_for_deletion() \
				and WorldCoords3D.distance_xz(gate.global_position, e.global_position) <= EnemyActor3D.GATE_ATTACK_RANGE * 1.5:
			return gate
	if e.state != EnemyActor3D.EnemyState.ATTACK or not is_instance_valid(e._target):
		return null
	var defender := e._target as MercenaryActor3D
	if is_instance_valid(defender) and defender.is_inside_tree() and defender.alive and not defender.on_wall \
			and not defender.is_queued_for_deletion() and absf(defender.global_position.y) <= Ground.Body.HEIGHT_EPSILON \
			and Ground.Body.open_path(e, defender) and Ground.connected(e, WorldCoords3D.flatten(e.global_position), WorldCoords3D.flatten(defender.global_position)):
		return defender
	return null


static func _read(caster: MercenaryActor3D, e: EnemyActor3D, def: Dictionary) -> Member:
	if ElementSkills3D.is_stunned(e) or e._panic_left > 0.0 or is_instance_valid(e._shadow_decoy):
		return null
	var unit := Member.new()
	unit.at = WorldCoords3D.flatten(e.global_position)
	unit.id = e.get_instance_id()
	unit.post = _post(e)
	if e.state == EnemyActor3D.EnemyState.ATTACK and is_instance_valid(e._target) and e._target is MercenaryActor3D and unit.post == null:
		return null
	var toward := WorldCoords3D.flatten(caster.defense_point) - unit.at
	var v := e.velocity.slide(Y)
	if e.get_slide_collision_count() > 0:
		v = e.get_real_velocity().slide(Y)
	var until := 0.0
	if v.length_squared() > 0.01:
		unit.incoming = v.normalized().dot(toward.normalized()) >= TOWARD
		until = maxf(0.0, toward.dot(v) / v.length_squared())
	if unit.post != null:
		var to_post := WorldCoords3D.flatten(unit.post.global_position) - unit.at
		if unit.post is Gate3D or to_post.length() <= e.attack_range + Ground.EPS:
			v = Vector3.ZERO
			unit.incoming = false
		elif v.normalized().dot(to_post.normalized()) < TOWARD:
			unit.post = null
		else:
			until = maxf(0.0, (to_post.length() - e.attack_range) / v.length())
	if not unit.incoming and unit.post == null:
		return null
	if not Ground.connected(caster, WorldCoords3D.flatten(caster.global_position), unit.at):
		return null
	unit.distance = toward.length_squared()
	unit.out = -v.normalized()
	unit.ahead = unit.at + v * minf(until, def.delay)
	unit.moving_until = clampf((until - def.delay) / float(def.travel), 0.0, 1.0)
	unit.finish = unit.ahead + v * float(def.travel) * unit.moving_until
	return unit


static func predict(caster: MercenaryActor3D, reach: float, def: Dictionary):
	if not is_instance_valid(caster) or not caster.is_inside_tree() or caster.is_queued_for_deletion() \
			or caster.get_tree().paused or not caster.alive or caster.merc_data == null or caster.on_wall \
			or caster.merc_data.merc_class != MercenaryData.MercClass.MAGE \
			or absf(caster.global_position.y) > Ground.Body.HEIGHT_EPSILON:
		return null
	var column: Array[Member] = []
	var pressure := {}
	for enemy in EnemyGrid3D.near(caster.get_tree(), caster.global_position, reach):
		if not Ground.grounded(caster, enemy) or WorldCoords3D.distance_xz(caster.global_position, enemy.global_position) > caster._attack_range(enemy):
			continue
		var unit := _read(caster, enemy, def)
		if unit == null:
			continue
		column.append(unit)
		if unit.post != null:
			if not pressure.has(unit.post):
				pressure[unit.post] = []
			pressure[unit.post].append(unit)
	if column.size() < MIN_COUNT:
		return null
	column.sort_custom(func(a: Member, b: Member):
		return a.distance < b.distance if a.distance != b.distance else a.id < b.id)
	var best := new()
	var seen := {}
	var span := float(def.length) * sin(deg_to_rad(float(def.angle))) + float(def.width) * 0.5
	for lead in column:
		# 방어점에 가까운 선두부터 본다. 양쪽 합계 세 명이 예측되면 뒤쪽 대열을 다시 탐색하지 않는다.
		if best._score >= MIN_COUNT * 4 + 2 and best.forecast[0] and best.forecast[1]:
			break
		if lead.post != null and not seen.has(lead.post):
			seen[lead.post] = true
			var front: Array = pressure[lead.post]
			if front.size() >= MIN_COUNT:
				var center := Vector3.ZERO
				for unit: Member in front:
					center += unit.ahead
				var dir := (center / front.size() - lead.post.global_position).slide(Y).normalized()
				if dir.is_zero_approx():
					dir = (lead.at - caster.global_position).slide(Y).normalized()
				best._aim(caster, def, reach, front, dir, false)
		if not lead.incoming:
			continue
		var group: Array[Member] = []
		var across := lead.out.cross(Y)
		var low := 0.0
		var high := 0.0
		var front := 0.0
		var tail := 0.0
		for unit in column:
			if not unit.incoming or unit.distance < lead.distance or unit.out.dot(lead.out) < PARALLEL:
				continue
			var gap := unit.ahead - lead.ahead
			var x := gap.dot(across)
			if absf(x) > span * 2.0 or (unit.finish - lead.ahead).dot(lead.out) > float(def.length):
				continue
			var z := gap.dot(lead.out)
			low = minf(low, x)
			high = maxf(high, x)
			front = minf(front, z)
			tail = maxf(tail, z)
			group.append(unit)
		if tail - front < 0.35:
			continue
		# 양옆의 다른 행렬이 한꺼번에 들어오면 현재 선두의 통로만 남긴다.
		if high - low > span * 2.0:
			group = group.filter(func(m: Member): return absf((m.ahead - lead.ahead).dot(across)) <= span)
		if group.size() >= MIN_COUNT:
			best._aim(caster, def, reach, group, lead.out, true)
	return best if best._score > 0 else null


func _aim(caster: MercenaryActor3D, def: Dictionary, reach: float, group: Array, dir: Vector3, moving: bool) -> void:
	if dir.is_zero_approx() or group.size() * 4 + 2 <= _score:
		return
	var first: Member = group[0]
	var side := dir.cross(Y)
	var low := INF
	var high := -INF
	var front := INF
	var tail := -INF
	for unit: Member in group:
		var x := unit.ahead.dot(side)
		low = minf(low, x)
		high = maxf(high, x)
		front = minf(front, unit.ahead.dot(dir))
		tail = maxf(tail, unit.ahead.dot(dir))
		if unit.ahead.dot(dir) < first.ahead.dot(dir):
			first = unit
	# 서로 먼 횡대나 방어점을 둘러싼 양쪽 적을 하나의 전선으로 합치지 않는다.
	if (moving and tail - front < 0.35) or high - low > float(def.length) + float(def.width) or tail - front > float(def.length) * 2.0:
		return
	var middle := (high + low) * 0.5
	var angle := deg_to_rad(float(def.angle))
	var dirs := PackedVector3Array([dir * cos(angle) - side * sin(angle), dir * cos(angle) + side * sin(angle)])
	var spread := clampf((high - low) * 0.5 / tan(angle), 0.5, float(def.length) * cos(angle) - 0.1)
	var center := dir * front + side * middle
	var starts: Array[Vector3] = [center - dir * 0.4, center - dir * spread, first.ahead - dir * 0.4]
	for i in starts.size():
		var base := starts[i]
		if i > 0 and base.is_equal_approx(starts[0]):
			continue
		_consider(caster, def, reach, group, base, dir, dirs)
		if _score >= group.size() * 4 + 2:
			break


## 접근하다가 공격 거리에 도달하면 그 지점에 머물 것으로 예측한다.
static func _arrival(unit: Member, base: Vector3, dir: Vector3, length: float, half: float) -> float:
	var fraction := unit.moving_until
	var a := unit.ahead - base
	var b := unit.finish - base
	if fraction > 0.0:
		var t := Ground.contact(a, b, dir, 0.0, length * fraction, half)
		if t < INF:
			return t * fraction
	if fraction < 1.0:
		var t := Ground.contact(b, b, dir, length * fraction, length, half)
		if t < INF:
			return fraction + (1.0 - fraction) * t
	return INF


func _consider(caster: MercenaryActor3D, def: Dictionary, reach: float, group: Array, base: Vector3, dir: Vector3, dirs: PackedVector3Array) -> void:
	var allowed := reach if NightLight3D.lit_at(caster.get_tree(), base) else reach * NightLight3D.DARK_RANGE
	if WorldCoords3D.distance_xz(caster.global_position, base) > allowed:
		return
	var half := float(def.width) * 0.5
	var length := float(def.length)
	var extents := PackedFloat32Array()
	var counts := PackedInt32Array([0, 0])
	for ray in dirs:
		extents.append(Ground.limit(caster, base, ray, length, half))
	if maxf(extents[0], extents[1]) < 0.1 or not Ground.connected(caster, WorldCoords3D.flatten(caster.global_position), base):
		return
	for unit: Member in group:
		var earliest := INF
		var lane := -1
		for i in 2:
			if extents[i] < 0.1:
				continue
			var t := _arrival(unit, base, dirs[i], length, half)
			if t < earliest and t * length <= extents[i] + Ground.EPS:
				earliest = t
				lane = i
		if lane >= 0 and Ground.Sight.path_open(caster, unit.at, unit.ahead):
			counts[lane] += 1
	var score := (counts[0] + counts[1]) * 4 + (2 if counts[0] and counts[1] else 0)
	if score > _score:
		_score = score
		start = base
		axis = dir
		rays = dirs
		limits = extents
		forecast = counts
