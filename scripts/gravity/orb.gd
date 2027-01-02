extends WatchTower3D
## 전담자 명부와 공성·수리는 탑과 공유한다. 사격과 스킬은 사용하지 않는다.

const Ground := preload("res://scripts/gravity/ground.gd")
const Instrument := preload("res://scripts/gravity/instrument.gd")
const Field := preload("res://scripts/gravity/field.gd")
const DEPTH := 36.0
const RADIUS := 6.0
const WARMUP := 0.75

var ground: Ground
var center: Vector3
var station: Vector3
var charge := 0.0
var pulse := 0.0
var _clock := 0.0
var _instrument: Instrument
var _field: Field
var _model: MercModel3D


static func preview(parent: Node3D) -> void:
	var gate := DefensePosts3D.gate_of(parent.get_tree(), "west_gate")
	if gate == null:
		return
	var rules := Ground.new(gate)
	var ring := Field.new()
	parent.add_child(ring)
	ring.top_level = true
	ring.build(
		gate,
		gate.to_global(Vector3.FORWARD * (DEPTH + rules.setback)),
		RADIUS,
		0.26,
		false,
		"good",
		func(p): return rules.judge(p) != Ground.OKAY
	)


func _ready() -> void:
	name = "GravityOrb"
	var seg := get_parent() as Node3D
	position = Ballista3D.mount_offset(seg)
	var gate := DefensePosts3D.gate_of(get_tree(), "west_gate")
	ground = Ground.new(gate)
	center = gate.to_global(Vector3.FORWARD * (DEPTH + ground.setback))
	var slots := WallRampart3D.slots_of(seg)
	station = seg.to_global(Vector3(0, position.y, -position.z))
	for slot in slots:
		if slot.distance_squared_to(gate.global_position) < station.distance_squared_to(gate.global_position):
			station = slot
	add_to_group("watch_towers_3d")
	add_to_group(orb_group())
	_add_interact_area()
	$Interact.prompt = title()
	_instrument = Instrument.new()
	_instrument.name = "DamagePresentation"
	add_child(_instrument)
	_instrument.compose()
	_figures = Node3D.new()
	add_child(_figures)
	_figures.top_level = true
	if not is_in_group("gravity_orbs_3d"):
		_changed()
		return
	_field = Field.new()
	add_child(_field)
	_field.top_level = true
	_field.build(gate, center, RADIUS, 0.2, true)
	_field.hide()
	_changed()


func orb_group() -> String:
	return "gravity_orbs_3d"


func title() -> String:
	return "중력 수정구"


func siege_bounds() -> AABB:
	return AABB(global_position - Vector3(2, 0, 2), Vector3(4, 7, 4))


func set_visual_integrity(ratio: float) -> void:
	_instrument.scale.y = 1.0 if ratio > 0 else 0.35
	if ratio <= 0:
		charge = 0.0
		if _field:
			_field.hide()


func soldier_block_reason() -> String:
	return "마법사 한 명이 전담합니다"


func eligible_elites() -> Array:
	return super().filter(func(m): return m.merc_class == MercenaryData.MercClass.MAGE)


func station_block_reason(merc_id: String) -> String:
	if not is_active():
		return "성벽과 수정구를 수리하세요"
	var mage := _roster().get_mercenary(merc_id) as MercenaryData
	if mage != null and mage.merc_class != MercenaryData.MercClass.MAGE:
		return soldier_block_reason()
	return super(merc_id)


func station_elite(merc_id: String) -> bool:
	if not super(merc_id):
		return false
	var squads := _squads()
	if squads != null:
		var squad: Dictionary = squads.squad_of_elite(merc_id)
		if not squad.is_empty():
			squads.clear_elite(squad.id)
	return true


func _rebuild_figures() -> void:
	charge = 0.0
	for child in _figures.get_children():
		child.queue_free()
	_model = null
	_elite_sprite = null
	if get_elite() == null:
		return
	# 배정 즉시 명부를 예약하고 성벽 안쪽 통로를 걸어 지정석에 도착해야 켜진다.
	var along := global_basis.x
	_figures.global_position = station + along * (3.0 if (station - global_position).dot(along) <= 0 else -3.0)
	var look := MercSprite3D.look_for(elite_id)
	if look in MercSprite3D.MODEL_LOOKS:
		var visual := Node3D.new()
		_figures.add_child(visual)
		_model = MercModel3D.attach(visual, null, look)
	else:
		_elite_sprite = _figure(look, Vector3.ZERO)


func staffed() -> bool:
	var mage := get_elite()
	if (
		not is_active()
		or mage == null
		or not mage.alive
		or mage.merc_class != MercenaryData.MercClass.MAGE
		or TRAITS.in_cure(mage)
	):
		return false
	if on_field(get_tree(), elite_id) or (_squads() != null and not _squads().squad_of_elite(elite_id).is_empty()):
		return false
	var prep := get_node_or_null("/root/DungeonPreparationManager")
	return prep == null or not prep.get_unavailable_member_ids().has(elite_id)


func arrived() -> bool:
	return _figures.global_position.is_equal_approx(station)


func projecting() -> bool:
	return charge >= WARMUP and not _is_day() and arrived() and staffed() and not is_queued_for_deletion()


func status_text() -> String:
	if not is_active():
		return "파괴 · 성벽과 수정구 수리 필요"
	if not staffed():
		return "휴면 · 마법사 부재"
	if not arrived():
		return "담당자 이동 중"
	if _is_day():
		return "배치 완료 · 밤에 작동"
	return "비행 억제 중" if projecting() else "가동 준비 중"


func _physics_process(delta: float) -> void:
	_clock += delta
	pulse = maxf(0.0, pulse - delta * 2.5)
	var ready_mage := staffed()
	_figures.visible = ready_mage
	if ready_mage:
		var facing := station - _figures.global_position if not arrived() else -global_basis.z
		_figures.global_position = _figures.global_position.move_toward(station, delta * 3.0)
		var speed := 0.0 if arrived() else 3.0
		if is_instance_valid(_model):
			_figures.look_at(_figures.global_position + facing.normalized(), Vector3.UP, true)
			_model.update(speed, delta)
		elif is_instance_valid(_elite_sprite):
			MercSprite3D.update(_elite_sprite, facing, speed)
	var night := not _is_day()
	charge = minf(WARMUP, charge + delta) if ready_mage and arrived() and night else 0.0
	_instrument.visible = not SiegeTarget3D.is_destroyed(get_parent())
	_instrument.pose(_clock, charge / WARMUP, night)
	if not _field:
		return
	# 중첩되더라도 한 지점에 한 줄만 그린다.
	_field.visible = charge > 0
	if _field.visible:
		for other in get_tree().get_nodes_in_group("gravity_orbs_3d"):
			if other.charge > charge or (other.charge == charge and other.is_greater_than(self)):
				_field.hide()
				break
		_field.pose(_clock, charge / WARMUP, pulse)
