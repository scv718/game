extends Node3D

## 발사 후에는 지정 사수만 추적한다. 이미 지나간 구간에 문이 닫혀도 되감지 않는다.
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Art := preload("res://scripts/vfx/skill_return_fire.gd")
const Delay := preload("res://scripts/return_fire_delay_3d.gd")
const Sight := preload("res://scripts/path_snare_3d.gd")
const BLOCKERS := CollisionLayers3D.MASK_ACTOR_SOLID & ~CollisionLayers3D.GROUND

var foe: EnemyActor3D
var travel: float
var age := 0.0
var _damage: int
var _def: Dictionary
var _born: int


static func shoot(caster: MercenaryActor3D, shooter: EnemyActor3D, def: Dictionary, base_damage: int) -> bool:
	var origin := caster.global_position
	var direction := (shooter.global_position - origin).normalized()
	var start := Contact.source(caster, origin + Vector3.UP * 1.2, direction)
	var foot := start.slide(Vector3.UP)
	if not Sight.path_open(caster, origin, foot) or not Sight.path_open(caster, foot, shooter.global_position):
		return false
	var arrow := new()
	arrow.name = &"ReturnFireArrow"
	arrow.top_level = true
	arrow.process_mode = Node.PROCESS_MODE_PAUSABLE
	arrow.process_physics_priority = 10
	arrow.foe = shooter
	arrow._damage = maxi(1, roundi(base_damage * float(def.power)))
	arrow._def = def
	arrow._born = Engine.get_physics_frames()
	var end := arrow._chest()
	arrow.travel = RangedSkills3D.flight_time(start, end, false)
	arrow.transform = Transform3D(Art.Geo.along(end - start, Art.Geo.view(caster)), start)
	caster.add_child(arrow)
	caster.tree_exiting.connect(arrow.queue_free, CONNECT_ONE_SHOT)
	shooter.tree_exiting.connect(arrow.queue_free, CONNECT_ONE_SHOT)
	Art.bolt(arrow)
	return true


func _chest() -> Vector3:
	var model := foe._monster_model
	if model != null:
		return foe.global_position + Vector3.UP * model.display_height * 0.53
	return foe.global_position + Vector3.UP * 2.8


## 전장 판정은 몸 높이의 선분을 쓰고 충돌 비율로 화면의 탄두를 같은 위치에서 끊는다.
## 막 닫힌 성문은 물리 서버에 충돌체가 반영되기 전에도 바로 차단한다.
func _limit(start: Vector3, end: Vector3) -> float:
	var a := start.slide(Vector3.UP) + Vector3.UP
	var b := end.slide(Vector3.UP) + Vector3.UP
	var span := a.distance_to(b)
	if span < 0.00001:
		return INF
	var world := get_world_3d()
	var query := PhysicsRayQueryParameters3D.create(a, b, BLOCKERS)
	query.hit_from_inside = true
	var obstacle := world.direct_space_state.intersect_ray(query)
	var nearest := INF if obstacle.is_empty() else a.distance_to(obstacle.position)
	for gate in get_tree().get_nodes_in_group(&"gates_3d"):
		if not gate is Gate3D or not gate.is_closed() or gate.get_world_3d() != world:
			continue
		var shape := gate.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
		if shape == null or not shape.shape is BoxShape3D:
			continue
		var size: Vector3 = shape.shape.size
		var hit: Variant = AABB(-0.5 * size, size).intersects_segment(shape.to_local(a), shape.to_local(b))
		if hit != null:
			nearest = minf(nearest, a.distance_to(shape.to_global(hit)))
	return nearest / span


func _physics_process(delta: float) -> void:
	var caster := get_parent() as MercenaryActor3D
	if is_queued_for_deletion() or not caster.alive or caster.is_queued_for_deletion() or not is_instance_valid(foe) or not foe.alive \
			or not foe.is_inside_tree() or foe.is_queued_for_deletion() or foe.get_world_3d() != get_world_3d():
		queue_free()
		return
	if Engine.get_physics_frames() == _born:
		return
	var start := global_position
	var end := start.lerp(_chest(), minf(1.0, delta / maxf(0.00001, travel - age)))
	var limit := _limit(start, end)
	global_basis = Art.Geo.along(end - start, Art.Geo.view(self))
	global_position = start.lerp(end, minf(1.0, limit))
	age += delta
	if not is_inf(limit):
		Art.splinter(caster, global_position, global_basis)
		queue_free()
	elif age + 0.00001 >= travel:
		Runes3D.Combat.direct(_def.rune_action, foe, _damage, null, _on_hp_loss)
		queue_free()


func _on_hp_loss() -> void:
	Art.splinter(get_parent(), global_position, global_basis)
	if foe.role == MonsterRoles3D.Role.RANGED:
		Delay.apply(foe, _def)
