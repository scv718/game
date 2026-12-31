extends Node3D

## 조준이 끝난 뒤에는 선두의 참조를 가지지 않는다. 지면 좌표와 궁수의 발사 위치만 고정한다.
const GROUND := preload("res://scripts/eclipse_approach_3d.gd")
const CONTACT := preload("res://scripts/vfx/skill_contact.gd")
const ART := preload("res://scripts/vfx/skill_path_snare.gd")
const Y := Vector3.UP
const EPS := 0.00001
const BLOCKERS := CollisionLayers3D.MASK_ACTOR_SOLID & ~CollisionLayers3D.GROUND

enum Phase { FLYING, ARMED, BOUND, EXPIRED, CUT }

var phase := Phase.FLYING
var origin: Vector3
var start: Vector3
var travel: float
var age := 0.0
var caught: EnemyActor3D
var _def: Dictionary
var _damage: int
var _art: ART
var _previous := {}


static func available(caster: MercenaryActor3D) -> bool:
	return is_instance_valid(caster) and caster.is_inside_tree() and not caster.is_queued_for_deletion() \
		and caster.alive and not caster.on_wall and absf(caster.global_position.y) <= 0.1 \
		and caster.merc_data != null and caster.merc_data.merc_class == MercenaryData.MercClass.ARCHER \
		and not caster.get_tree().paused and not caster.has_node(^"PathSnare")


## 성문을 닫은 틱에는 새 충돌체가 물리 서버에 아직 반영되지 않을 수 있다.
static func path_open(node: Node3D, from: Vector3, to: Vector3, exclude: Array[RID] = []) -> bool:
	var world := node.get_world_3d()
	if not GROUND.clear_path(world.direct_space_state, from, to, exclude):
		return false
	for gate in node.get_tree().get_nodes_in_group(&"gates_3d"):
		if not gate is Gate3D or not gate.is_closed() or gate.get_world_3d() != world:
			continue
		var col := gate.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
		if col == null or not col.shape is BoxShape3D:
			continue
		var size: Vector3 = col.shape.size
		var bounds := AABB(-0.5 * size, size)
		if bounds.intersects_segment(col.to_local(from + Y), col.to_local(to + Y)) != null:
			return false
	return true


## 조준 때에는 빈 땅이어야 한다. 비행 도중 먼저 들어온 적은 착지 직후 따로 판정한다.
static func floor_clear(owner_3d: Node3D, point: Vector3, empty: bool, radius := 1.1) -> bool:
	if not WorldCoords3D.is_in_bounds_xz(point) or absf(point.y) > 0.1:
		return false
	var space := owner_3d.get_world_3d().direct_space_state
	var down := PhysicsRayQueryParameters3D.create(point + Y * 1.3, point - Y * 0.3, CollisionLayers3D.MASK_ACTOR_SOLID)
	down.hit_from_inside = true
	var hit := space.intersect_ray(down)
	if hit.is_empty() or hit.normal.y < 0.95 or absf(hit.position.y - point.y) > 0.1 \
			or (hit.collider.collision_layer & CollisionLayers3D.GROUND) == 0:
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	var footprint := SphereShape3D.new()
	footprint.radius = 0.47
	query.shape = footprint
	query.transform.origin = point + Y * 0.53
	query.collision_mask = BLOCKERS | (CollisionLayers3D.MASK_ACTORS if empty else 0)
	if not space.intersect_shape(query, 1).is_empty():
		return false
	if empty:
		for e in EnemyGrid3D.near(owner_3d.get_tree(), point, radius):
			if e.is_inside_tree() and e.get_world_3d() == owner_3d.get_world_3d() and absf(e.global_position.y - point.y) <= 0.1:
				return false
	return true


static func launch(caster: MercenaryActor3D, point: Vector3, def: Dictionary, power: int) -> bool:
	if not available(caster):
		return false
	var field := new()
	field.name = &"PathSnare"
	field.process_mode = Node.PROCESS_MODE_PAUSABLE
	field.process_physics_priority = 12  # 이동과 간격 조정이 끝난 실제 두 위치를 잇는다.
	field.top_level = true
	field.position = point
	field.origin = caster.global_position
	field.start = CONTACT.source(caster, field.origin + Y * 1.2, (point - field.origin).normalized())
	# 먼 사선에서도 0.45초 앞의 선두보다 먼저 땅에 닿는다.
	field.travel = clampf(field.start.distance_to(point) / (RangedSkills3D.SHOT_SPEED * 2.0), 0.14, 0.24)
	field._def = def.duplicate()
	field._def.rune_action = Runes3D.Combat.action(caster)
	field._damage = maxi(1, roundi(power * float(def.power)))
	caster.add_child(field)
	field._art = ART.new()
	field.add_child(field._art)
	field._art.shoot(field.start, point, def.radius)
	return true


