extends Node3D

## 공격 대상이나 적의 소속을 바꾸지 않는 단일 시전. 두 이동 명령의 수명은 이 노드가 소유한다.
const FX := preload("res://scripts/vfx/skill_shadow_decoy.gd")
const LEGEND_FX := preload("res://scripts/vfx/skill_legendary.gd")
const SIDE := 8.5
const OUTWARD := 2.85
const SOLID := CollisionLayers3D.MASK_ACTOR_SOLID & ~CollisionLayers3D.GROUND

var _caster: Node3D
var _pursuers: Array[EnemyActor3D] = []
var _prey: Array[Node3D] = []
var _echo: Node3D
var _elapsed := 0.0
var _duration: float
var _def: Dictionary


static func cast(def: Dictionary, parent: Node, caster: Node3D) -> int:
	if not _valid_ally(caster) or parent.is_queued_for_deletion() or caster.get_tree() != parent.get_tree() or parent.get_tree().paused:
		return 0
	var data := caster.get("merc_data") as MercenaryData
	if data == null or data.merc_class != MercenaryData.MercClass.ROGUE:
		return 0
	var threats: Array[EnemyActor3D] = []
	for enemy in EnemyGrid3D.near(parent.get_tree(), caster.global_position, def.radius):
		if enemy is EnemyActor3D and enemy.decoy_pursuit_target() != null:
			threats.append(enemy)
	if threats.size() < 2:
		return 0
	var nav := parent.get_tree().get_first_node_in_group(NavigationPolicy3D.SERVICE_GROUP) as NavigationManager3D
	if nav == null or NavigationServer3D.map_get_iteration_id(nav.get_navigation_map()) == 0:
		return 0
	threats.sort_custom(func(a, b): return _time_to_hit(a) < _time_to_hit(b))
	var chosen: Array[EnemyActor3D] = []
	var goal := _side_goal(caster, threats, def.duration, nav, chosen)
	if chosen.size() != 2:
		return 0
	var decoy := new()
	decoy.name = "ShadowDecoy"
	decoy.top_level = true
	decoy.process_mode = Node.PROCESS_MODE_PAUSABLE
	decoy._caster = caster
	decoy._duration = def.duration
	decoy._def = def
	parent.add_child(decoy)
	decoy.global_position = goal
	decoy._echo = FX.play(decoy, caster, def.duration)
	for enemy in chosen:
		decoy._pursuers.append(enemy)
		decoy._prey.append(enemy._target)
		enemy.follow_shadow(decoy, def.lockout)
		FX.turn(decoy, enemy.global_position, goal)
	return chosen.size()


static func _valid_ally(actor: Variant) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() \
		and actor.is_in_group("mercenaries_3d") and actor.get("alive") == true and actor.get("on_wall") != true \
		and actor.global_position.y <= 2.0


static func _time_to_hit(enemy: EnemyActor3D) -> float:
	return (WorldCoords3D.distance_xz(enemy.global_position, enemy._target.global_position) - enemy.attack_range) / maxf(enemy.move_speed, 0.01)


