extends RefCounted
## Special attacks share a game-time clock for their warning, movement and hits.

const Warning := preload("res://scripts/monster_telegraph_3d.gd")
const Descent := preload("res://scripts/gravity/descent.gd")
const Flight := preload("res://scripts/gargoyle_flight_3d.gd")
const BLOCKERS := CollisionLayers3D.BUILDING | CollisionLayers3D.WALL | CollisionLayers3D.GATE
const LOOKS := {
	"giant_troll": ["WarCry"], "rotten_minotaur": ["HornCharge"],
	"wallbreaker": ["Ram"], "headless_knight": ["ShieldRiposte"],
	"lizardman_warlord": ["GlaiveSweep"], "rift_gargoyle": ["Pounce"],
	"funeral_bellkeeper": ["Toll"], "ragged_flesh_golem": ["Heave", "GateSmash", "Unseam"],
	"crawling_flesh_mass": ["Haul", "Spread", "Residue"],
}
const BOSSES := ["ragged_flesh_golem", "crawling_flesh_mass"]
# Display name, impact times, end of recovery, cooldown, shape, half width/radius and length/angle.
const PATTERNS := {
	"WarCry": ["통나무 군령", [1.2], 2.2, 0.0, "oval", Vector2(7, 7)],
	"HornCharge": ["뿔 들이받기", [1.2], 3.15, 15.0, "line", Vector2(1.25, 12)],
	"Ram": ["뼈팔 공성 강타", [1.6], 2.85, 16.0, "line", Vector2(1.65, 5)],
	"ShieldRiposte": ["방패 뒤 반격", [1.1], 2.2, 16.0, "arc", Vector2(4.7, 0.68)],
	"GlaiveSweep": ["전열 휩쓸기", [1.2], 2.4, 14.0, "arc", Vector2(6, 1.32)],
	"Pounce": ["석상 도약", [Flight.LAND], 2.85, 18.0, "oval", Vector2(2.6, 2.6)],
	"Toll": ["장례종 타종", [1.6], 3.0, 20.0, "oval", Vector2(15, 15)],
	"Heave": ["엇갈린 양팔", [1.1, 1.7], 3.8, 10.0, "arc", Vector2(6.5, 0.58)],
	"GateSmash": ["성문 내려찍기", [1.7], 4.1, 16.0, "line", Vector2(2.3, 6)],
	"Unseam": ["봉합 벌어짐", [1.8], 4.3, 20.0, "oval", Vector2(7.2, 7.2)],
	"Haul": ["네 손 끌어당기기", [1.4], 4.0, 11.0, "line", Vector2(2.2, 8)],
	"Spread": ["한쪽으로 퍼지기", [1.3], 3.3, 13.0, "oval", Vector2(4.8, 6.0)],
	"Residue": ["무거운 잔흔", [1.6], 3.8, 18.0, "line", Vector2(2.8, 8)],
}
const TRAVEL := {"HornCharge": 0.80, "Haul": 0.60}
const NON_DAMAGE := ["WarCry", "Toll", "Residue"]
const LOW_HP := 0.60
const SLOW_META := &"monster_residue_slow"

var unit: CharacterBody3D
var look: String
var boss: bool
var active := ""
var elapsed := 0.0
var did_basic_attack := false
var phase_two := false
var _time := 0.0
var _next_scan := 1.5
var _cooldown := {}
var descent: Descent
var _cancelled_dive := false
var _grounded_until := 0.0
var _rotation := 0
var _strike_index := 0
var _origin := Vector3.ZERO
var _facing := Vector3.FORWARD
var _center := Vector3.ZERO
var _size := Vector2.ZERO
var _structure: Node3D
var _pack: RefCounted
var _war_cry_used := false
var _warning: MeshInstance3D
var _residue: MeshInstance3D
var _residue_end := 0.0
var _residue_scan := 0.0
var _slowed: Array[Node3D] = []
var _travelled := 0.0
var _travel_limit := 0.0
var _travel_stopped := false
var _charge_brake := INF
var _hit_units := {}
var _guard_hits := 0
var _guard_until := 0.0
var _guard_source: Node3D


