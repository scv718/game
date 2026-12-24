extends Node3D

const ROUTES := preload("res://scripts/eclipse_approach_3d.gd")
const ART := preload("res://scripts/vfx/skill_eclipse_suture.gd")
const EPS := 0.00001
const BOTH := 3
const ECHO_AFTER := 0.5
const LEGEND_FX := preload("res://scripts/vfx/skill_legendary.gd")

## 판정 원은 시전 시점의 월드 좌표. ID마다 처음 통과한 입구의 비트 하나만 저장한다.
var center: Vector3
var entries: Array
var marked: Dictionary
var elapsed := 0.0
var connected := 0
var blocked := 0
var closing_at := -1.0
var impact_at := -1.0
var _echoed := false
var _expires: Dictionary
var _def: Dictionary
var _power: int
var _born: int
var _art: ART


static func cast(def: Dictionary, caster: Node3D, reach: float, base_damage: int) -> int:
	if not is_instance_valid(caster) or not caster is MercenaryActor3D or not caster.is_inside_tree() \
			or not caster.alive or caster.on_wall or caster.is_queued_for_deletion() or not caster.can_process():
		return 0
	if caster.merc_data == null or caster.merc_data.merc_class != MercenaryData.MercClass.MAGE:
		return 0
	var plan := ROUTES.plan(caster, reach, def)
	if plan.is_empty():
		return 0
	var field := new()
	field.name = &"EclipseSuture"
	field.center = plan.center
	field.entries = plan.entries
	field._def = def
	field._power = maxi(1, roundi(base_damage * float(def.power)))
	field._born = Engine.get_physics_frames()
	field.process_physics_priority = -6  # 적의 이동 전 같은 물리 틱에서 정지와 해제를 적용한다.
	field.top_level = true
	caster.add_child(field)
	field.global_position = field.center
	field._art = ART.new()
	field.add_child(field._art)
	field._art.start(field.center, field.entries, def)
	return 1


func _entrances(space: PhysicsDirectSpaceState3D) -> void:
	blocked = 0
	for side in 2:
		var entry: Vector3 = entries[side]
		var bit := 1 << side
		if not ROUTES.clear_path(space, entry, center):
			blocked |= bit
			continue
		if elapsed + EPS < _def.warning or elapsed >= _def.warning + _def.duration - EPS:
			continue
		for foe in EnemyGrid3D.near(get_tree(), entry, _def.entry_radius):
			var id: int = foe.get_instance_id()
			if marked.has(id) or not _valid(foe) or not ROUTES.clear_path(space, entry, foe.global_position):
				continue
			marked[id] = bit
			_expires[id] = elapsed + float(_def.slow_time)
			foe.set_eclipse_rate(get_instance_id(), _def.slow_factor)
			if (connected & bit) == 0:
				connected |= bit
				_art.ignite(side)


func _valid(e: Variant) -> bool:
	return ROUTES.eligible(e, center.y) and e.get_world_3d() == get_world_3d()


## 양쪽 점등은 진입 이력이다. 실제 합류 인원과 성문 연결은 마지막 한 틱까지 다시 확인한다.
func _joined(space: PhysicsDirectSpaceState3D) -> Array[EnemyActor3D]:
	var hits: Array[EnemyActor3D] = []
	if connected != BOTH or blocked != 0:
		return hits
	var sides := 0
	for id: int in marked:
		var e := instance_from_id(id) as EnemyActor3D
		if not _valid(e) or WorldCoords3D.distance_xz(e.global_position, center) > float(_def.radius) + EPS:
			continue
		if ROUTES.clear_path(space, center, e.global_position):
			sides |= int(marked[id])
			hits.append(e)
	if sides != BOTH:
		hits.clear()
	return hits


func _land(hits: Array[EnemyActor3D]) -> void:
	impact_at = elapsed
	_art.seal(hits)
	for e in hits:
		if not _valid(e) or is_queued_for_deletion():
			continue
		var id := e.get_instance_id()
		_expires[id] = elapsed + float(_def.root)
		e.set_eclipse_rate(get_instance_id(), 0.0)
		Runes3D.Combat.direct(_def.get("rune_action", {}), e, _power)


## 스킬 3단계: 꿰맨 자리가 한 번 더 닫힌다. 그 자리에 남은 적만 맞는다.
func _echo() -> void:
	_echoed = true
	LEGEND_FX.knot_burst(get_parent().get_parent(), center, _def.radius, 0.0)
	for id: int in marked:
		var e := instance_from_id(id) as EnemyActor3D
		if _valid(e) and WorldCoords3D.distance_xz(e.global_position, center) <= float(_def.radius) + EPS:
			Runes3D.Combat.direct({}, e, maxi(1, roundi(_power * float(_def.echo))), null, Callable(), get_parent())


func _release(id: int) -> void:
	var e := instance_from_id(id) as EnemyActor3D
	if is_instance_valid(e):
		e.set_eclipse_rate(get_instance_id(), 1.0)
	_expires.erase(id)


func _exit_tree() -> void:
	for id: int in _expires.keys():
		_release(id)


func _finish() -> void:
	hide()
	for id: int in _expires.keys():
		_release(id)
	queue_free()


func _physics_process(delta: float) -> void:
	var caster := get_parent() as MercenaryActor3D
	if not is_instance_valid(caster) or not caster.alive or caster.is_queued_for_deletion():
		_finish()
		return
	if _born == Engine.get_physics_frames():
		return
	elapsed += delta
	for id: int in _expires.keys():
		if elapsed + EPS >= _expires[id] or not _valid(instance_from_id(id)):
			_release(id)
	if impact_at >= 0.0:
		if _def.has("echo") and not _echoed and elapsed - impact_at + EPS >= ECHO_AFTER:
			_echo()
		if elapsed - impact_at + EPS >= _def.root:
			_finish()
		else:
			_art.after(elapsed - impact_at)
		return
	var deadline := float(_def.warning) + float(_def.duration)
	# 마지막 순간 시작한 조임은 마저 확인하되 마감 이후 새 적은 받지 않는다.
	if elapsed + EPS < deadline or closing_at >= 0.0:
		var space := get_world_3d().direct_space_state
		_entrances(space)
		var hits := _joined(space)
		if hits.is_empty():
			closing_at = -1.0
		elif closing_at < 0.0:
			closing_at = elapsed
		elif elapsed - closing_at + EPS >= _def.tighten:
			_land(hits)
			return
	if elapsed + EPS >= deadline and closing_at < 0.0:
		hide()
		if _expires.is_empty():
			queue_free()
		return
	var progress := clampf((elapsed - closing_at) / float(_def.tighten), 0.0, 1.0) if closing_at >= 0.0 else 0.0
	_art.advance(elapsed, connected, blocked, progress)