func _physics_process(delta: float) -> void:
	var caster := get_parent() as MercenaryActor3D
	if not is_instance_valid(caster) or not caster.alive or caster.is_queued_for_deletion():
		_finish()
		return
	match phase:
		Phase.FLYING:
			_fly(delta)
		Phase.ARMED:
			_check_entries(delta)
		Phase.BOUND:
			age += delta
			if not is_instance_valid(caught) or not caught.alive or not caught.is_inside_tree():
				_release()
				# 처치한 경우에는 마지막 접점의 매듭 파열만 마친다.
				if age >= ART.FADE:
					_finish()
					return
			if age + EPS >= float(_def.bind):
				_finish()
			else:
				_art.pull(caught, age, _def.bind)
		Phase.EXPIRED, Phase.CUT:
			age += delta
			if age + EPS >= ART.FADE:
				_finish()
			else:
				_art.fade(age / ART.FADE)


func _fly(delta: float) -> void:
	age += delta
	var progress := minf(1.0, age / travel)
	var space := get_world_3d().direct_space_state
	var tip := _art.head(progress)
	var ray := PhysicsRayQueryParameters3D.create(_art.head(maxf(0.0, (age - delta) / travel)), tip, BLOCKERS)
	ray.hit_from_inside = true
	var obstruction := space.intersect_ray(ray)
	if not obstruction.is_empty() or not path_open(self, origin, global_position) \
			or (progress >= 1.0 and not floor_clear(self, global_position, false)):
		phase = Phase.CUT
		age = 0.0
		_art.cut(obstruction.get("position", tip))
		return
	_art.fly(progress)
	if progress >= 1.0:
		phase = Phase.ARMED
		age = 0.0
		_art.plant()
		_check_entries(0.0)


## 선분과 원의 첫 교점. 틱 끝에 더 깊이 들어온 적보다 먼저 줄을 밟은 적이 우선이다.
static func crossing(from: Vector3, to: Vector3, radius: float) -> float:
	var s := from.slide(Y)
	var d := (to - from).slide(Y)
	var c := s.length_squared() - radius * radius
	if c <= 0.000001:
		return 0.0
	var a := d.length_squared()
	var b := s.dot(d)
	if a <= 0.00000001 or b >= 0.0:
		return INF
	# 접선 부근에서 큰 두 제곱값의 뺄셈 오차를 줄이고 허용 오차를 거리 기준으로 둔다.
	var cross := s.x * d.z - s.z * d.x
	var disc := a * radius * radius - cross * cross
	if disc < -0.000001 * a:
		return INF
	var t := (-b - sqrt(maxf(0.0, disc))) / a
	return clampf(t, 0.0, 1.0) if t <= 1.0 + EPS else INF


func _check_entries(delta: float) -> void:
	var point := global_position
	var radius: float = _def.radius
	var next := {}
	for enemy in EnemyGrid3D.near(get_tree(), point, radius + EnemyGrid3D.CELL):
		if GROUND.eligible(enemy, point.y) and enemy.get_world_3d() == get_world_3d():
			next[enemy.get_instance_id()] = enemy.global_position
	# 틱 사이에 반경을 완전히 지나친 적도 직전 표본이 있으면 한 번 더 검사한다.
	var ids := next.keys()
	for id: int in _previous:
		if not next.has(id):
			ids.append(id)
	var first := INF
	var chosen: EnemyActor3D
	for id: int in ids:
		var enemy := instance_from_id(id) as EnemyActor3D
		if not GROUND.eligible(enemy, point.y) or enemy.get_world_3d() != get_world_3d():
			continue
		var now := enemy.global_position
		var prev: Vector3 = _previous.get(id, now)
		var t := crossing(prev - point, now - point, radius)
		if is_inf(t):
			continue
		if delta > 0.0 and not _previous.has(id):
			t = 1.0
		if age + t * delta + EPS >= float(_def.duration):
			continue
		if not path_open(self, point, now) or not path_open(self, point, prev.lerp(now, t)):
			continue
		if t < first - EPS or (absf(t - first) <= EPS and id < chosen.get_instance_id()):
			first = t
			chosen = enemy
	_previous = next
	if chosen != null:
		_trigger(chosen)
		return
	age += delta
	if age + EPS >= float(_def.duration):
		phase = Phase.EXPIRED
		age = 0.0
		_previous.clear()
		_art.loosen()
	else:
		_art.waiting(age, _def.duration)


func _trigger(enemy: EnemyActor3D) -> void:
	phase = Phase.BOUND
	_previous.clear()
	caught = enemy
	_art.snap(enemy, age <= EPS)
	age = 0.0
	# 월식 봉합과 동일한 이동 전용 제약. 출처별로 해제해 다른 덫이나 감속을 풀지 않는다.
	enemy.set_eclipse_rate(get_instance_id(), 0.0)
	Runes3D.Combat.direct(_def.get("rune_action", {}), enemy, _damage)


func _release() -> void:
	if is_instance_valid(caught):
		caught.set_eclipse_rate(get_instance_id(), 1.0)
	caught = null


func _finish() -> void:
	_release()
	hide()
	queue_free()


func _exit_tree() -> void:
	_release()
