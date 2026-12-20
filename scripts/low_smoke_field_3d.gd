extends Node3D

## 마지막 피격은 아군 쪽에 둔다. 화살을 쏜 적이 사라져도 부상 위치에 엄호할 수 있다.
const Arrow := preload("res://scripts/return_fire_3d.gd")
const Ground := preload("res://scripts/path_snare_3d.gd")
const Contact := preload("res://scripts/melee_contact_3d.gd")
const Art := preload("res://scripts/vfx/skill_low_smoke.gd")
const HITS := &"low_smoke_hits_3d"
const FIELDS := &"low_smoke_areas_3d"
const EPS := 0.00001

class Hit extends Node:
	var zone: int
	var tick: int
	var age := 0.0

	func _physics_process(delta: float) -> void:
		if Engine.get_physics_frames() != tick:
			age += delta
		if age > float(ElementSkills3D.SKILLS.dagger_low_smoke.window) + EPS or not get_parent().alive:
			name = &"ExpiredSmokeHit"
			queue_free()

	func _exit_tree() -> void:
		age = INF


var remaining: float
var charges: int
var radius: float
var _birth: int
var _reduction: float
var _art: Art


static func ground_ally(unit: MercenaryActor3D) -> bool:
	return Arrow._defender(unit) and unit.current_hp > 0 and absf(unit.global_position.y) <= Contact.HEIGHT_EPSILON


static func _remember(unit: MercenaryActor3D) -> void:
	var hit := unit.get_node_or_null(^"LowSmokeHit") as Hit
	if hit == null:
		hit = Hit.new()
		hit.name = &"LowSmokeHit"
		hit.process_mode = Node.PROCESS_MODE_PAUSABLE
		hit.process_physics_priority = -20
		unit.add_child(hit)
		hit.add_to_group(HITS)
	hit.zone = unit.get_defense_zone()
	hit.tick = Engine.get_physics_frames()
	hit.age = 0.0


## 회피·방어·보호막 처리가 끝난 한 발만 받는다. 사수의 룬 타격은 별도 경로를 따른다.
static func incoming(unit: MercenaryActor3D, shooter: EnemyActor3D, amount: int) -> int:
	if amount <= 0 or not ground_ally(unit) or not Arrow._shooter(shooter) \
			or shooter.get_world_3d() != unit.get_world_3d() or shooter.current_hp <= 0 \
			or absf(shooter.global_position.y - unit.global_position.y) > Contact.HEIGHT_EPSILON:
		return amount
	var first = null
	for field in unit.get_tree().get_nodes_in_group(FIELDS):
		if not field.covers(unit, shooter):
			continue
		if first == null or field.remaining < first.remaining - EPS or (absf(field.remaining - first.remaining) <= EPS \
				and field.get_instance_id() < first.get_instance_id()):
			first = field
	if first != null:
		amount = first._reduce(unit, shooter, amount)
	if amount > 0 and unit.current_hp > amount:
		_remember(unit)
	return amount


static func place(caster: MercenaryActor3D, point: Vector3, def: Dictionary) -> void:
	var field := new()
	field.top_level = true
	field.name = &"LowSmoke"
	field.position = point
	field.process_mode = Node.PROCESS_MODE_PAUSABLE
	field.process_physics_priority = -15
	field.remaining = def.duration
	field.radius = def.radius
	field.charges = def.limit
	field._reduction = def.reduction
	field._birth = Engine.get_physics_frames()
	caster.add_child(field)
	caster.death_started.connect(field._cancel)
	field.add_to_group(FIELDS)
	field._art = Art.new()
	field.add_child(field._art)
	field._art.spread(field.radius, field.remaining)


func covers(unit: MercenaryActor3D, shooter: EnemyActor3D) -> bool:
	if charges <= 0 or remaining <= EPS or is_queued_for_deletion() or get_tree().paused \
			or get_parent().is_queued_for_deletion() or not get_parent().alive or get_world_3d() != unit.get_world_3d():
		return false
	var target := unit.global_position
	var origin := shooter.global_position
	if absf(target.y - global_position.y) > Contact.HEIGHT_EPSILON or absf(origin.y - global_position.y) > Contact.HEIGHT_EPSILON \
			or WorldCoords3D.distance_xz(global_position, target) > radius + EPS \
			or WorldCoords3D.distance_xz(global_position, origin) <= radius + EPS:
		return false
	return Ground.path_open(self, global_position, target) and Ground.path_open(self, origin, target)


func _reduce(unit: MercenaryActor3D, shooter: EnemyActor3D, amount: int) -> int:
	var reduced := maxi(1, roundi(amount * (1.0 - _reduction)))
	if mini(amount, unit.current_hp) <= mini(reduced, unit.current_hp):
		return amount
	# 피격 신호나 연출에서 다른 타격이 들어오기 전에 이 한 발을 확정한다.
	charges -= 1
	if charges == 0:
		remove_from_group(FIELDS)
		remaining = 0.0
	_art.graze(unit.global_position, shooter.global_position, charges)
	return reduced


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion() or _birth == Engine.get_physics_frames():
		return
	remaining -= delta
	if remaining <= EPS and is_in_group(FIELDS):
		remaining = 0.0
		remove_from_group(FIELDS)
	_art.seek(remaining)
	if remaining <= -Art.FADE:
		queue_free()


func _cancel(_actor: Node = null) -> void:
	if is_in_group(FIELDS):
		remove_from_group(FIELDS)
	hide()
	queue_free()


func _exit_tree() -> void:
	if not is_queued_for_deletion():
		_cancel()
