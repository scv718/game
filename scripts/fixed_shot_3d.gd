extends RefCounted
const KITS := preload("res://scripts/vfx/skill_pro_kits.gd")   # 8묶음 새 그림(PRO.legacy면 안 씀)

## 사선 고정. 조준 중에는 현재 적을 바라보고, 발사 이후에는 표적 참조를 보관하지 않는다.
const FX := preload("res://scripts/vfx/skill_playback.gd")
const BLOCKERS := CollisionLayers3D.MASK_ACTOR_SOLID
const RAY_HEIGHT := Vector3.UP * 1.0

var _arrow: MeshInstance3D
var _origin: Vector3
var _start: Vector3
var _dir: Vector3
var _offset: float
var _length: float
var _width: float
var _front := -0.0001
var _damage: int
var _rune_action: Dictionary
var _nearby := {}  # 직전 물리 틱의 근처 적 위치만 저장한다. 발사 표적을 추적하지 않는다.


## 본편 자동 공격은 높은 칸부터 검사한다. 다른 기술의 준비 동작에는 이 조준선을 표시하지 않는다.
static func next_slot(slots: Array, cds: Dictionary) -> Dictionary:
	for i in range(slots.size() - 1, -1, -1):
		var slot: Dictionary = slots[i]
		var kind := str(slot.def.get("kind", ""))
		if kind in ["passive", "trigger"] or float(cds.get(slot.id, 0.0)) > 0.0:
			continue
		return slot if kind == "fixed_shot" else {}
	return {}


