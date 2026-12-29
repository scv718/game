extends "res://scripts/gravity/orb.gd"
## 성벽 거치와 전담자만 공유한다. 충전은 당일 밤에만 사용한다.
signal marked(enemy: Node)
signal cancelled(id: String, reason: String)
signal impacted(id: String, before: int, after: int)

const Effect = preload("res://scripts/gravity/rupture_effect.gd")
const MASK = CollisionLayers3D.MASK_ACTOR_SOLID
const KEY = &"rupture_reservation"
const POSTS = ["west_gate", "north_gate", "east_gate", "south_gate"]
const ROLES = [MonsterRoles3D.Role.COMMANDER, MonsterRoles3D.Role.SUPPORT]
const SHOTS = 2
const DUST = 2
const DAMAGE = 100
const MARK = 1.0
const COOLDOWN = 20.0
const RETRY = 2.0

var rounds := 0
var role: int = ROLES[0]
var post := "west_gate"
var victim: EnemyActor3D
var lock_id := ""
var time_left := 0.0
var wait := 0.0
var fx: Effect


func orb_group() -> String:
	return "rupture_orbs_3d"


func title() -> String:
	return "파열 수정구"


func _ready() -> void:
	super()
	_restore_post("")
	_instrument.material.set_shader_parameter("rupture", true)
	fx = Effect.new()
	add_child(fx)
	fx.top_level = true
	fx.global_basis = Basis.IDENTITY
	fx.build(global_position + Vector3.UP * 5.35)
	get_node("/root/GameTime").phase_changed.connect(_phase_changed)


func _phase_changed(_phase: int, _day: int) -> void:
	if _is_day():
		_release()
		wait = 0
		rounds = 0
		charge = 0
		fx.hide()


func _exit_tree() -> void:
	_release()


func status_text() -> String:
	if not projecting() and not (_is_day() and staffed() and arrived()):
		return super.status_text()
	if lock_id != "":
		return "표식 · 타격 준비"
	if rounds == 0:
		return "충전 필요" if _is_day() else "충전 없음"
	if wait > 0:
		return "재사용 %d초" % ceili(wait)
	return "표적 대기" if not _is_day() else "배치 완료"


# 문 개폐·내구도와 무관하게 성벽 중심에서 평면거리 순으로 선택한다.
func candidates() -> Array[String]:
	var dist := {}
	var origin: Vector3 = get_parent().global_position
	var ids: Array[String] = []
	for id in POSTS:
		var gate := DefensePosts3D.gate_of(get_tree(), id)
		if gate:
			var step := gate.global_position - origin
			dist[id] = Vector2(step.x, step.z).length_squared()
			ids.append(id)
	ids.sort_custom(func(a, b): return a < b if dist[a] == dist[b] else dist[a] < dist[b])
	if ids.is_empty():
		return ids
	var nearest := ids[0]
	var opposite = POSTS[(POSTS.find(nearest) + 2) % 4]
	return ids.filter(func(id): return id != opposite and dist[id] <= dist[nearest] * 2.25)


func _restore_post(saved: String) -> void:
	var allowed := candidates()
	if allowed.is_empty():
		return
	post = saved if saved in allowed else allowed[0]
	var gate = DefensePosts3D.gate_of(get_tree(), post)
	if gate != ground.door:
		ground = Ground.new(gate)


func choose(chosen: int, gate_id: String) -> bool:
	if not _is_day() or chosen not in ROLES or gate_id not in candidates():
		return false
	var gate = DefensePosts3D.gate_of(get_tree(), gate_id)
	if gate == null:
		return false
	role = chosen
	post = gate_id
	if gate != ground.door:
		ground = Ground.new(gate)
	return true


func recharge() -> bool:
	if not _is_day() or rounds > 0 or not is_active():
		return false
	if not get_node("/root/VillageResources").spend("arcane_dust", DUST):
		return false
	rounds = SHOTS
	return true


func to_snapshot() -> Dictionary:
	var data = super()
	data.merge({"type": "rupture", "role": role, "post": post, "rounds": rounds, "wait": wait})
	return data


func from_snapshot(data: Dictionary) -> void:
	super(data)
	_release()
	var restored = int(data.get("role", ROLES[0]))
	role = restored if restored in ROLES else ROLES[0]
	_restore_post(str(data.get("post", "")))
	rounds = clampi(int(data.get("rounds", 0)), 0, SHOTS)
	wait = clampf(float(data.get("wait", 0)), 0, COOLDOWN)


func reason(e: EnemyActor3D) -> String:
	if not is_instance_valid(e) or not e.alive or not e.is_inside_tree() or not e.is_visible_in_tree():
		return "dead"
	if e.role != role or e.get_meta("tier", "") == "boss" or e.is_airborne():
		return "role"
	var p = ground.door.to_local(e.global_position)
	if absf(p.x) > 10 or -p.z < 8 or -p.z > 40:
		return "outside"
	if e.has_meta(KEY) and e.get_meta(KEY) != get_instance_id():
		return "reserved"
	var ray = PhysicsRayQueryParameters3D.create(
		e.global_position + Vector3.UP * 90, e.global_position + Vector3.UP * 0.15, MASK
	)
	ray.hit_from_inside = true
	if not ground.space.intersect_ray(ray).is_empty():
		return "covered"
	if ground.base(e.global_position) != Ground.OKAY:
		return "ground"
	return ""


func _pick() -> EnemyActor3D:
	var best: EnemyActor3D
	var score = INF
	for e in get_tree().get_nodes_in_group("enemies_3d"):
		if not e is EnemyActor3D or reason(e) != "":
			continue
		var warning = e._specials != null and is_instance_valid(e._specials._warning)
		var rank = ground.door.global_position.distance_to(e.global_position) - (100 if warning else 0)
		if rank < score:
			score = rank
			best = e
	return best


func _release() -> void:
	if is_instance_valid(victim) and victim.get_meta(KEY, 0) == get_instance_id():
		victim.remove_meta(KEY)
	victim = null
	lock_id = ""


func _physics_process(dt: float) -> void:
	super(dt)
	fx.update_burst(dt)
	wait = maxf(0.0, wait - dt)
	if lock_id != "":
		var why = reason(victim) if projecting() else "offline"
		if why != "":
			wait = RETRY
			fx.hide()
			cancelled.emit(lock_id, why)
			_release()
			return
		time_left = maxf(time_left - dt, 0)
		fx.mark(victim.global_position, 1.0 - time_left / MARK)
		if time_left > 0.00001:
			return
		var hp = victim.current_hp
		fx.burst(victim.global_position)
		fx.update_burst(dt)
		rounds -= 1
		wait = COOLDOWN
		victim.take_damage_from(DAMAGE, self)
		impacted.emit(lock_id, hp, victim.current_hp)
		_release()
	elif rounds > 0 and wait < 0.00001 and projecting():
		victim = _pick()
		if victim == null:
			return
		victim.set_meta(KEY, get_instance_id())
		lock_id = victim.enemy_id
		time_left = MARK
		fx.mark(victim.global_position, 0)
		marked.emit(victim)