static func attach(actor: CharacterBody3D) -> RefCounted:
	var id: String = actor.sprite_look
	var expected := "boss" if id in BOSSES else "elite"
	if not LOOKS.has(id) or actor.is_in_group("ghosts_3d") or str(actor.get_meta("tier", "")) != expected:
		return null
	var controller := new()
	controller.unit = actor
	controller.look = id
	controller.boss = expected == "boss"
	return controller


func arm_pack(pack: RefCounted) -> void:
	if _war_cry_used:
		pack.finish_rally()
	else:
		_pack = pack


func snapshot() -> Dictionary:
	var waits := {}
	for id in _cooldown:
		var left := float(_cooldown[id]) - _time
		if left > 0.0:
			waits[id] = left
	var ready_in := maxf(_next_scan - _time, 0.0)
	if active != "":
		ready_in = float(PATTERNS[active][2]) - elapsed + 0.4
	return {"basic": did_basic_attack, "phase_two": phase_two, "war_cry": _war_cry_used,
		"next": _rotation, "waits": waits, "ready_in": ready_in}


func restore(data: Dictionary) -> void:
	did_basic_attack = bool(data.get("basic", false))
	_war_cry_used = bool(data.get("war_cry", false))
	phase_two = boss and bool(data.get("phase_two", false))
	if phase_two:
		unit.mark_special_phase_two(false)
	var choices: Array = LOOKS[look]
	_rotation = clampi(int(data.get("next", 0)), 0, choices.size() - 1)
	_next_scan = _time + clampf(float(data.get("ready_in", 1.5)), 0.0, 5.0)
	var waits: Dictionary = data.get("waits", {})
	for id in choices:
		if waits.has(id):
			_cooldown[id] = _time + clampf(float(waits[id]), 0.0, float(PATTERNS[id][3]))


func filter_hit(amount: int, source: Node3D) -> int:
	if look != "headless_knight" or not _valid(source):
		return amount
	var toward := _flat(source.global_position - unit.global_position).normalized()
	var front: Vector3 = -unit._visual.global_basis.z
	if toward.dot(front) < 0.45:
		return amount
	if active == "ShieldRiposte" and elapsed < float(PATTERNS.ShieldRiposte[1][0]):
		return maxi(1, roundi(amount * 0.55))
	if _available("ShieldRiposte"):
		_guard_hits = _guard_hits + 1 if _time <= _guard_until else 1
		_guard_until = _time + 2.0
		_guard_source = source
	return amount


func tick(delta: float, allow_start: bool) -> bool:
	_time += delta
	_tick_residue()
	if look == "rift_gargoyle" and descent == null and active == "" and Descent.covered(unit):
		_grounded_until = _time + 0.75
	if active != "":
		# Sample the ascent too when one long update would span the entire flight.
		if active == "Pounce" and delta > 0.05 and unit.get_tree().has_group("gravity_orbs_3d"):
			while delta > 0.05 and active == "Pounce" and elapsed < Flight.LAND:
				_advance(0.05)
				delta -= 0.05
			if active == "":
				return true
		_advance(delta)
		return true
	if boss and allow_start and not phase_two and float(unit.current_hp) <= float(unit.max_hp) * LOW_HP:
		phase_two = true
		unit.mark_special_phase_two(true)
		_next_scan = maxf(_next_scan, _time + 0.24)
	if not allow_start or _time < _next_scan or (boss and not did_basic_attack):
		return false
	_next_scan = _time + 0.18
	if unit._eclipse_rate <= 0.0 or unit.on_wall or unit.is_fleeing():
		return false
	var choices: Array = LOOKS[look]
	for step in choices.size():
		var index := (_rotation + step) % choices.size()
		var id: String = choices[index]
		if _available(id) and _try_start(id):
			_rotation = (index + 1) % choices.size()
			return true
	return false


