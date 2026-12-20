extends Node3D

## 두 전면의 예고·판정·실제 흙판 위치를 같은 전술 시계에서 갱신한다.
const Plan := preload("res://scripts/split_ridge_plan_3d.gd")
const Ground := preload("res://scripts/split_ridge_ground_3d.gd")
const Art := preload("res://scripts/vfx/skill_split_ridge.gd")
const Slide := preload("res://scripts/weight_break_3d.gd").Slide
const Role := MonsterRoles3D.Role
const Y := Vector3.UP
const EPS := 0.00001

class Push:
	var enemy: EnemyActor3D
	var axis: Vector3
	var elapsed := 0.0
	var moved := 0.0
	var dust := 0.0

var plan: Plan
var age := 0.0
var fronts := PackedFloat32Array([0.0, 0.0])
var stopped := [false, false]
var struck := {}
var pushes: Array[Push] = []
var _prior := {}
var _birth: int
var _def: Dictionary
var _damage: int
var _art: Art
var _raised := false


static func fire(def: Dictionary, caster: Node3D, reach: float, damage: int) -> int:
	if not caster is MercenaryActor3D or caster._attack_cd <= 0.0:
		return 0
	var rig := caster._model3d as MercModel3D
	if rig != null and rig.has_strikes() and not rig.released_now():
		return 0
	var choice: Plan = Plan.predict(caster, reach, def)
	if choice == null:
		return 0
	var ridge := new()
	ridge.name = &"SplitRidge"
	ridge.top_level = true
	ridge.process_mode = Node.PROCESS_MODE_PAUSABLE
	ridge.process_physics_priority = 50
	ridge._birth = Engine.get_physics_frames()
	ridge._def = def
	ridge._damage = maxi(1, roundi(damage * float(def.power)))
	ridge.plan = choice
	caster.add_child(ridge)
	caster.death_started.connect(ridge._cancel)
	ridge.global_position = choice.start
	ridge._art = Art.new()
	ridge.add_child(ridge._art)
	ridge._art.prepare(caster, choice.start, choice.rays, choice.limits, def.width, def.length)
	return choice.forecast[0] + choice.forecast[1]


func _cancel(_actor = null) -> void:
	hide()
	queue_free()


func _physics_process(delta: float) -> void:
	if Engine.get_physics_frames() == _birth or is_queued_for_deletion() or delta <= 0.0:
		return
	var caster := get_parent() as MercenaryActor3D
	if caster == null or not caster.alive or caster.is_queued_for_deletion():
		_cancel()
		return
	var before := age
	age += delta
	_shift(delta)
	if not (stopped[0] and stopped[1]):
		_advance(before, delta)
	if not is_queued_for_deletion():
		if age >= float(_def.delay) + float(_def.travel) + float(_def.duration) + Art.FADE:
			queue_free()


