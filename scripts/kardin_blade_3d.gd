extends RefCounted
class_name KardinBlade3D

## 카르딘(kardin_blade, 가칭) "흑철의 검귀"(2026-12-06 사용자 컨셉, 수치 초안). 죽일수록 공격이 끊이지 않는 근접 폭딜.
## 칸: 살육 본능(패시브) · 흑철참 · 처형 · 검귀의 잔상(패시브) · 만인의 참수. 정의는 ElementSkills3D.SKILLS c_*.
## 처치 판정: 때리기 전 살아 있고 때린 뒤 죽었으면 카르딘의 처치(on_kill).

const FX := preload("res://scripts/vfx/skill_playback.gd")
const LEG := preload("res://scripts/vfx/skill_pro_legend.gd")   # 6묶음 새 그림(PRO.legacy면 안 씀)
const LOOK := "kardin_blade"
const BONUS_META := "kd_next_bonus"     # 살육 본능: 다음 평타 강화
const BOSS_TIERS := ["boss", "elite"]   # 처형은 이 적을 즉사시키지 않고 추가 피해


## 준비 자세에서 바라볼 적만 고른다. 타격 대상은 각 기술이 판정 순간 다시 찾는다.
static func visual_target(actor: MercenaryActor3D, lead: float) -> Node3D:
	var m := actor.merc_data
	if m == null:
		return null
	var slots := ElementSkills3D.unlocked(m)
	slots.reverse()
	for s in slots:
		if float(actor._skill_cds.get(s.id, 0.0)) > lead or s.id not in ["c_behead", "c_execute", "c_wave"]:
			continue
		var distance := float(s.def.get("radius", s.def.get("length", s.def.get("reach", 0.0))))
		if s.id == "c_execute":
			distance = maxf(distance, actor._attack_range())
		var near := RangedSkills3D.enemies_in_range(actor.get_tree(), actor.global_position, distance).filter(ElementSkills3D._ground_contact)
		if near.is_empty():
			continue
		var pick: Node3D = near[0]
		if s.id == "c_execute":
			for e in near:
				if float(e.current_hp) / maxi(e.max_hp, 1) < float(pick.get("current_hp")) / maxi(pick.get("max_hp"), 1):
					pick = e
		return pick
	return null


static func is_kardin(actor: Node) -> bool:
	if not is_instance_valid(actor):
		return false
	var m = actor.get("merc_data")
	return m != null and MercSprite3D.look_for(m.id) == LOOK


static func _has(actor: Node, id: String) -> bool:
	return is_kardin(actor) and ElementSkills3D.has_unlocked(actor.merc_data, id)


## 때리고 처치면 true(살육 본능 발동).
static func strike(caster: Node3D, e: Node, dmg: int, action := {}) -> bool:
	if not ElementSkills3D._ground_contact(e) or not e.get("alive") or not e.has_method("take_damage"):
		return false
	Runes3D.Combat.direct(action, e, dmg)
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
	FX.Contact.burst(caster.get_parent(), ImmortalKnight3D.body_center(caster), "iron", 0.94, 0.0, 1.3)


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
	if not is_instance_valid(target) or not _has(caster, "c_afterimage"):
		return
	var def: Dictionary = ElementSkills3D.SKILLS["c_afterimage"]
	var damage := maxi(1, roundi(dmg * float(def.power)))
	caster.get_tree().create_timer(float(def.delay), false).timeout.connect(
		_afterimage.bind(weakref(caster), weakref(target), damage))


static func _afterimage(caster_ref: WeakRef, target_ref: WeakRef, damage: int) -> void:
	var caster: Node3D = caster_ref.get_ref()
	var target: Node3D = target_ref.get_ref()
	if not caster or not target or not target.get("alive") or not target.is_inside_tree():
		return
	FX.Blade.cut(target.get_parent(), FX.Contact.impact(target), "iron", 0.54, 0.86)
	strike(caster, target, damage)


## 흑철참: 가장 가까운 적 쪽으로 검기를 날려 직선 위 적을 모두 관통.
static func wave(def: Dictionary, origin: Vector3, dmg: int, reach: float, parent: Node, caster: Node3D) -> int:
	var tree := parent.get_tree()
	var near := RangedSkills3D.enemies_in_range(tree, origin, float(def.length)).filter(ElementSkills3D._ground_contact)
	if near.is_empty():
		return 0
	var first: Node3D = near[0]
	if caster is MercenaryActor3D and caster._model3d != null:
		caster._model3d.face_contact(first.global_position)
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
	# 몸통을 관통하는 검기가 빌보드와 같은 깊이에 놓이면 칼날이 번갈아 사라진다.
	var cb := FX.Geo.view(parent)
	var from := origin + cb.y * 3.2 + cb.z * 1.48
	var flight := length / float(def.speed)
	FX.Blade.trace(caster, 0.48)
	if ElementSkills3D.PRO.legacy:
		FX.Projectile.fly(parent, from, from + dir * length, flight, "iron", float(def.width) / 1.8)
	else:
		LEG.wave(parent, origin + Vector3.UP * 1.6, dir, length, float(def.width), flight)
	var d := maxi(1, roundi(dmg * float(def.power)))
	var action: Dictionary = def.get("rune_action", Runes3D.Combat.action(caster))
	for e in hits:   # 검기가 지나가는 때에 맞춰 벤다
		var t := clampf(Vector2(e.global_position.x - origin.x, e.global_position.z - origin.z).length() / float(def.speed), 0.02, flight)
		tree.create_timer(t, false).timeout.connect(_wave_hit.bind(weakref(caster) if caster else null, weakref(e), d, action))
	return hits.size()