func _available(id: String) -> bool:
	return _time >= float(_cooldown.get(id, 0.0))


func _try_start(id: String) -> bool:
	if id in ["Unseam", "Residue"] and not phase_two:
		return false
	var row: Array = PATTERNS[id]
	var here := unit.global_position
	var facing := _flat(-unit._visual.global_basis.z).normalized()
	var center := here
	var size: Vector2 = row[5]
	var structure: Node3D
	if id in ["Ram", "GateSmash"]:
		structure = unit.special_structure_target()
		if not _valid(structure):
			return false
		facing = _direction_to(structure.global_position, facing)
		center = here - facing * 0.4
		size.y = minf(size.y, unit.special_structure_distance(structure) + 1.0)
	elif id == "WarCry":
		if _pack == null or _pack != unit.pack or not _pack.is_marching():
			return false
	elif id == "ShieldRiposte":
		if _guard_hits < 2 or _time > _guard_until or not _legal_target(_guard_source):
			return false
		if not _inside(_guard_source.global_position, here, facing, "arc", size):
			return false
	elif id == "Pounce":
		if _time < _grounded_until or Descent.covered(unit):
			return false
		center = Flight.destination(unit, _nearby(here, Flight.RANGE))
		if not center.is_finite():
			return false
		facing = _direction_to(center, facing)
	else:
		var min_range := 6.0 if id == "HornCharge" else 0.0
		var max_range := maxf(size.x, size.y)
		if id == "Spread":
			min_range = 2.8
			max_range = 14.5
		var eligible := _nearby(here, max_range, min_range)
		if eligible.is_empty():
			return false
		var target: Node3D = eligible[0]
		if id not in ["Toll", "Unseam"]:
			facing = _direction_to(target.global_position, facing)
		match id:
			"GlaiveSweep":
				var count := 0
				for candidate in eligible:
					if _inside(candidate.global_position, here, facing, "arc", size):
						count += 1
				if count < 2:
					return false
			"Spread":
				center = here + facing * 8.6
			"Haul", "Residue":
				size.y = _clear_length(here, facing, size.y)
				if size.y < 1.5:
					return false
			"HornCharge":
				size.y = _clear_length(here, facing, size.y)
				if size.y < min_range:
					return false
	if id not in NON_DAMAGE and _crowded(center, _radius(row[4], size)):
		return false
	_begin(id, facing, center, size, structure)
	return true


func _begin(id: String, facing: Vector3, center: Vector3, size: Vector2, structure: Node3D) -> void:
	active = id
	elapsed = 0.0
	_origin = unit.global_position
	_facing = facing
	_center = center
	_size = size
	_structure = structure
	_strike_index = 0
	_cancelled_dive = false
	_travelled = 0.0
	_travel_stopped = false
	_charge_brake = INF
	_travel_limit = size.y
	_hit_units.clear()
	if id == "ShieldRiposte":
		_guard_hits = 0
	var row: Array = PATTERNS[id]
	_cooldown[id] = _time + float(row[3])
	unit.velocity = Vector3.ZERO
	unit._fast_room = 0.0
	# Spread is authored toward the creature's left. The ground ellipse points out from that flank.
	var body_direction := facing.rotated(Vector3.UP, -PI * 0.5) if id == "Spread" else facing
	unit._face_towards(_origin + body_direction, 1.0)
	unit.show_special_intent(row[0], Color(1.0, 0.78, 0.48), float(row[1][-1]))
	unit.begin_special_motion(id)
	_show_warning()


