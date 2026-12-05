extends RefCounted
class_name KardinBlade3D

## 카르딘(kardin_blade, 가칭) "흑철의 검귀"(2026-12-06 사용자 컨셉, 수치 초안). 죽일수록 공격이 끊이지 않는 근접 폭딜.
## 칸: 살육 본능(패시브) · 흑철참 · 처형 · 검귀의 잔상(패시브) · 만인의 참수. 정의는 ElementSkills3D.SKILLS c_*.
## 처치 판정: 때리기 전 살아 있고 때린 뒤 죽었으면 카르딘의 처치(on_kill).

const LOOK := "kardin_blade"
const BONUS_META := "kd_next_bonus"     # 살육 본능: 다음 평타 강화
const BOSS_TIERS := ["boss", "elite"]   # 처형은 이 적을 즉사시키지 않고 추가 피해


static func is_kardin(actor: Node) -> bool:
	if not is_instance_valid(actor):
		return false
	var m = actor.get("merc_data")
	return m != null and MercSprite3D.look_for(m.id) == LOOK


static func _has(actor: Node, id: String) -> bool:
	return is_kardin(actor) and ElementSkills3D.has_unlocked(actor.merc_data, id)


## 때리고 처치면 true(살육 본능 발동).
static func strike(caster: Node3D, e: Node, dmg: int) -> bool:
	if not is_instance_valid(e) or not e.get("alive") or not e.has_method("take_damage"):
		return false
	e.take_damage(dmg)
	if is_instance_valid(e) and e.get("alive"):
		return false
	on_kill(caster)
	return true


## 살육 본능: 처치하면 평타 대기 초기화 + 다음 평타 강화.
static func on_kill(caster: Node3D) -> void:
	if not is_instance_valid(caster) or not _has(caster, "c_instinct"):
		return
	caster._attack_cd = 0.0
	caster.set_meta(BONUS_META, true)
	ElementSkills3D._fx("kardin_instinct", ImmortalKnight3D.body_center(caster), caster.get_parent())


## 평타 피해: 살육 본능 강화가 남아 있으면 한 번 쓴다.
static func basic_damage(caster: Node, dmg: int) -> int:
	if not is_kardin(caster) or not caster.get_meta(BONUS_META, false):
		return dmg
	caster.set_meta(BONUS_META, false)
	return roundi(dmg * float(ElementSkills3D.SKILLS["c_instinct"].power))


## 근접 평타 직후: 처치 확인 + 검귀의 잔상(조금 뒤 같은 적을 한 번 더 벤다).
static func after_basic(caster: Node3D, target: Node, dmg: int, was_alive: bool) -> void:
	if not is_kardin(caster):
		return
	if was_alive and is_instance_valid(target) and not target.get("alive"):
		on_kill(caster)
	if not _has(caster, "c_afterimage"):
		return
	var def: Dictionary = ElementSkills3D.SKILLS["c_afterimage"]
	caster.get_tree().create_timer(float(def.delay)).timeout.connect(func():
		if not is_instance_valid(caster) or not is_instance_valid(target) or not target.get("alive"):
			return
		var ghost := ElementSkills3D._fx("kardin_afterimage", ImmortalKnight3D.body_center(target as Node3D, 3.0), target.get_parent())
		if ghost != null:
			ghost.modulate.a = 0.7   # 잔상이니 살짝 비치게
		strike(caster, target, maxi(1, roundi(dmg * float(def.power)))))


## 흑철참: 가장 가까운 적 쪽으로 검기를 날려 직선 위 적을 모두 관통.
static func wave(def: Dictionary, origin: Vector3, dmg: int, reach: float, parent: Node, caster: Node3D) -> int:
	var tree := parent.get_tree()
	var near := RangedSkills3D.enemies_in_range(tree, origin, float(def.length))
	if near.is_empty():
		return 0
	var first: Node3D = near[0]
	var dir := Vector3(first.global_position.x - origin.x, 0.0, first.global_position.z - origin.z).normalized()
	var d2 := Vector2(dir.x, dir.z)
	var hits: Array = []
	for e in near:
		var rel := Vector2(e.global_position.x - origin.x, e.global_position.z - origin.z)
		if rel.dot(d2) > 0.0 and absf(rel.cross(d2)) <= float(def.width):
			hits.append(e)
	if hits.is_empty():
		return 0
	var length := float(def.length)
	var from := origin + Vector3.UP * 1.5
	var fx := ElementSkills3D._fx("kardin_wave", from, parent, 99, dir)
	var flight := length / float(def.speed)
	if fx != null:
		var tw := fx.create_tween()
		tw.tween_property(fx, "global_position", from + dir * length, flight)
		tw.tween_callback(fx.queue_free)
	var d := maxi(1, roundi(dmg * float(def.power)))
	for e in hits:   # 검기가 지나가는 때에 맞춰 벤다
		var t := clampf(Vector2(e.global_position.x - origin.x, e.global_position.z - origin.z).length() / float(def.speed), 0.02, flight)
		tree.create_timer(t).timeout.connect(func(): strike(caster, e, d))
	return hits.size()


## 처형: 사거리 안 체력 비율이 가장 낮은 적. 일반 적이 문턱 아래면 즉사, 보스·정예는 추가 피해.
static func execute(def: Dictionary, origin: Vector3, dmg: int, reach: float, parent: Node, caster: Node3D) -> int:
	var near := RangedSkills3D.enemies_in_range(parent.get_tree(), origin, maxf(reach, float(def.reach)))
	var best: Node3D = null
	var best_ratio := INF
	for e in near:
		var r := float(e.current_hp) / float(maxi(1, e.max_hp))
		if r < best_ratio:
			best_ratio = r
			best = e
	if best == null:
		return 0
	var big := str(best.get_meta("tier", "")) in BOSS_TIERS
	ElementSkills3D._fx("kardin_execute", ImmortalKnight3D.body_center(best, 3.0), parent)
	if not big and best_ratio <= float(def.threshold):
		strike(caster, best, int(best.current_hp) + 1)   # 즉사
	else:
		strike(caster, best, maxi(1, roundi(dmg * float(def.power) * (float(def.boss_bonus) if big else 1.0))))
	return 1


## 만인의 참수: 주변 적을 차례로 벤다. 처치할 때마다 한 번 더(한 번에 max_strikes까지).
static func behead(def: Dictionary, origin: Vector3, dmg: int, reach: float, parent: Node, caster: Node3D) -> int:
	var tree := parent.get_tree()
	if RangedSkills3D.enemies_in_range(tree, origin, float(def.radius)).is_empty():
		return 0
	var state := {"left": int(def.strikes), "done": 0}
	var d := maxi(1, roundi(dmg * float(def.power)))
	var step := func(self_ref: Callable) -> void:
		if not is_instance_valid(caster) or state.left <= 0 or state.done >= int(def.max_strikes):
			return
		var near := RangedSkills3D.enemies_in_range(tree, caster.global_position, float(def.radius))
		if near.is_empty():
			return
		var e: Node3D = near[state.done % near.size()]
		state.left -= 1
		state.done += 1
		ElementSkills3D._fx("kardin_behead", ImmortalKnight3D.body_center(e, 3.0), parent, 1, e.global_position - caster.global_position)
		caster.attack_performed.emit(e)
		if strike(caster, e, d):
			state.left += 1   # 처치하면 한 번 더
		tree.create_timer(float(def.gap)).timeout.connect(func(): self_ref.call(self_ref))
	step.call(step)
	return 1
