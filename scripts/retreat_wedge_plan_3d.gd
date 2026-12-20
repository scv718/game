extends RefCounted

## 예고할 때 정한 지면과 퇴각 축을 유지한다. 재검사는 위치를 새로 조준하지 않는다.
const Body := preload("res://scripts/melee_contact_3d.gd")
const Ground := preload("res://scripts/path_snare_3d.gd")
const Crowd := preload("res://scripts/eclipse_approach_3d.gd")
const State := MercenaryActor3D.MercState
const Y := Vector3.UP
const EPS := 0.00001
const SAME_HEADING := 0.90
const FORWARD := 0.50
const STEP := 0.20

var ally: MercenaryActor3D
var point: Vector3
var axis: Vector3
var side: Vector3
var extent: Vector2


static func backliner(actor: Variant) -> bool:
	return is_instance_valid(actor) and actor is MercenaryActor3D and actor.is_inside_tree() \
		and not actor.is_queued_for_deletion() and actor.alive and actor.current_hp > 0 \
		and not actor.on_wall and absf(actor.global_position.y) <= Body.HEIGHT_EPSILON \
		and actor.merc_data != null and actor.merc_data.is_ranged() and not actor.is_in_group(&"summons_3d")


static func _motion(actor: CharacterBody3D) -> Vector3:
	var v := actor.velocity.slide(Y)
	if v.length_squared() <= 0.01:
		return Vector3.ZERO
	if actor.get_slide_collision_count() > 0:
		v = actor.get_real_velocity().slide(Y)
	return v if v.length_squared() > 0.01 else Vector3.ZERO


static func _retreat(caster: MercenaryActor3D, actor: MercenaryActor3D, radius: float) -> Vector3:
	if not backliner(actor) or actor.drafted or actor.attack_moving or actor.state not in [State.RETREAT, State.REGROUP] \
			or actor.get_world_3d() != caster.get_world_3d() or actor.art_lock > 0.0:
		return Vector3.ZERO
	var offset := actor.global_position - caster.global_position
	if absf(offset.y) > Body.HEIGHT_EPSILON or offset.slide(Y).length_squared() > radius * radius:
		return Vector3.ZERO
	var goal := actor.get_retreat_point() if actor.state == State.RETREAT else actor.defense_point
	var path := (goal - actor.global_position).slide(Y)
	var velocity := _motion(actor)
	if path.length() <= MercenaryActor3D.REACH_DISTANCE or velocity.dot(path) <= 0.0 \
			or not Ground.path_open(caster, caster.global_position, actor.global_position):
		return Vector3.ZERO
	return velocity


static func select(caster: MercenaryActor3D, def: Dictionary):
	var best
	var nearest := INF
	for actor in caster.get_tree().get_nodes_in_group(&"mercenaries_3d"):
		if actor == caster or not actor is MercenaryActor3D:
			continue
		var velocity := _retreat(caster, actor, def.radius)
		if velocity.is_zero_approx():
			continue
		var distance: float = (actor.global_position - caster.global_position).slide(Y).length_squared()
		if distance > nearest or (distance == nearest and actor.get_instance_id() > best.ally.get_instance_id()):
			continue
		var plan := new()
		plan.ally = actor
		plan.axis = velocity.normalized()
		plan.side = plan.axis.cross(Y)
		var forecast: Vector3 = actor.global_position + velocity * float(def.windup)
		plan.point = forecast - plan.axis * float(def.behind)
		plan.extent = Vector2(-0.5, 0.5) * float(def.width)
		if plan._usable(caster, forecast):
			best = plan
			nearest = distance
	return best


func ready(caster: MercenaryActor3D, radius: float) -> bool:
	if not is_instance_valid(ally) or _retreat(caster, ally, radius).normalized().dot(axis) < SAME_HEADING:
		return false
	return (ally.global_position - point).dot(axis) > EPS and _usable(caster, ally.global_position)


## 적 AI의 실제 근접 추격 경로만 센다. 공격 대기가 남아도 다시 쫓기 시작했다면 유효하다.
func follows(e: Variant) -> bool:
	if not Crowd.eligible(e, point.y) or e.state != EnemyActor3D.EnemyState.ATTACK or e._target != ally \
			or e.get_world_3d() != ally.get_world_3d() or e.is_eclipse_bound() or is_instance_valid(e._shadow_decoy) \
			or is_instance_valid(e._pressure_shift) or is_instance_valid(e._weight_shift) or ElementSkills3D.is_stunned(e) \
			or e.is_fleeing() or (e.pack != null and e.pack.is_marching()):
		return false
	var distance := WorldCoords3D.distance_xz(e.global_position, ally.global_position)
	return distance <= e.decoy_chase_limit()


func forward(e: EnemyActor3D) -> bool:
	var dir := _motion(e).normalized()
	var toward := (ally.global_position - e.global_position).slide(Y).normalized()
	return dir.dot(axis) >= FORWARD and dir.dot(toward) >= FORWARD


func _usable(caster: MercenaryActor3D, goal: Vector3) -> bool:
	if not Ground.path_open(caster, caster.global_position, point) or not Ground.path_open(ally, ally.global_position, point):
		return false
	var count := 0
	var measured := false
	for e in EnemyGrid3D.near(ally.get_tree(), ally.global_position, MonsterRoles3D.HUNT_GIVE_UP):
		if not follows(e) or not forward(e) or WorldCoords3D.distance_xz(e.global_position, ally.global_position) <= e.attack_range:
			continue
		var behind: float = (point - e.global_position).dot(axis)
		if behind <= EPS:
			continue
		if not measured:
			if not trim():
				return false
			measured = true
		# 추격자에서 후열의 예상 위치로 잇는 길이 열린 선분을 관통해야 한다.
		var t: float = behind / (goal - e.global_position).dot(axis)
		var hit: Vector3 = e.global_position.lerp(goal, t)
		if not on_strip(hit) or not Ground.path_open(ally, e.global_position, goal):
			continue
		count += 1
		if count == 2:
			return true
	return false


func on_strip(hit: Vector3) -> bool:
	var across := (hit - point).dot(side)
	return across >= extent.x - EPS and across <= extent.y + EPS and absf(hit.y - point.y) <= Body.HEIGHT_EPSILON


## 문이 막은 부분과 지면이 끊긴 구간을 잘라낸다. 이미 잘린 끝은 문이 열려도 늘리지 않는다.
func trim() -> bool:
	if not Ground.floor_clear(ally, point, false) or not Ground.path_open(ally, point, point + axis * 0.01):
		return false
	for i in 2:
		var steps := maxi(1, ceili(absf(extent[i]) / STEP))
		var open := 0.0
		for j in range(1, steps + 1):
			var reach := extent[i] * j / steps
			var sample := point + side * reach
			if not Ground.path_open(ally, point, sample) or not Ground.floor_clear(ally, sample, false):
				break
			open = reach
		extent[i] = open
	return extent.y - extent.x > EPS
