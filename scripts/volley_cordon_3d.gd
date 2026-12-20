extends Node3D

## 예고, 낙하, 착탄을 같은 물리 시계로 진행한다. 장면 종료 뒤 실행되는 예약 타격은 없다.
const Plan := preload("res://scripts/volley_cordon_plan_3d.gd")
const Art := preload("res://scripts/vfx/skill_volley_cordon.gd")
const EPS := 0.00001

var points: PackedVector3Array
var forecast: PackedInt32Array
var age := 0.0
var next_zone := 0
var struck := {}
var _origin: Vector3
var _on_wall: bool
var _def: Dictionary
var _damage: int
var _birth: int
var _zones: Array[Art] = []
var _refresh := 0


static func fire(def: Dictionary, origin: Vector3, damage: int, reach: float, parent: Node, caster: MercenaryActor3D) -> int:
	var plan: Plan = Plan.predict(caster, origin, reach, def)
	if plan == null or parent.is_queued_for_deletion():
		return 0
	var field := new()
	field.name = &"VolleyCordon"
	field.top_level = true
	field.process_mode = Node.PROCESS_MODE_PAUSABLE
	field.process_physics_priority = 12
	field._birth = Engine.get_physics_frames()
	field._def = def
	field._damage = maxi(1, roundi(damage * float(def.power)))
	field._origin = origin
	field._on_wall = caster.on_wall
	field.points = plan.points
	field.forecast = plan.forecast
	parent.add_child(field)
	field._warn()
	return plan.forecast[0] + plan.forecast[1] + plan.forecast[2]


func _warn() -> void:
	for i in points.size():
		var mark := Art.new()
		_zones.append(mark)
		add_child(mark)
		mark.prepare(points[i], _def.radius, i)
		mark.seek(-_time(i))
	for gate in get_tree().get_nodes_in_group(&"gates_3d"):
		if gate is Gate3D and gate.get_world_3d() == get_world_3d() \
				and WorldCoords3D.distance_xz(points[1], gate.global_position) < _def.spacing + _def.radius + 5.0:
			gate.gate_state_changed.connect(_gate_changed)


func _gate_changed(_gate: Node, _open: bool) -> void:
	_refresh = 2  # 상태 신호와 물리 서버의 충돌체 갱신이 한 틱 어긋나는 경우까지 다시 자른다.


func _time(i: int) -> float:
	return float(_def.delay) + i * float(_def.gap)


func _physics_process(delta: float) -> void:
	if Engine.get_physics_frames() == _birth or get_parent().is_queued_for_deletion():
		return
	age += delta
	var open := true
	for i in points.size():
		var dt := age - _time(i)
		if open and next_zone < points.size():
			open = Plan.Ground.path_open(self, _origin, points[i])
			if i > 0:
				open = open and Plan.Ground.path_open(self, points[i - 1], points[i])
		if i >= next_zone:
			if _refresh > 0:
				_zones[i].rebuild()
			_zones[i].visible = open
			if dt >= -EPS:
				dt = maxf(0.0, dt)
				if open and _still_connected(i):
					_land(i)
				else:
					_zones[i].hide()
				next_zone += 1
		_zones[i].seek(dt)
	_refresh = maxi(0, _refresh - 1)
	if age >= _time(points.size() - 1) + Art.FADE:
		queue_free()


func _still_connected(index: int) -> bool:
	if not _on_wall and not Plan.connected(self, WorldCoords3D.flatten(_origin), points[0]):
		return false
	for i in index + 1:
		if not Plan.Ground.floor_clear(self, points[i], false):
			return false
		if i > 0 and not Plan.connected(self, points[i - 1], points[i]):
			return false
	return true


func _land(i: int) -> void:
	var center := points[i]
	var targets := []
	for e in EnemyGrid3D.near(get_tree(), center, _def.radius):
		if not Plan.grounded(self, e) or struck.has(e.get_instance_id()):
			continue
		if not Plan.connected(self, center, WorldCoords3D.flatten(e.global_position)):
			continue
		struck[e.get_instance_id()] = i
		targets.append(e)
	_zones[i].impact()
	var axis := (points[1] - points[0]).normalized()
	ElementSkills3D._land(_def, targets, center, _damage, axis, self)
