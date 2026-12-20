extends Node3D

## 무기 표식에서만 시작한다. 적을 밀거나 공격 시계를 돌려놓지 않고 도적 자신의 충돌체를 옮긴다.
const KIND := "sidestep_thrust"
const Melee := preload("res://scripts/melee_contact_3d.gd")
const Approach := preload("res://scripts/eclipse_approach_3d.gd")
const Ground := preload("res://scripts/path_snare_3d.gd")
const Art := preload("res://scripts/vfx/skill_sidestep_thrust.gd")
const Y := Vector3.UP
const BODIES := CollisionLayers3D.MASK_ACTOR_SOLID | CollisionLayers3D.MASK_ACTORS
const EPS := 0.00001
const FLOOR_STEP := 0.08

var direction: Vector3
var distance: float
var duration: float
var elapsed := 0.0
var moved := 0.0
var _yaw: float
var _trail: MeshInstance3D
var _dust_at := 0.0


static func open_attack(caster: MercenaryActor3D, enemy: Variant) -> bool:
	return is_instance_valid(enemy) and enemy is Node3D and enemy.is_inside_tree() \
		and Melee.open_path(caster, enemy) and Ground.path_open(caster, caster.global_position, enemy.global_position)


static func _threat(caster: Node3D, enemy: Node3D) -> bool:
	if not Melee.melee(caster) or caster.current_hp <= 0 or caster.get_tree().paused or caster.art_lock > 0.0 \
			or caster.merc_data.merc_class != MercenaryData.MercClass.ROGUE or caster._sidestep != null \
			or caster.state not in [MercenaryActor3D.MercState.ATTACK, MercenaryActor3D.MercState.DRAFTED] \
			or caster._target != enemy or absf(caster.global_position.y) > Melee.HEIGHT_EPSILON:
		return false
	if caster.drafted:
		if is_instance_valid(caster._order_target) and caster._order_target != enemy:
			return false
		if not caster._draft_arrived and caster._order_target != enemy:
			return false
	# 적의 ATTACK에는 재접근도 포함된다. 적 자신의 기본 사거리까지 좁혀야 하는 조건은 없다.
	return Approach.eligible(enemy, caster.global_position.y) and enemy.state == EnemyActor3D.EnemyState.ATTACK \
		and enemy._target == caster and not is_instance_valid(enemy._shadow_decoy) and enemy._panic_left <= 0.0 \
		and (enemy.pack == null or not enemy.pack.is_marching()) and not ElementSkills3D.is_stunned(enemy) \
		and Melee.in_reach(caster, enemy) and Ground.path_open(caster, caster.global_position, enemy.global_position)


## 이동 전에는 두 착지점까지, 발을 뗀 뒤에는 매 틱 이번 구간만 검사한다.
## 유닛끼리는 보통 충돌하지 않으므로 실제 몸체로 아군·적·일꾼 레이어도 함께 훑는다.
static func _room(caster: MercenaryActor3D, dir: Vector3, length: float) -> float:
	var body := caster.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
	if body == null or body.disabled or body.shape == null or length <= EPS:
		return 0.0
	var space := caster.get_world_3d().direct_space_state
	var at := caster.global_position
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body.shape
	# 평평한 바닥과의 접선만 띄워 아래쪽 구체까지 침범한 지면의 턱도 검사한다.
	var pose := body.global_transform
	pose.origin += Y * 0.002
	q.transform = pose
	q.exclude = [caster.get_rid()]
	q.collision_mask = BODIES
	# cast_motion은 처음부터 겹치는 충돌체를 건너뛴다. 문이 몸 위에서 닫힌 경우도 먼저 멈춘다.
	if not space.intersect_shape(q, 1).is_empty():
		return 0.0
	q.motion = dir * length
	var safe := length * space.cast_motion(q)[0]
	if not Ground.path_open(caster, at, at + dir * safe):
		return 0.0
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = CollisionLayers3D.MASK_ACTOR_SOLID
	ray.hit_from_inside = true
	var n := maxi(1, ceili(safe / FLOOR_STEP))
	for i in n + 1:
		var p := at + dir * (safe * float(i) / n)
		ray.from = p + Y * 0.45
		ray.to = p - Y * 0.24
		var floor_hit := space.intersect_ray(ray)
		if not WorldCoords3D.is_in_bounds_xz(p) or floor_hit.is_empty() or floor_hit.normal.y < 0.95 \
				or (floor_hit.collider.collision_layer & CollisionLayers3D.GROUND) == 0 \
				or absf(floor_hit.position.y - p.y) > Melee.HEIGHT_EPSILON:
			return safe * maxi(0, i - 1) / n
	return safe


