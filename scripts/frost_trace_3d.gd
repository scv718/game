extends Node3D

## 지면의 자국 하나가 이동 배율 한 출처를 소유한다. 시전자는 움직여도 접점은 고정이다.
const Ground := preload("res://scripts/melee_contact_3d.gd")
const Sight := preload("res://scripts/path_snare_3d.gd")
const Art := preload("res://scripts/vfx/skill_frost_trace.gd")
const Role := MonsterRoles3D.Role
const EPS := 0.00001

signal entered(enemy: EnemyActor3D)

class Track:
	var enemy: EnemyActor3D
	var last_tick: int
	var exit_at := -1.0
	var last_print: Vector3
	var steps := 0

var direct_id: int
var age := 0.0
var radius: float
var duration: float
var thaw: float
var active := true
var _factor: float
var _tracks := {}
var _born: int
var _art: Art


static func leave(caster: MercenaryActor3D, point: Vector3, contact: Vector3, primary: int, def: Dictionary) -> void:
	var field := new()
	field.name = &"FrostTrace"
	field.top_level = true
	field.position = point
	field.process_mode = Node.PROCESS_MODE_PAUSABLE
	field.process_physics_priority = 12
	field.direct_id = primary
	field._born = Engine.get_physics_frames()
	field.radius = def.radius
	field.duration = def.duration
	field.thaw = def.thaw
	field._factor = def.slow_factor
	caster.add_child(field)
	field._art = Art.new()
	field.add_child(field._art)
	field._art.plant(field.radius, contact)
	# 착탄 때 이미 서 있는 후속 적에게도 첫 물리 틱부터 적용한다.
	field._refresh()


func _eligible(foe: Variant) -> bool:
	return Ground.ground_enemy(foe) and foe.current_hp > 0 and foe.get_instance_id() != direct_id \
		and foe.get_world_3d() == get_world_3d() and absf(foe.global_position.y - global_position.y) <= Ground.HEIGHT_EPSILON \
		and foe.role not in [Role.BOSS, Role.SIEGE, Role.COMMANDER] and foe.get_meta(&"tier", "common") == "common" \
		and not foe.is_in_group(&"ghosts_3d") and (foe._climber == null or foe._climber.phase != WallClimber3D.Phase.TOP)


func _touch(foe: EnemyActor3D, tick: int) -> void:
	var key := foe.get_instance_id()
	var t: Track = _tracks.get(key)
	var entering := t == null or t.exit_at >= 0.0
	if t == null:
		t = Track.new()
		t.enemy = foe
		_tracks[key] = t
		foe.tree_exiting.connect(_release.bind(key))
	t.last_tick = tick
	if entering:
		t.exit_at = -1.0
		t.last_print = foe.global_position
		# 겹친 자국은 같은 발자국을 두 번 그리지 않는다.
		t.steps = 0 if foe._eclipse_rate > _factor + EPS else 3
		foe.set_eclipse_rate(get_instance_id(), _factor)
		entered.emit(foe)


func _refresh() -> void:
	var tick := Engine.get_physics_frames()
	if active:
		# 격자는 이 틱의 이동 전에 만들어졌을 수 있다. 후보만 한 칸 넉넉히 읽고 실제 반경을 다시 잰다.
		for foe in EnemyGrid3D.near(get_tree(), global_position, radius + 1.0):
			if not _eligible(foe) or WorldCoords3D.distance_xz(global_position, foe.global_position) > radius + EPS:
				continue
			if Sight.path_open(self, global_position, foe.global_position):
				_touch(foe, tick)
	for key: int in _tracks.keys():
		var t: Track = _tracks[key]
		var foe := t.enemy
		if t.last_tick != tick:
			# 벽 너머나 다른 층에는 잔여 감속도 넘기지 않는다.
			if not _eligible(foe) or not Sight.path_open(self, global_position, foe.global_position):
				_release(key)
				continue
			if t.exit_at < 0.0:
				t.exit_at = minf(age, duration)
			var progress := (age - t.exit_at) / thaw
			if progress >= 1.0 - EPS:
				_release(key)
				continue
			foe.set_eclipse_rate(get_instance_id(), lerpf(_factor, 1.0, progress))
		if t.steps < 3 and t.exit_at < 0.0 and (t.steps == 0 or WorldCoords3D.distance_xz(t.last_print, foe.global_position) >= 0.82):
			_art.step(foe, t.last_print, t.steps)
			t.last_print = foe.global_position
			t.steps += 1


func _release(key: int) -> void:
	var t: Track = _tracks.get(key)
	if t == null:
		return
	_tracks.erase(key)
	var foe := t.enemy
	if is_instance_valid(foe):
		foe.set_eclipse_rate(get_instance_id(), 1.0)
		var callback := _release.bind(key)
		if foe.tree_exiting.is_connected(callback):
			foe.tree_exiting.disconnect(callback)


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion() or _born == Engine.get_physics_frames():
		return
	var caster := get_parent() as MercenaryActor3D
	if not is_instance_valid(caster) or not caster.alive or caster.is_queued_for_deletion():
		_clear()
		return
	age += delta
	active = age + EPS < duration
	if age + EPS >= duration + thaw:
		_clear()
		return
	_refresh()
	_art.update_trace(age, clampf((age - duration) / thaw, 0.0, 1.0))


func _clear() -> void:
	active = false
	for key: int in _tracks.keys():
		_release(key)
	if not is_queued_for_deletion():
		queue_free()


func _exit_tree() -> void:
	_clear()