func _advance(before: float, delta: float) -> void:
	var lead := float(_def.delay)
	var length := float(_def.length)
	var speed := length / float(_def.travel)
	var half := float(_def.width) * 0.5
	# 타격을 조사할 때 전후 두 위치만 남긴다. 전면과 반대쪽으로 달려오는 적도 건너뛰지 않는다.
	var current := {}
	if age + maxf(0.1, delta) >= lead:
		for e in EnemyGrid3D.near(get_tree(), plan.start, length + 4.0):
			if Ground.grounded(self, e) and not struck.has(e.get_instance_id()):
				current[e.get_instance_id()] = WorldCoords3D.flatten(e.global_position)
	# 틱 사이에 조회 반경 바깥으로 나간 경우에도 마지막 선분은 검사한다.
	var sample := current.duplicate()
	for id in _prior:
		if not current.has(id) and not struck.has(id):
			var e := instance_from_id(id) as EnemyActor3D
			if Ground.grounded(self, e):
				sample[id] = WorldCoords3D.flatten(e.global_position)
	var hits: Array[Dictionary] = []
	for i in 2:
		if stopped[i]:
			continue
		var dir := plan.rays[i]
		var from := fronts[i]
		var free := Ground.limit(self, plan.start + dir * from, dir, plan.limits[i] - from, half)
		plan.limits[i] = minf(plan.limits[i], from + free)
		var to := minf(plan.limits[i], maxf(0.0, age - lead) * speed)
		var done := age >= lead - EPS and to >= plan.limits[i] - EPS
		if age >= lead - EPS and free > EPS:
			if not _raised:
				SoundBank.play(self, "skill_earth", plan.start)
				_raised = true
			var begin := clampf((lead + from / speed - before) / delta, 0.0, 1.0)
			var end := clampf((lead + to / speed - before) / delta, begin, 1.0)
			_sweep(i, from, to, begin, end, sample, hits)
		fronts[i] = to
		_art.seek(i, age / lead, to, plan.limits[i], done)
		stopped[i] = done
	_prior = current
	hits.sort_custom(func(a: Dictionary, b: Dictionary):
		if a.time != b.time:
			return a.time < b.time
		if a.id != b.id:
			return a.id < b.id
		return a.lane < b.lane)
	for h in hits:
		if is_queued_for_deletion():
			return
		if not struck.has(h.id):
			_land(h)


func _sweep(lane: int, from: float, to: float, begin: float, end: float, sample: Dictionary, hits: Array[Dictionary]) -> void:
	var dir := plan.rays[lane]
	for id in sample:
		var p: Vector3 = sample[id]
		var prev: Vector3 = _prior.get(id, p)
		var a := prev.lerp(p, begin) - plan.start
		var b := prev.lerp(p, end) - plan.start
		var t := Ground.contact(a, b, dir, from, to, _def.width * 0.5)
		if t == INF:
			continue
		var point := plan.start + a.lerp(b, t)
		if not Ground.supported(self, point) or not Ground.Sight.path_open(self, point, p):
			continue
		hits.append({"id": id, "lane": lane, "time": lerpf(begin, end, t), "point": point})


func _land(hit: Dictionary) -> void:
	var enemy := instance_from_id(hit.id) as EnemyActor3D
	if not Ground.grounded(self, enemy):
		return
	struck[hit.id] = hit.lane
	var side := plan.axis.cross(Y) * (-1.0 if hit.lane == 0 else 1.0)
	_art.chips(hit.point, side)
	SoundBank.play(self, "hit_wall", hit.point)
	Runes3D.Combat.direct(_def.get("rune_action", {}), enemy, _damage)
	if is_queued_for_deletion() or not Ground.grounded(self, enemy):
		return
	if enemy.role in [Role.BOSS, Role.SIEGE] or enemy.get_meta("tier", "common") == "boss":
		return
	var slide := Push.new()
	slide.enemy = enemy
	slide.axis = side
	pushes.append(slide)


## 기존 추격과 사거리 내 공격은 유지한다. 스킬이 더한 변위만 재고 매 틱 몸체가 지날 구간을 다시 확인한다.
func _shift(delta: float) -> void:
	for slide in pushes:
		if slide.elapsed >= float(_def.duration):
			continue
		var enemy := slide.enemy
		if not Ground.grounded(self, enemy):
			slide.elapsed = _def.duration
			continue
		slide.elapsed = minf(_def.duration, slide.elapsed + delta)
		var u := slide.elapsed / float(_def.duration)
		var wanted := float(_def.push) * u * (2.0 - u) - slide.moved
		var room := Slide.room(enemy, slide.axis, wanted) if wanted > EPS else 0.0
		if room > EPS:
			var p := enemy.global_position
			enemy.global_position += slide.axis * room
			slide.moved += room
			EnemyGrid3D.invalidate()
			_art.scrape(p, slide.axis, room, slide.moved >= slide.dust)
			if slide.moved >= slide.dust:
				slide.dust = slide.moved + 0.44
		if room < wanted - EPS:
			slide.elapsed = _def.duration