static func choose(caster: MercenaryActor3D, enemy: Node3D, length: float) -> Vector3:
	if not _threat(caster, enemy):
		return Vector3.ZERO
	var away := (caster.global_position - enemy.global_position).slide(Y).normalized()
	var side := away.cross(Y)
	# 방어점은 선호 방향만 정한다. 멀리 나와 있는 도적도 같은 공격 차례를 사용한다.
	if side.dot(caster.defense_point - caster.global_position) < 0.0:
		side = -side
	for dir: Vector3 in [(away + side).normalized(), (away - side).normalized()]:
		if _room(caster, dir, length) >= length - EPS:
			return dir
	return Vector3.ZERO


static func strike(def: Dictionary, caster: Node3D, enemy: Node3D, damage: int) -> bool:
	if not caster is MercenaryActor3D or caster._attack_cd <= 0.0:
		return false
	var model := caster._model3d as MercModel3D
	if model != null and model.has_strikes() and not model.released_now():
		return false
	var dir := choose(caster, enemy, def.distance)
	if dir.is_zero_approx():
		return false
	var step := new()
	step.name = &"SidestepThrust"
	step.top_level = true
	step.process_mode = Node.PROCESS_MODE_PAUSABLE
	step.direction = dir
	step.distance = def.distance
	step.duration = def.duration
	caster._face_towards(enemy.global_position, 1.0)
	step._yaw = caster._visual.rotation.y
	caster._sidestep = step
	caster.add_child(step)
	step.global_position = caster.global_position
	if model != null:
		model.resolve_selected("dagger_interrupt", 0.0)
	Art.stab(step, caster, enemy)
	# 동기 피해 신호로 명령이 바뀔 수 있어 먼저 옆걸음을 등록한다.
	Runes3D.Combat.direct(def.get("rune_action", {}), enemy, maxi(1, roundi(damage * float(def.power))))
	return true


## 전술 시간·룬·개인 공격 대기를 갱신한 뒤, 일반 추격과 발걸음이 한 틱에 겹치지 않게 한다.
func advance(delta: float) -> bool:
	var caster := get_parent() as MercenaryActor3D
	if not Melee.melee(caster) or caster.art_lock > 0.0 \
			or caster.state not in [MercenaryActor3D.MercState.ATTACK, MercenaryActor3D.MercState.DRAFTED]:
		finish(true)
		return false
	caster.velocity = Vector3.ZERO
	caster._visual.rotation.y = _yaw
	elapsed = minf(duration, elapsed + delta)
	var u := elapsed / duration
	var wanted := distance * u * (1.5 - 0.5 * u) - moved
	var travel := _room(caster, direction, wanted)
	var before := caster.global_position
	var stopped := travel < wanted - EPS
	if travel > EPS:
		var contact := caster.move_and_collide(direction * travel)
		stopped = stopped or contact != null
		var real := (caster.global_position - before).dot(direction)
		if real > EPS:
			moved += real
			if _trail == null:
				_trail = Art.trail(self, before, direction)
			Art.extend(_trail, caster.global_position, direction, moved)
			if moved >= _dust_at:
				Art.dust(self, caster.global_position, direction)
				_dust_at = moved + 0.43
	if stopped or elapsed >= duration - EPS or moved >= distance - EPS:
		finish(false)
	return true


func finish(cancelled: bool) -> void:
	_detach()
	if cancelled:
		hide()
		queue_free()
	else:
		Art.fade(self, _trail)


func _detach() -> void:
	var caster := get_parent() as MercenaryActor3D
	if caster != null and caster._sidestep == self:
		caster._sidestep = null


func _exit_tree() -> void:
	_detach()