func _advance(delta: float) -> void:
	if descent != null:
		unit.velocity = Vector3.ZERO
		if not descent.advance(unit, delta):
			# Lost the footprint. Resume travel from the last safe pose, never the slam.
			descent = null
		elif descent.age >= Descent.DURATION:
			_origin = descent.goal
			_cooldown.Pounce = maxf(_cooldown.Pounce, _time + 4.0)
			_grounded_until = _time + 0.75
			_finish()
		return
	var row: Array = PATTERNS[active]
	var previous := elapsed
	elapsed = minf(elapsed + delta, row[2])
	unit.velocity = Vector3.ZERO
	unit._fast_room = 0.0
	if active == "Pounce" and _strike_index == 0:
		if not _cancelled_dive and previous <= Flight.LIFT and Descent.covered(unit):
			interrupt()
			return
		var before := unit.global_position
		if elapsed < Flight.LAND and elapsed + 0.00001 >= Flight.LAND:
			elapsed = Flight.LAND
		if not Flight.advance(unit, _origin, _center, elapsed):
			interrupt()
			return
		if elapsed > Flight.LIFT and not _cancelled_dive and unit.get_tree().has_group("gravity_orbs_3d"):
			var drop := Descent.new()
			if drop.capture(unit, before, elapsed):
				descent = drop
				_cancelled_dive = true
				_clear_warning()
				unit.show_special_intent("하강", Color("92ffeb"), Descent.DURATION)
				return
		if _cancelled_dive and elapsed >= Flight.LAND:
			_finish()
			return
		if unit.is_airborne():
			Flight.project_shadow(_warning, unit.ground_position(), unit.global_position.y - _origin.y)
	while _strike_index < row[1].size() and elapsed + 0.00001 >= float(row[1][_strike_index]):
		_impact()
		_strike_index += 1
		if _strike_index < row[1].size():
			_show_warning()
	if TRAVEL.has(active):
		var start := float(row[1][0])
		var travel := float(TRAVEL[active])
		var step := clampf(elapsed - start, 0.0, travel) - clampf(previous - start, 0.0, travel)
		if step > 0.0:
			_move_for_attack(step, travel)
			if active == "HornCharge" and _travel_stopped and is_inf(_charge_brake):
				_charge_brake = elapsed
	var animation_time := elapsed
	if active == "HornCharge" and _charge_brake < 2.0:
		animation_time += (2.0 - _charge_brake) * smoothstep(_charge_brake, _charge_brake + 0.12, elapsed)
	unit.update_special_motion(active, animation_time)
	if elapsed >= float(row[2]) or (active == "Pounce" and is_equal_approx(elapsed, float(row[2]))):
		_finish()


func _impact() -> void:
	_clear_warning()
	match active:
		"WarCry":
			if _pack != null and _pack == unit.pack:
				_pack.commit_charge(false)
				_war_cry_used = true
				_pack = null
		"Ram", "GateSmash":
			unit.hit_special_structure(_structure, 1.6 if active == "Ram" else 1.8, 0.18 if active == "Ram" else 0.24)
		"Toll":
			for target in _nearby(_center, _size.x):
				Runes3D.Combat.status(Runes3D.Combat.state(target), "monster_toll", 1.0, 3.0)
			unit.play_special_feedback("enemy_dread_bell", "", _center)
		"Residue":
			_create_residue()
		"Pounce":
			_area_hit(1.25)
			unit.play_special_feedback("skill_earth", "ground_slam", _center)
		"HornCharge", "Haul":
			pass
		"Heave":
			_area_hit(0.95 if _strike_index == 0 else 1.35)
			unit.play_special_feedback("skill_earth", "ground_slam", _origin + _hit_facing() * (_size.x * 0.7))
		"ShieldRiposte":
			_area_hit(1.15)
		"GlaiveSweep":
			_area_hit(1.25)
		"Spread":
			_area_hit(1.30)
		"Unseam":
			_area_hit(1.40)
			unit.play_special_feedback("skill_earth", "ground_slam", _center)