## 가장 급한 추격 방향을 기준으로 좌우 한 점씩 검사한다. 두 표적 모두 원래 추격 한계 안에 남겨 둔다.
static func _side_goal(caster: Node3D, threats: Array[EnemyActor3D], duration: float, nav: NavigationManager3D, chosen: Array[EnemyActor3D]) -> Vector3:
	var lead := threats[0]
	var away: Vector3 = (lead.global_position - lead._target.global_position).slide(Vector3.UP).normalized()
	var space := caster.get_world_3d().direct_space_state
	var probe := PhysicsShapeQueryParameters3D.new()
	var body := SphereShape3D.new()
	body.radius = NavigationPolicy3D.ACTOR_RADIUS_UNITS
	probe.shape = body
	var best := -INF
	var goal := Vector3.ZERO
	for offset in [-SIDE, SIDE]:
		var point := lead.global_position + away * OUTWARD + Vector3.UP.cross(away) * float(offset)
		probe.collision_mask = SOLID | CollisionLayers3D.MASK_ACTORS
		probe.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * body.radius)
		probe.motion = Vector3.ZERO
		if not space.intersect_shape(probe, 1).is_empty():
			continue
		if not _reachable(nav, space, probe, caster.global_position, point):
			continue
		var pair: Array[EnemyActor3D] = []
		var gain := INF
		for enemy in threats:
			var prey: Vector3 = enemy._target.global_position
			if WorldCoords3D.distance_xz(point, prey) > enemy.decoy_chase_limit():
				continue
			# 실제로는 근접 사거리에서 멈춘다. 느린 적은 지속 시간 안에 갈 수 있는 거리만 계산한다.
			var room := WorldCoords3D.distance_xz(enemy.global_position, point) - enemy.attack_range
			if room <= 0.0:
				continue
			var stop := enemy.global_position.move_toward(point, minf(room, enemy.move_speed * duration))
			var extra := WorldCoords3D.distance_xz(stop, prey) - WorldCoords3D.distance_xz(enemy.global_position, prey)
			if extra <= 0.0:
				continue
			if not _reachable(nav, space, probe, enemy.global_position, point):
				continue
			pair.append(enemy)
			gain = minf(gain, extra)
			if pair.size() == 2:
				break
		# 거리가 비슷하게 벌어지면 허상이 짧게 달리는 편을 우선한다.
		var score := gain - 0.1 * WorldCoords3D.distance_xz(caster.global_position, point)
		if pair.size() == 2 and score > best:
			best = score
			goal = point
			chosen.assign(pair)
	return goal


## 내비게이션의 도착점 판정과 실시간 물리 검사를 함께 쓴다. 닫힌 문을 우회하는 먼 경로도 거절한다.
static func _reachable(nav: NavigationManager3D, space: PhysicsDirectSpaceState3D, probe: PhysicsShapeQueryParameters3D, start: Vector3, end: Vector3) -> bool:
	probe.collision_mask = SOLID
	probe.transform = Transform3D(Basis.IDENTITY, start + Vector3.UP * NavigationPolicy3D.ACTOR_RADIUS_UNITS)
	probe.motion = end - start
	return space.cast_motion(probe)[0] >= 1.0 and nav.is_target_reachable(start, end)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if not _valid_ally(_caster) or not is_instance_valid(_echo) or _echo.is_queued_for_deletion() or not _echo.is_inside_tree():
		_finish()
		return
	for i in range(_pursuers.size() - 1, -1, -1):
		var e := _pursuers[i]
		if is_instance_valid(e) and e.alive and e.is_inside_tree() and not e.is_queued_for_deletion() \
				and e._shadow_decoy == self and e.state == EnemyActor3D.EnemyState.ATTACK \
				and _valid_ally(_prey[i]) and e._target == _prey[i]:
			continue
		if is_instance_valid(e):
			e.release_shadow(self)
		_pursuers.remove_at(i)
		_prey.remove_at(i)
	if _pursuers.is_empty() or _elapsed + 0.00001 >= _duration:
		_burst()
		_finish()
	else:
		_echo.advance(_elapsed, delta)


## 스킬 3단계: 허상이 사라지는 자리에서 곁의 적을 친다.
func _burst() -> void:
	if not _def.has("burst"):
		return
	LEGEND_FX.ring_burst(get_parent(), global_position, _def.burst_radius)
	var amount := maxi(1, roundi(_caster._get_attack_damage() * float(_def.burst)))
	for foe in EnemyGrid3D.near(get_tree(), global_position, _def.burst_radius):
		if foe is EnemyActor3D and absf(foe.global_position.y - global_position.y) <= 2.0:
			Runes3D.Combat.direct({}, foe, amount, null, Callable(), _caster)


func _finish() -> void:
	_release()
	queue_free()


func _exit_tree() -> void:
	_release()


func _release() -> void:
	for enemy in _pursuers:
		if is_instance_valid(enemy):
			enemy.release_shadow(self)
	_pursuers.clear()
	_prey.clear()
