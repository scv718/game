class_name Arsenal3D
extends RefCounted

## 란(마총술사)의 황금 무기고 규칙(2026-12-04 사용자 확정 스킬 5칸, 노트 02).
## - 황금 무기고(칸 1 패시브): 평타 대신 떠 있는 총들이 각자 적을 쏜다. 열린 칸 수 + 1 = 총 수(2~6정).
## - 사형선고 · 황금 탄막 · 황금의 심판(액티브): 같은 무기고를 다른 형태로 쓴다.
## - 절대 사수구역(칸 4 패시브): 무기고가 아군 가까이 온 적부터 노리고, 맞은 적 감속, 사격 주기 짧게.
## 그림은 ArcaneVolley3D.

const FX := preload("res://scripts/vfx/skill_playback.gd")
const LEG := preload("res://scripts/vfx/skill_pro_legend.gd")   # 6묶음 새 그림(PRO.legacy면 안 씀)
const MARK_META := "arcane_mark_until"
const MARK_BONUS_META := "arcane_mark_bonus"


static func guns(merc: MercenaryData) -> int:
	if not ElementSkills3D.has_unlocked(merc, "r_arsenal"):
		return 0
	return mini(6, 1 + ElementSkills3D.unlocked(merc).size())


## 평소 무기고 그림을 총 수에 맞춰 유지한다(액터가 매 프레임 부른다). 무기고가 없으면 아무것도 안 한다.
static func keep_idle(actor: Node3D, merc: MercenaryData) -> void:
	if merc == null or not ElementSkills3D.LOOK_SKILLS.has(MercSprite3D.look_for(merc.id)):
		return
	# 총 수는 레벨이 오를 때만 바뀐다. 처음 뒤로는 0.25초마다 다시 센다(매 틱 스킬 칸을 새로 짜던 것, 2026-12-25).
	var recount := (Engine.get_physics_frames() + actor.get_instance_id()) % 15 == 0 or not actor.has_meta("arsenal_guns")
	if recount:
		actor.set_meta("arsenal_guns", guns(merc))
	var n := int(actor.get_meta("arsenal_guns"))
	var cur: Node3D = idle_of(actor)
	if cur != null and int(cur.get_meta("count", 0)) == n:
		var cam := actor.get_viewport().get_camera_3d()
		if cam != null:
			ArcaneVolley3D.orient(cur, ArcaneVolley3D._facing_of(actor), cam.global_basis, 0.2)   # 돌 때 부드럽게
		return
	if cur != null:
		cur.queue_free()
	if n <= 0 or not actor.is_inside_tree() or actor.get_parent() == null:
		if actor.has_meta("arsenal_idle"):
			actor.remove_meta("arsenal_idle")
		return
	var node := ArcaneVolley3D.idle(actor, n)
	node.set_meta("count", n)
	actor.set_meta("arsenal_idle", node)


## 시전자의 평소 무기고 노드(없으면 null). get_meta(키, null)은 null을 기본값으로 안 쳐서 has_meta로 본다.
static func idle_of(actor: Node) -> Node3D:
	if not is_instance_valid(actor) or not actor.has_meta("arsenal_idle"):
		return null
	var n = actor.get_meta("arsenal_idle")
	return n if is_instance_valid(n) else null


## 액티브 스킬이 총을 쓰는 중인가.
static func busy(caster: Node) -> bool:
	return is_instance_valid(caster) and caster.has_meta("volley_until") and Time.get_ticks_msec() < int(caster.get_meta("volley_until"))