func _move_for_attack(delta: float, travel: float) -> void:
	if _travel_stopped or unit._eclipse_rate <= 0.0:
		return
	var start := unit.global_position
	var length := minf(_travel_limit - _travelled, _travel_limit * delta / travel)
	if length <= 0.0001:
		return
	var hit := unit.move_and_collide(_facing * length)
	var moved := _flat(unit.global_position - start).length()
	_travelled += moved
	var hit_body: Node3D = hit.get_collider() as Node3D if hit != null else null
	if active in ["HornCharge", "Haul"]:
		var targets := _nearby(start, moved + _size.x + 1.0)
		if _valid(hit_body) and hit_body.is_in_group("mercenaries_3d") and hit_body not in targets:
			targets.append(hit_body)
		for target in targets:
			var along := clampf(_flat(target.global_position - start).dot(_facing), 0.0, moved)
			var gap := _flat(target.global_position - (start + _facing * along)).length()
			if gap > _size.x + 0.4 or not _legal_target(target) or _hit_units.has(target.get_instance_id()):
				continue
			_hit_units[target.get_instance_id()] = true
			_hit_merc(target, 1.55 if active == "HornCharge" else 1.2)
			if active == "HornCharge":
				if _valid(target) and target is CharacterBody3D:
					target.move_and_collide(_facing * Runes3D.Combat.Brews.displace(target, 0.65))
				_travel_stopped = true
				break
	_travel_stopped = _travel_stopped or hit != null


func _area_hit(multiplier: float) -> void:
	var size := _hit_size()
	var facing := _hit_facing()
	var shape: String = PATTERNS[active][4]
	for target in _nearby(_center, _radius(shape, size)):
		if _inside(target.global_position, _center, facing, shape, size):
			_hit_merc(target, multiplier, true)


func _hit_merc(target: Node3D, multiplier: float, area := false) -> void:
	Runes3D.Combat.direct(Runes3D.Combat.action(unit, true), target, maxi(1, roundi(unit.attack_damage * multiplier)), unit, Callable(), null, null, {"area": area})


func _show_warning() -> void:
	var shape: String = PATTERNS[active][4]
	var size := _hit_size()
	var tint := Color(1.0, 0.27, 0.09, 0.85)
	if active in NON_DAMAGE:
		tint = Color(0.82, 0.45, 1.0, 0.82)
	_warning = Warning.create(unit, _center, _hit_facing(), shape, size, tint, 0.0 if active in NON_DAMAGE else _radius(shape, size))
	_warning.top_level = true
	_warning.global_position = _center + Vector3.UP * 0.09
	_warning.global_rotation.y = atan2(-_hit_facing().x, -_hit_facing().z)


func _hit_size() -> Vector2:
	return Vector2(_size.x + 0.3, 1.2) if active == "Heave" and _strike_index == 1 else _size


func _hit_facing() -> Vector3:
	return _facing.rotated(Vector3.UP, 0.38 if _strike_index == 0 else -0.26) if active == "Heave" else _facing


func _create_residue() -> void:
	_clear_residue()
	_residue = Warning.create(unit, _center, _facing, "line", _size, Color(0.77, 0.25, 0.84, 0.72), 0.0)
	_residue.global_rotation.y = atan2(-_facing.x, -_facing.z)
	_residue.top_level = true
	_residue.global_position = _center + Vector3.UP * 0.09
	_residue.remove_from_group(Warning.GROUP)
	_residue.set_meta("dimensions", _size)
	_residue_end = _time + 4.0
	_residue_scan = _time
	_tick_residue()


func _tick_residue() -> void:
	if not is_instance_valid(_residue):
		return
	if _time >= _residue_end:
		_clear_residue()
	elif _time >= _residue_scan:
		_residue_scan = _time + 0.10
		var size: Vector2 = _residue.get_meta("dimensions")
		var facing := -_residue.global_basis.z
		var origin := _residue.global_position
		var affected: Array[Node3D] = []
		for candidate in unit.get_tree().get_nodes_in_group("mercenaries_3d"):
			if _valid(candidate) and candidate.get("on_wall") != true and _inside(candidate.global_position, origin, facing, "line", size):
				affected.append(candidate)
		for target in _slowed:
			if target not in affected:
				_remove_slow(target)
		for target in affected:
			var sources: Dictionary = target.get_meta(SLOW_META, {})
			sources[unit.get_instance_id()] = true
			target.set_meta(SLOW_META, sources)
		_slowed = affected