## 실제 충돌체는 지상 0~2유닛이다. 카메라 쪽으로 기울인 모델의 무기 높이로 성문을 넘기지 않는다.
static func _block_distance(world: World3D, from: Vector3, to: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(from + RAY_HEIGHT, to + RAY_HEIGHT, BLOCKERS)
	query.hit_from_inside = true
	var hit := world.direct_space_state.intersect_ray(query)
	return INF if hit.is_empty() else WorldCoords3D.distance_xz(from, hit.position)


static func clear_target(origin: Vector3, target: Variant, reach: float) -> bool:
	if not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion():
		return false
	if target.get("alive") == false or not target.is_in_group("enemies_3d") or target.get("on_wall") == true:
		return false
	var offset: Vector3 = target.global_position - origin
	var distance := offset.slide(Vector3.UP).length()
	return absf(offset.y) <= 2.0 and distance > 0.001 and distance <= reach \
		and is_inf(_block_distance(target.get_world_3d(), origin, origin + offset.slide(Vector3.UP)))


static func visible_enemy(caster: Node3D, reach: float) -> Node3D:
	for enemy in RangedSkills3D.enemies_in_range(caster.get_tree(), caster.global_position, reach):
		if clear_target(caster.global_position, enemy, caster._attack_range(enemy)):
			return enemy
	return null


static func release(def: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node, caster: Node3D, target: Node3D) -> bool:
	if not is_instance_valid(parent) or parent.is_queued_for_deletion() or not parent.is_inside_tree() or parent.get_tree().paused:
		return false
	if is_instance_valid(caster):
		var data := caster.get("merc_data") as MercenaryData
		if data == null or data.merc_class != MercenaryData.MercClass.ARCHER or caster.get("on_wall") == true:
			return false
		if caster.get("alive") == false or caster.is_queued_for_deletion() or not caster.is_inside_tree():
			return false
		if target == null:
			target = caster.get("_target") as Node3D
	elif target == null:
		# 표적 없이 스킬만 재생하는 전투 검사도 같은 사선으로 한 발을 발사한다.
		for enemy in RangedSkills3D.enemies_in_range(parent.get_tree(), origin, reach):
			if clear_target(origin, enemy, reach):
				target = enemy
				break
	if not clear_target(origin, target, reach):
		return false
	var shot := new()
	shot._origin = origin
	shot._dir = (target.global_position - origin).slide(Vector3.UP).normalized()
	shot._start = FX.Contact.source(caster, origin + RAY_HEIGHT, shot._dir)
	# 지면 사선과 화면의 탄두는 전진 거리를 공유한다. 무기 앞부분의 짧은 구간도 첫 틱에 검사한다.
	shot._offset = minf((shot._start - origin).dot(shot._dir), reach - 0.001)
	shot._length = reach - shot._offset
	shot._width = def.width
	shot._rune_action = def.get("rune_action", {})
	shot._damage = maxi(1, roundi(base_damage * float(def.power)))
	var end: Vector3 = shot._start + shot._dir * shot._length
	shot._arrow = FX.Projectile.fly(parent, shot._start, end, shot._length / RangedSkills3D.SHOT_SPEED,
		"fixed_shot", 1.0, null, 0.0, 3.0, null, func(t: float): shot._advance(t))
	if not ElementSkills3D.PRO.legacy:   # 8묶음: 금빛 꼬리
		KITS.arrow_trail(parent, shot._arrow, shot._length / RangedSkills3D.SHOT_SPEED, 1.3)
	return true


## 화살과 달려오는 적이 한 틱 사이에 서로 지나칠 수 있다. 같은 시각의 진행 거리가
## 일치하는 점을 구하고 그때의 좌우 거리가 반폭 안에 드는지 검사한다.
func _contact(before: Vector3, now: Vector3, front: float) -> float:
	var gap := before.dot(_dir) - _front
	var after := now.dot(_dir) - front
	if (gap > 0.0 and after > 0.0) or (gap < 0.0 and after < 0.0):
		return INF
	var fraction := 0.0 if is_zero_approx(gap - after) else gap / (gap - after)
	var at := before.lerp(now, fraction)
	if absf(at.y) > 2.0 or absf(at.dot(_dir.cross(Vector3.UP))) > _width + 0.00001:
		return INF
	return lerpf(_front, front, fraction)


## 같은 물리 틱에 적과 벽이 모두 들어와도 사선에서 먼저 만난 하나만 처리한다.
func _advance(t: float) -> void:
	if not is_instance_valid(_arrow) or _arrow.is_queued_for_deletion():
		return
	var parent := _arrow.get_parent()
	if parent.is_queued_for_deletion():
		_arrow.queue_free()
		return
	var front := _offset + t * _length
	if front <= _front:
		return
	var from := _origin + _dir * _front
	var stop := _front + _block_distance(_arrow.get_world_3d(), from, _origin + _dir * front)
	var first: Node3D
	# 사선 반폭과 별개로 다음 틱에 들어올 적도 수집한다. 이동량을 따로 추정하지 않는다.
	var half := (front - _front) * 0.5
	var center := from + _dir * half
	var radius := Vector2(half, _width).length() + EnemyGrid3D.CELL * 0.5
	var points := {}
	for enemy in EnemyGrid3D.near(_arrow.get_tree(), center, radius):
		if not enemy.is_inside_tree() or enemy.is_queued_for_deletion() or enemy.get("on_wall") == true:
			continue
		var delta: Vector3 = enemy.global_position - _origin
		var id: int = enemy.get_instance_id()
		points[id] = delta
		var along := _contact(_nearby.get(id, delta), delta, front)
		if along < stop:
			stop = along
			first = enemy
	_nearby = points
	_front = front
	if is_inf(stop):
		return
	var tip := _start + _dir * maxf(0.0, stop - _offset)
	_arrow.global_position = tip
	_arrow.hide()
	_arrow.queue_free()
	if first != null:
		if not ElementSkills3D.PRO.legacy:   # 8묶음: 활 명중 그림
			KITS.arrow_hit(parent, FX.Contact.impact(first), first.global_position, _dir, 1.4, "single")
		else:
			FX.Contact.burst(parent, tip + FX.Geo.view(parent).z * 1.6, "sun", 0.47)
		if first.has_method("take_damage"):
			Runes3D.Combat.direct(_rune_action, first, _damage)
	else:
		# 문이나 벽에 부딪친 지점에는 작은 나뭇조각만 튄다.
		FX.Contact.burst(parent, tip + FX.Geo.view(parent).z * 1.6, "earth", 0.29)


## 조준 중에만 소유하는 가느다란 두 눈금. 공격 동작에서 벗어나면 즉시 숨긴다.
class Aim:
	var target_id := 0
	var last_tick := -1
	var left: float
	var guide: MeshInstance3D
	static var _mesh: ArrayMesh

	func _init(caster: Node3D, target: Node3D, seconds: float) -> void:
		target_id = target.get_instance_id()
		left = seconds
		if caster._model3d != null:
			caster._model3d.cancel_windup()
			caster._model3d.play_attack(caster._get_attack_interval())
		if _mesh == null:
			var g := FX.Geo.new()
			var gold := Color("efc27c")
			var ivory := Color("fff2be")
			g.shard(Vector3.ZERO, Vector3.RIGHT * 4.1, Vector3.UP * 0.108, Color(gold, 0.46), Color(ivory, 0.8))
			for x in [2.95, 3.68]:
				var p := Vector3.RIGHT * float(x)
				g.shard(p - Vector3.UP * 0.25, p + Vector3.UP * 0.25, Vector3.RIGHT * 0.072, gold, ivory)
			_mesh = g.bake()
		guide = FX.Geo.make(caster, _mesh, &"FixedShotAim", caster.global_position, Basis.IDENTITY)
		guide.top_level = true

	func tracks(target: Variant) -> bool:
		return is_instance_valid(target) and not target.is_queued_for_deletion() and target.get("alive") != false \
			and target.get_instance_id() == target_id

	func preparing(caster: Node3D, target: Node3D) -> bool:
		if last_tick >= 0 and last_tick != Engine.get_physics_frames():
			left = maxf(0.0, left - caster.get_physics_process_delta_time())
			if left < 0.00001:
				left = 0.0
		last_tick = Engine.get_physics_frames()
		caster._face_towards(target.global_position, 1.0)
		if caster._model3d != null:
			caster._model3d.aim_shot(left)
		if left <= 0.0:
			return false
		var dir := (target.global_position - caster.global_position).slide(Vector3.UP).normalized()
		var start := FX.Contact.source(caster, caster.global_position + RAY_HEIGHT, dir)
		var room := clampf((target.global_position - start).dot(dir) / 4.1, 0.05, 1.0)
		var axes := FX.Geo.along(dir, FX.Geo.view(caster)).scaled_local(Vector3(room, 1, 1))
		guide.global_transform = Transform3D(axes, start)
		return true

	func clear() -> void:
		if is_instance_valid(guide):
			guide.hide()
			guide.queue_free()