static func _wave_hit(caster_ref: WeakRef, enemy_ref: WeakRef, damage: int, action: Dictionary) -> void:
	var enemy: Node3D = enemy_ref.get_ref()
	if not ElementSkills3D._ground_contact(enemy) or not enemy.is_inside_tree() or not enemy.get("alive"):
		return
	if ElementSkills3D.PRO.legacy:
		FX.Contact.burst(enemy.get_parent(), FX.Contact.impact(enemy), "iron", 0.73)
	else:
		LEG.cut_hit(enemy.get_parent(), enemy.global_position, FX.Contact.impact(enemy))
	if caster_ref == null or caster_ref.get_ref() != null:
		strike(caster_ref.get_ref() if caster_ref else null, enemy, damage, action)


## 처형: 사거리 안 체력 비율이 가장 낮은 적. 일반 적이 문턱 아래면 즉사, 보스·정예는 추가 피해.
static func execute(def: Dictionary, origin: Vector3, dmg: int, reach: float, parent: Node, caster: Node3D) -> int:
	var near := RangedSkills3D.enemies_in_range(parent.get_tree(), origin, maxf(reach, float(def.reach))).filter(ElementSkills3D._ground_contact)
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
	FX.Blade.trace(caster, 0.5)
	if caster is MercenaryActor3D and caster._model3d != null:
		caster._model3d.face_contact(best.global_position)
	var point := FX.Contact.impact(best)
	if ElementSkills3D.PRO.legacy:
		FX.Blade.cut(parent, point, "iron", -1.12, 1.56)
		FX.Blade.cut(parent, point, "iron", 0.11, 1.08, 0.05)
		FX.Contact.burst(parent, point, "iron", 1.18, 0.0, -1.13)
	else:
		LEG.execute(parent, best.global_position, point, not big and best_ratio <= float(def.threshold))
	if not big and best_ratio <= float(def.threshold):
		strike(caster, best, int(best.current_hp) + 1, Runes3D.Combat.action(caster))   # 즉사
	else:
		strike(caster, best, maxi(1, roundi(dmg * float(def.power) * (float(def.boss_bonus) if big else 1.0))), Runes3D.Combat.action(caster))
	return 1


## 만인의 참수: 주변 적을 차례로 벤다. 처치할 때마다 한 번 더(한 번에 max_strikes까지).
static func behead(def: Dictionary, origin: Vector3, dmg: int, reach: float, parent: Node, caster: Node3D) -> int:
	var tree := parent.get_tree()
	if not RangedSkills3D.enemies_in_range(tree, origin, float(def.radius)).any(ElementSkills3D._ground_contact):
		return 0
	var state := {"action": Runes3D.Combat.action(caster), "left": int(def.strikes), "done": 0}
	var d := maxi(1, roundi(dmg * float(def.power)))
	_behead_step(weakref(caster), weakref(parent), state, def, d)
	return 1


static func _behead_step(caster_ref: WeakRef, parent_ref: WeakRef, state: Dictionary, def: Dictionary, dmg: int) -> void:
	var caster: Node3D = caster_ref.get_ref()
	var parent: Node = parent_ref.get_ref()
	if not caster or not parent or not parent.is_inside_tree() or state.left <= 0 or state.done >= int(def.max_strikes):
		return
	var tree := parent.get_tree()
	var near := RangedSkills3D.enemies_in_range(tree, caster.global_position, float(def.radius)).filter(ElementSkills3D._ground_contact)
	if near.is_empty():
		return
	var e: Node3D = near[state.done % near.size()]
	state.left -= 1
	state.done += 1
	var point := FX.Contact.impact(e, 3.3)
	FX.Blade.trace(caster, 0.23)
	if ElementSkills3D.PRO.legacy:
		FX.Blade.cut(parent, point, "iron", 0.32 if state.done % 2 else -0.63, 1.22)
		FX.Contact.burst(parent, point, "iron", 0.79)
	else:
		LEG.behead_hit(parent, e.global_position, FX.Contact.impact(e), int(state.done))
	caster.attack_performed.emit(e)
	var model := (caster as MercenaryActor3D)._model3d if caster is MercenaryActor3D else null
	if model != null:
		model.show_chain_hit(e.global_position, int(state.done))
	if strike(caster, e, dmg, state.action):
		state.left += 1   # 처치하면 한 번 더
	if state.left > 0 and state.done < int(def.max_strikes):
		if model != null:
			var alive := near.filter(func(n): return is_instance_valid(n) and n.get("alive") == true)
			if not alive.is_empty():
				model.link_next_strike(float(def.gap), alive[int(state.done) % alive.size()].global_position)
		tree.create_timer(float(def.gap), false).timeout.connect(_behead_step.bind(caster_ref, parent_ref, state, def, dmg))