func _remove_slow(target: Node3D) -> void:
	if is_instance_valid(target):
		var sources: Dictionary = target.get_meta(SLOW_META, {})
		sources.erase(unit.get_instance_id())
		if sources.is_empty():
			target.remove_meta(SLOW_META)


func _clear_residue() -> void:
	if is_instance_valid(_residue):
		_residue.queue_free()
	_residue = null
	for target in _slowed:
		_remove_slow(target)
	_slowed.clear()


func _clear_warning() -> void:
	if is_instance_valid(_warning):
		_warning.remove_from_group(Warning.GROUP)
		_warning.hide()
		_warning.queue_free()
	_warning = null


func _finish() -> void:
	descent = null
	if active == "Pounce":
		unit.global_position.y = _origin.y
		unit._has_nav_dest = false
		unit._stuck_timer = 0.0
	_clear_warning()
	unit.end_special_motion()
	active = ""
	_structure = null
	_next_scan = _time + 0.4


func interrupt() -> void:
	if descent != null and unit.alive:
		return
	if active != "":
		var rally_retry := active == "WarCry" and _pack != null
		var remaining := float(PATTERNS[active][2]) - elapsed if boss and _strike_index > 0 else 0.0
		_finish()
		if rally_retry:
			_next_scan = _time + 0.75
		else:
			_next_scan = maxf(_next_scan, _time + remaining)


func dispose() -> void:
	interrupt()
	_clear_residue()
	_pack = null


func _legal_target(target: Node3D) -> bool:
	return _valid(target) and target.get("on_wall") != true and absf(target.global_position.y - unit.global_position.y) < 2.0 and unit._has_line_of_fire(target)


func _nearby(origin: Vector3, limit: float, minimum := 0.0) -> Array[Node3D]:
	var targets: Array[Node3D] = []
	for candidate in unit.get_tree().get_nodes_in_group("mercenaries_3d"):
		if not _valid(candidate):
			continue
		var distance := _flat(candidate.global_position - origin).length()
		if distance >= minimum and distance <= limit and _legal_target(candidate):
			targets.append(candidate)
	targets.sort_custom(func(a, b): return _flat(a.global_position - origin).length_squared() < _flat(b.global_position - origin).length_squared())
	return targets


func _crowded(center: Vector3, radius: float) -> bool:
	for marker in unit.get_tree().get_nodes_in_group(Warning.GROUP):
		var other := float(marker.get_meta("radius", 0.0))
		if other > 0.0 and absf(marker.global_position.y - center.y) < 3.0 and _flat(marker.global_position - center).length() < other + radius:
			return true
	return false


func _direction_to(position: Vector3, fallback: Vector3) -> Vector3:
	var delta := _flat(position - unit.global_position)
	return delta.normalized() if delta.length_squared() > 0.001 else fallback


func _clear_length(origin: Vector3, facing: Vector3, length: float) -> float:
	var start := origin + Vector3.UP * 0.7
	var query := PhysicsRayQueryParameters3D.create(start, start + facing * length, BLOCKERS)
	var hit := unit.get_world_3d().direct_space_state.intersect_ray(query)
	return length if hit.is_empty() else maxf(0.0, _flat(hit.position - origin).length() - 0.25)


static func _inside(position: Vector3, origin: Vector3, facing: Vector3, shape: String, size: Vector2) -> bool:
	var offset := _flat(position - origin)
	var forward := facing.dot(offset)
	var lateral := facing.cross(Vector3.UP).dot(offset)
	match shape:
		"line":
			return forward >= 0.0 and forward <= size.y and absf(lateral) <= size.x
		"arc":
			return offset.length_squared() <= size.x * size.x and forward >= offset.length() * cos(size.y)
	return Vector2(lateral / size.x, forward / size.y).length_squared() <= 1.0


static func _radius(shape: String, size: Vector2) -> float:
	return size.length() if shape == "line" else (size.x if shape == "arc" else maxf(size.x, size.y))


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func _valid(node: Node) -> bool:
	return is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion() and node.get("alive") != false
