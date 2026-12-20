extends Node3D

## 냉기탄은 기존 공격 표적 한 명을 좇고, 맞는 순간의 발밑만 서리 자국에 넘긴다.
const Ground := preload("res://scripts/melee_contact_3d.gd")
const Sight := preload("res://scripts/path_snare_3d.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Trace := preload("res://scripts/frost_trace_3d.gd")
const Art := preload("res://scripts/vfx/skill_frost_trace.gd")
const SOLID := CollisionLayers3D.MASK_ACTOR_SOLID & ~CollisionLayers3D.GROUND

var foe: EnemyActor3D
var travel: float
var age := 0.0
var _height: float
var _born: int
var _damage: int
var _def: Dictionary


static func fire(caster: Node3D, target: Node3D, def: Dictionary, reach: float, power: int) -> int:
	if not is_instance_valid(caster) or not caster is MercenaryActor3D or not caster.alive or caster.on_wall \
			or not caster.is_inside_tree() or caster.is_queued_for_deletion() or caster.get_tree().paused \
			or caster.merc_data == null or caster.merc_data.merc_class != MercenaryData.MercClass.MAGE \
			or caster._model3d == null or not caster._model3d.released_now() or caster.has_node(^"FrostTraceBolt"):
		return 0
	if not Ground.ground_enemy(target) or target != caster._target or target.get_world_3d() != caster.get_world_3d() \
			or absf(caster.global_position.y - target.global_position.y) > Ground.HEIGHT_EPSILON:
		return 0
	var origin := caster.global_position
	var distance := WorldCoords3D.distance_xz(origin, target.global_position)
	var margin := MercenaryActor3D.ATTACK_HOLD_MARGIN_RANGED if caster._in_range_target == target else 0.0
	if distance > minf(reach, caster._attack_range(target)) + margin:
		return 0
	var from := Contact.source(caster, origin + Vector3.UP * 1.2, (target.global_position - origin).normalized())
	var bolt := new()
	bolt.name = &"FrostTraceBolt"
	bolt.foe = target
	bolt._height = origin.y
	bolt._def = def
	bolt._damage = maxi(1, roundi(power * float(def.power)))
	bolt._born = Engine.get_physics_frames()
	bolt.process_mode = Node.PROCESS_MODE_PAUSABLE
	bolt.process_physics_priority = 11
	bolt.top_level = true
	var end := bolt._chest()
	bolt.travel = RangedSkills3D.flight_time(from, end, true)
	bolt.transform = Transform3D(Art.Geo.along(end - from, Art.Geo.view(caster)), from)
	caster.add_child(bolt)
	target.tree_exiting.connect(bolt.queue_free, CONNECT_ONE_SHOT)
	# 발사 표식까지 온 탄은 사용 처리한다. 지팡이가 문 앞으로 돌출돼도 벽 너머에서 시작하지 않는다.
	if bolt._blocked(origin + Vector3.UP, from):
		bolt.queue_free()
	else:
		Art.shoot(bolt)
	return 1


func _chest() -> Vector3:
	var body := foe._monster_model
	return foe.global_position + Vector3.UP * (body.display_height * 0.48 if body != null else 2.7)


func _blocked(a: Vector3, b: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(a, b, SOLID)
	ray.hit_from_inside = true
	if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return true
	# 기존 통행 규칙에는 이 틱에 닫혀 물리 서버가 아직 모르는 문도 포함된다.
	a.y = _height
	b.y = _height
	return not Sight.path_open(self, a, b)


func _physics_process(delta: float) -> void:
	var caster := get_parent() as MercenaryActor3D
	if is_queued_for_deletion() or not is_instance_valid(caster) or not caster.alive or caster.is_queued_for_deletion() \
			or not Ground.ground_enemy(foe) or foe.get_world_3d() != get_world_3d() \
			or absf(foe.global_position.y - _height) > Ground.HEIGHT_EPSILON:
		queue_free()
		return
	if Engine.get_physics_frames() == _born:
		return
	var start := global_position
	var end := start.lerp(_chest(), minf(1.0, delta / maxf(0.00001, travel - age)))
	if _blocked(start, end):
		Art.block(caster, start)
		queue_free()
		return
	global_basis = Art.Geo.along(end - start, Art.Geo.view(self))
	global_position = end
	age += delta
	if age + 0.00001 < travel:
		return
	var point := foe.global_position
	var primary := foe.get_instance_id()
	Runes3D.Combat.direct(_def.rune_action, foe, _damage)
	# 사망 시 그룹에서 즉시 빠지므로 피해 후에 살아 있는지를 다시 요구하지 않는다.
	# 회피는 빗나감이며, 방어막 흡수는 탄이 닿은 경우다.
	if is_instance_valid(foe) and not foe.get_meta(&"rune_missed", false) and is_instance_valid(caster) \
			and caster.alive and caster.is_inside_tree() and not caster.is_queued_for_deletion():
		Trace.leave(caster, point, end, primary, _def)
	queue_free()


func _exit_tree() -> void:
	if not is_queued_for_deletion():
		queue_free()