## seconds 동안 무기고를 쓰는 중으로 둔다(이미 더 길게 잡혀 있으면 그대로).
static func hold(caster: Node, seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	caster.set_meta("volley_until", maxi(until, int(caster.get_meta("volley_until", 0))))


## 평타 대신 무기고 사격. 쏘면 true(스킬이 총을 쓰는 중이면 쉬면서 true, 쏠 적이 없거나 무기고가 없으면 false).
static func fire(merc: MercenaryData, origin: Vector3, base_damage: int, reach: float, parent: Node, caster: Node3D, action := {}) -> bool:
	if action.is_empty():
		action = Runes3D.Combat.action(caster, false)
	var n := guns(merc)
	if n <= 0:
		return false
	if busy(caster):
		return true
	var near := RangedSkills3D.enemies_in_range(parent.get_tree(), origin, reach)
	if near.is_empty():
		return false
	var zone := ElementSkills3D.has_unlocked(merc, "r_zone")
	if zone:
		near = _by_threat(near, parent.get_tree())
	var targets: Array = []
	for i in n:
		targets.append(near[i % near.size()])
	var def: Dictionary = ElementSkills3D.SKILLS.r_arsenal
	var dmg := maxi(1, roundi(base_damage * float(def.power) * ElementSkills3D.passive_mod(merc, "power")))
	var slow: Array = ElementSkills3D.SKILLS.r_zone.slow if zone else []
	var idle_node := idle_of(caster)
	if idle_node != null and idle_node.get_children().any(func(c): return c.visible and c.name != "Circle"):   # 평소 총(투명)이 나타나 쏜다
		ArcaneVolley3D.shoot_idle(idle_node, targets, parent, func(e, _i): _hit(e, dmg, slow, action))
	else:
		ArcaneVolley3D.play(origin, targets, parent, func(e, _i): _hit(e, dmg, slow, action), null, {"circle": 0.0, "gap": 0.05, "flash": 0.25})
	return true


## 무기고 사격 주기 배수(절대 사수구역이면 짧게).
static func rate(merc: MercenaryData) -> float:
	return ElementSkills3D.passive_mod(merc, "arsenal_rate")


## 액티브 한 번. 맞힌 적 수(0이면 안 쓴 것).
static func cast(def: Dictionary, merc: MercenaryData, origin: Vector3, dmg: int, reach: float, parent: Node, caster: Node3D) -> int:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or busy(caster):
		return 0
	var tree := parent.get_tree()
	var near := RangedSkills3D.enemies_in_range(tree, origin, reach)
	if near.is_empty():
		return 0
	var action: Dictionary = def.get("rune_action", Runes3D.Combat.action(caster))
	var n := maxi(2, guns(merc))   # 무기고가 아직 없어도(탑 위 등) 최소 2정
	var per := maxi(1, roundi(dmg * float(def.get("power", 1.0))))
	match str(def.get("kind", "")):
		"sentence":
			# 가장 강한(체력이 가장 많은) 적에게 표식, 모든 총이 집중 사격
			var mark: Node3D = near[0]
			for e in near:
				if int(e.get("current_hp")) > int(mark.get("current_hp")):
					mark = e
			var until := Time.get_ticks_msec() + int(float(def.mark[1]) * 1000.0)
			mark.set_meta(MARK_META, until)
			mark.set_meta(MARK_BONUS_META, float(def.mark[0]))
			if not ElementSkills3D.PRO.legacy:
				LEG.sentence_mark(parent, mark, float(def.mark[1]))
			var t: Array = []
			for i in n:
				t.append(mark)
			ArcaneVolley3D.play(origin, t, parent, func(e, _i):
				if not ElementSkills3D.PRO.legacy and is_instance_valid(e):
					LEG.mark_hit(e.get_parent(), e.global_position, FX.Contact.impact(e))
				_hit(e, per, [], action), caster, {"gap": 0.06})
			return 1
		"barrage":
			# 머리 위 일렬, 차례로 관통탄: 총마다 첫 적 방향 직선 위 적 모두를 맞힌다
			var first: Node3D = near[0]
			var d2 := Vector2(first.global_position.x - origin.x, first.global_position.z - origin.z).normalized()
			var line: Array = []
			for e in near:
				var rel := Vector2(e.global_position.x - origin.x, e.global_position.z - origin.z)
				if rel.dot(d2) > 0.0 and absf(rel.cross(d2)) <= float(def.get("width", 1.6)):
					line.append(e)
				if line.size() >= int(def.get("count", 8)):
					break
			if line.is_empty():
				return 0
			var t: Array = []
			for i in n:
				t.append(line[mini(i, line.size() - 1)])
			var far: float = Vector2(line[-1].global_position.x - origin.x, line[-1].global_position.z - origin.z).length() + 2.0
			ArcaneVolley3D.play(origin, t, parent, func(_e, _i):
				if not ElementSkills3D.PRO.legacy and is_instance_valid(parent):
					LEG.pierce(parent, origin + Vector3.UP * 2.6, Vector3(d2.x, 0.0, d2.y), far)
				for e in line:
					if is_instance_valid(e) and e.get("alive"):
						if not ElementSkills3D.PRO.legacy:
							LEG.pierce_hit(e.get_parent(), FX.Contact.impact(e))
						_hit(e, per, [], action), caster, {"layout": "line", "gap": 0.12})
			return line.size()
		"judgment":
			# 큰 마법진, 총마다 폭발탄(차례로), 끝나면 모든 총이 동시에 일제 사격
			var t: Array = []
			for i in n:
				t.append(near[i % near.size()])
			var radius := float(def.get("radius", 2.5))
			var first_end := ArcaneVolley3D.play(origin, t, parent, func(e, _i): _explode(e.global_position, per, radius, e.get_parent(), action), caster, {"circle": 1.8, "gap": 0.18, "flash": 0.6})
			if is_instance_valid(caster):
				hold(caster, first_end + 2.5)   # 두 번째(일제 사격)까지 다른 스킬이 끼지 않게
			var caster_ref: WeakRef = weakref(caster) if caster != null else null
			tree.create_timer(first_end + 0.1, false).timeout.connect(_judgment_followup.bind(weakref(parent), caster_ref, origin, reach, n, per, action))
			return t.size()
	return 0


static func _judgment_followup(parent_ref: WeakRef, caster_ref: WeakRef, origin: Vector3, reach: float, n: int, per: int, action: Dictionary) -> void:
	var parent: Node = parent_ref.get_ref()
	if parent == null or not parent.is_inside_tree() or parent.is_queued_for_deletion():
		return
	var caster: Node3D
	if caster_ref != null:
		caster = caster_ref.get_ref()
		if caster == null or not caster.is_inside_tree() or caster.is_queued_for_deletion() or caster.get("alive") == false:
			return
		origin = caster.global_position
	var now := RangedSkills3D.enemies_in_range(parent.get_tree(), origin, reach)
	if now.is_empty():
		return
	var targets: Array = []
	for i in n:
		targets.append(now[i % now.size()])
	ArcaneVolley3D.play(origin, targets, parent, func(e, _i):
		if not ElementSkills3D.PRO.legacy and is_instance_valid(e):
			LEG.pierce_hit(e.get_parent(), FX.Contact.impact(e))   # 최종 검토: 일제 사격도 맞는 순간이 보이게
		_hit(e, per, [], action), caster, {"circle": 1.8, "gap": 0.0, "flash": 0.5})


## 무기고 탄 한 발: 표식 받은 적은 더 아프다. slow = [배율, 초].
static func _hit(e: Node, dmg: int, slow: Array, action := {}) -> void:
	if not is_instance_valid(e) or not e.get("alive") or not e.has_method("take_damage"):
		return
	var bonus := 1.0
	if e.has_meta(MARK_META) and Time.get_ticks_msec() < int(e.get_meta(MARK_META)):
		bonus = float(e.get_meta(MARK_BONUS_META, 1.0))
	Runes3D.Combat.direct(action, e, maxi(1, roundi(dmg * bonus)))
	if not slow.is_empty():
		RangedSkills3D._slow(e, float(slow[0]), float(slow[1]))
		if not ElementSkills3D.PRO.legacy:
			LEG.zone_mark(e)   # 8묶음: 절대 사수구역 표식


static func _explode(at: Vector3, dmg: int, radius: float, parent: Node, action: Dictionary) -> void:
	if not is_instance_valid(parent):
		return
	if ElementSkills3D.PRO.legacy:
		FX.Contact.burst(parent, at + FX.Geo.view(parent).y * 1.2, "sun", clampf(radius * 0.54, 0.75, 1.6))
	else:
		LEG.judgment_blast(parent, at, radius)
	for e in EnemyGrid3D.near(parent.get_tree(), at, radius):
		_hit(e, dmg, [], action)


## 절대 사수구역: 가장 가까운 아군(정예)과의 거리가 짧은 적부터.
static func _by_threat(enemies: Array, tree: SceneTree) -> Array:
	var allies := tree.get_nodes_in_group("mercenaries_3d").filter(func(m): return is_instance_valid(m) and m.get("alive") != false)
	if allies.is_empty():
		return enemies
	var score := func(e: Node3D) -> float:
		var best := INF
		for m in allies:
			best = minf(best, WorldCoords3D.distance_xz(e.global_position, m.global_position))
		return best
	var out := enemies.duplicate()
	out.sort_custom(func(a, b): return score.call(a) < score.call(b))
	return out
