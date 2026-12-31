extends RefCounted

## 레전더리 후보 네 명(하르나·네브·오르빈·녹시아)의 새 고유 기술 16개. 하르나와 오르빈은 레벨 해금, 네브와 녹시아는 단계 성장이다.
## 다섯째 칸(철기 군령·그림자 미끼·삼중 화살막·월식 봉합)은 원래 파일이 그대로 맡고, 여기서는 성공 직후의 연계만 붙인다.
const FX := preload("res://scripts/vfx/skill_legendary.gd")
const MELEE := preload("res://scripts/melee_contact_3d.gd")
const ORDER := preload("res://scripts/iron_standard_3d.gd")
const FRACTURE := preload("res://scripts/weakness_fracture_3d.gd")
const DECOY := preload("res://scripts/shadow_decoy_3d.gd")
const ROUTES := preload("res://scripts/eclipse_approach_3d.gd")
const PLAN := preload("res://scripts/volley_cordon_plan_3d.gd")
const FIELDS := preload("res://scripts/legendary_fields_3d.gd")
const PREFIX := "legend_"
const CLASS := MercenaryData.MercClass
const TURNED := &"legend_turned"
const SURVEYED := &"legend_surveyed"
const CALLS := &"legend_calls"
const PREY := &"legend_prey"
const WOUND := &"legend_wound"
const HEADING := 0.7071068


## 열린 칸의 정의. 시험 인스턴스가 바꾸는 _ground_skill_slots를 같이 쓴다. 없으면 빈 사전.
static func owned(actor: Variant, id: String) -> Dictionary:
	if is_instance_valid(actor) and actor is WatchTower3D:
		var elite: MercenaryData = actor.get_elite()
		if elite == null or not elite.alive:
			return {}
		for slot in ElementSkills3D.unlocked(elite):
			if slot.id == id:
				return slot.def
	elif is_instance_valid(actor) and actor is MercenaryActor3D and actor.merc_data != null:
		for slot in actor._ground_skill_slots():
			if slot.id == id:
				return slot.def
	return {}


static func cast(def: Dictionary, caster: Node3D, foe: Node3D, power: int, reach: float) -> int:
	if caster is WatchTower3D and caster.is_inside_tree() and caster.is_active():
		var elite: MercenaryData = caster.get_elite()
		if elite == null or not elite.alive or elite.merc_class != CLASS.ARCHER:
			return 0
		match def.kind:
			"legend_orbin_heel": return _heel(def, caster, power, reach)
			"legend_orbin_guide": return _guide(def, caster, power, reach)
		return 0
	if not caster is MercenaryActor3D or not caster.is_inside_tree() or not caster.alive or caster.merc_data == null:
		return 0
	var actor := caster as MercenaryActor3D
	var role: int = {"harna": CLASS.WARRIOR, "neb": CLASS.ROGUE, "orbin": CLASS.ARCHER, "noxia": CLASS.MAGE}[def.kind.split("_")[1]]
	if actor.merc_data.merc_class != role:
		return 0
	match def.kind:
		"legend_harna_lead": return _lead(def, actor, foe, power)
		"legend_harna_beat": return _beat(def, actor, foe, power)
		"legend_neb_cross": return _cross(def, actor, foe, power)
		"legend_neb_ankle": return _ankle(def, actor, power)
		"legend_orbin_heel": return _heel(def, actor, power, reach)
		"legend_orbin_guide": return _guide(def, actor, power, reach)
		"legend_noxia_tack": return _tack(def, actor, power, reach)
		"legend_noxia_knot": return _knot(def, actor, power, reach)
	return 0


## 기존 다섯째 칸이 성공한 바로 다음에 부른다.
static func after_cast(caster: Node3D, id: String) -> void:
	if id == "axe_iron_standard":
		var allies: Array[MercenaryActor3D] = []
		for ally in caster.get_tree().get_nodes_in_group(&"mercenaries_3d"):
			var order := ally.get_node_or_null(ORDER.ORDER) as ORDER
			if order != null and order._born == Engine.get_physics_frames():
				allies.append(ally)
		_call_out(caster, allies)
	elif id == "dagger_legend_decoy":
		for foe in caster.get_tree().get_nodes_in_group(&"enemies_3d"):
			var decoy := foe.get("_shadow_decoy") as DECOY
			if decoy != null and decoy._caster == caster:
				_turn_back(caster, foe)


## 평타와 새 기술의 상시 피해 배수. 기존 기술의 수치는 건드리지 않는다.
static func might(actor: MercenaryActor3D, foe: Variant) -> float:
	var def: Dictionary
	match actor.merc_data.merc_class if actor.merc_data != null else -1:
		CLASS.WARRIOR:
			def = owned(actor, "axe_legend_ranks")
			return 1.0 if def.is_empty() else 1.0 + float(def.bonus) * mini(def.limit, comrades(actor, def.radius).size())
		CLASS.ROGUE:
			def = owned(actor, "dagger_legend_footfall")
			if def.is_empty() or not _hunts_back(foe):
				return 1.0
			if def.has("hunt") and not foe.has_meta(PREY):
				foe.set_meta(PREY, true)
				foe.died.connect(_prey_down.bind(actor.get_instance_id()), CONNECT_ONE_SHOT)
			return 1.0 + float(def.bonus)
		CLASS.ARCHER:
			return _bow_gain(actor, foe)
	return 1.0


static func _hit(actor: Node3D, foe: Node, amount: float, def: Dictionary) -> void:
	Runes3D.Combat.direct(def.get("rune_action", {}), foe, maxi(1, roundi(amount)), null, Callable(), actor)


static func _clock(node: Node, seconds: float) -> SceneTreeTimer:
	return node.get_tree().create_timer(seconds, false, true)


static func marked(foe: Node, key: StringName) -> bool:
	return foe.has_meta(key) and (foe.get_meta(key) as SceneTreeTimer).time_left > 0.0


# --- 하르나 ---

static func comrades(actor: MercenaryActor3D, radius: float) -> Array[MercenaryActor3D]:
	var result: Array[MercenaryActor3D] = []
	for ally in actor.get_tree().get_nodes_in_group(&"mercenaries_3d"):
		if ally != actor and ORDER._able(ally) and MELEE.ground_enemy(ally._target) and FRACTURE._engaged(ally) \
				and WorldCoords3D.distance_xz(actor.global_position, ally.global_position) <= radius:
			result.append(ally)
	return result


static func _strikes(actor: MercenaryActor3D, foe: Node3D) -> bool:
	return MELEE.melee(actor) and MELEE.ground_enemy(foe) and MELEE.in_reach(actor, foe, true)


static func _lead(def: Dictionary, actor: MercenaryActor3D, foe: Node3D, power: int) -> int:
	if not _strikes(actor, foe):
		return 0
	var joined := comrades(actor, INF).any(func(a): return a._target == foe and MELEE.in_reach(a, foe, true))
	FX.lead(actor, foe, joined)
	_hit(actor, foe, power * float(def.joint if joined else def.power) * might(actor, foe), def)
	if joined and foe.alive:
		ElementSkills3D.stun(foe, def.stun)
	return 1


static func _beat(def: Dictionary, actor: MercenaryActor3D, foe: Node3D, power: int) -> int:
	if not _strikes(actor, foe):
		return 0
	# 남은 대기가 짧은 동료는 이미 무기를 들고 있다. 준비 동작을 건너뛰게 하지 않는다.
	var waiting := comrades(actor, def.radius).filter(func(a): return a._attack_cd >= float(def.advance) + float(def.floor))
	if waiting.is_empty():
		return 0
	waiting.sort_custom(func(a, b): return a._attack_cd > b._attack_cd)
	waiting = waiting.slice(0, int(def.limit))
	for ally in waiting:
		ally._attack_cd -= float(def.advance)
	FX.beat(actor, waiting)
	_call_out(actor, waiting)
	_hit(actor, foe, power * float(def.power) * might(actor, foe), def)
	return waiting.size()


## 신호를 받은 동료의 다음 공격을 한 번만 듣는다. 다시 신호를 받으면 시간만 새로 잡는다.
static func _call_out(actor: Node3D, allies: Array) -> void:
	var def := owned(actor, "axe_legend_reply")
	if def.is_empty():
		return
	if not actor.has_meta(CALLS):
		actor.set_meta(CALLS, {})
	var calls: Dictionary = actor.get_meta(CALLS)
	for ally: MercenaryActor3D in allies:
		var id := ally.get_instance_id()
		if not calls.has(id):
			ally.attack_performed.connect(_answer.bind(actor.get_instance_id(), id, def), CONNECT_ONE_SHOT)
		calls[id] = _clock(actor, def.window)


static func _answer(_foe: Variant, leader_id: int, ally_id: int, def: Dictionary) -> void:
	var leader := instance_from_id(leader_id) as MercenaryActor3D
	if not is_instance_valid(leader) or not leader.is_inside_tree() or not leader.alive:
		return
	var calls: Dictionary = leader.get_meta(CALLS)
	var timer: SceneTreeTimer = calls.get(ally_id)
	calls.erase(ally_id)
	if timer == null or timer.time_left <= 0.0:
		return
	var left := float(leader._skill_cds.get("axe_legend_lead", 0.0))
	if left > 0.0:
		leader._skill_cds["axe_legend_lead"] = maxf(0.0, left - float(def.refund))
		FX.answer(instance_from_id(ally_id), leader)


# --- 네브 ---

static func _hunts_back(foe: Variant) -> bool:
	if not is_instance_valid(foe) or not foe is EnemyActor3D or foe.state != EnemyActor3D.EnemyState.ATTACK or foe._target_invalid():
		return false
	var data := foe._target.get("merc_data") as MercenaryData
	return data != null and data.is_ranged()


## 앞쪽 칼로 끝냈을 때는 시전이 끝난 뒤에 대기가 새로 잡히므로 한 박자 늦게 지운다.
static func _prey_down(_foe: Node, actor_id: int) -> void:
	_rearm.call_deferred(actor_id)


static func _rearm(actor_id: int) -> void:
	var actor := instance_from_id(actor_id) as MercenaryActor3D
	if is_instance_valid(actor):
		actor._skill_cds["dagger_legend_cross"] = 0.0


## 3단계: 등을 보인 동안 받은 피해를 조금 더 준다. 덧붙인 피해는 다시 부르지 않는다.
static func _deepen(amount: int, foe_id: int, share: float) -> void:
	var foe := instance_from_id(foe_id) as EnemyActor3D
	if foe.get_meta(WOUND) or foe.current_hp <= 0 or not marked(foe, TURNED):
		return
	foe.set_meta(WOUND, true)
	foe.take_rune_damage(maxi(1, roundi(amount * share)))
	foe.set_meta(WOUND, false)


static func _turn_back(actor: Node3D, foe: EnemyActor3D) -> void:
	var def := owned(actor, "dagger_legend_turned")
	if not def.is_empty():
		if def.has("wound") and not foe.has_meta(WOUND):
			foe.set_meta(WOUND, false)
			foe.hit_taken.connect(_deepen.bind(foe.get_instance_id(), def.wound))
		foe.set_meta(TURNED, _clock(foe, def.window))
		FX.badge(foe, TURNED, def.window)


static func _cross(def: Dictionary, actor: MercenaryActor3D, foe: Node3D, power: int) -> int:
	if not MELEE.melee(actor):
		return 0
	var turned := owned(actor, "dagger_legend_turned")
	if not turned.is_empty():
		for other in EnemyGrid3D.near(actor.get_tree(), actor.global_position, actor._attack_range()):
			if marked(other, TURNED) and _strikes(actor, other):
				foe = other
				break
	if not _strikes(actor, foe):
		return 0
	var exposed := not turned.is_empty() and marked(foe, TURNED)
	var back := float(def.back if exposed or foe._target != actor else def.power_back)
	if exposed:
		back *= 1.0 + float(turned.bonus)
		if not turned.has("wound"):
			foe.remove_meta(TURNED)
	var scale := power * might(actor, foe)
	FX.cross(actor, foe, def.echo)
	_clock(actor, def.echo).timeout.connect(_cross_back.bind(actor.get_instance_id(), foe.get_instance_id(), scale * back, def))
	_hit(actor, foe, scale * float(def.power), def)
	return 1


static func _cross_back(actor_id: int, foe_id: int, amount: float, def: Dictionary) -> void:
	var actor := instance_from_id(actor_id) as MercenaryActor3D
	var foe := instance_from_id(foe_id) as EnemyActor3D
	if not is_instance_valid(actor) or not actor.is_inside_tree() or not actor.alive or not MELEE.ground_enemy(foe):
		return
	var others := EnemyGrid3D.near(actor.get_tree(), foe.global_position, float(def.get("leap", 0.0))).filter(func(e): return e != foe and MELEE.ground_enemy(e))
	var at := foe.global_position
	FX.cross_back(actor, foe)
	_hit(actor, foe, amount, def)
	if def.has("leap") and not others.is_empty():
		others.sort_custom(func(a, b): return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
		FX.cross_back(actor, others[0])
		_hit(actor, others[0], amount, def)


static func _ankle(def: Dictionary, actor: MercenaryActor3D, power: int) -> int:
	if not MELEE.melee(actor):
		return 0
	var foes := EnemyGrid3D.near(actor.get_tree(), actor.global_position, def.radius).filter(func(e):
		return e is EnemyActor3D and e.decoy_pursuit_target() != null and MELEE.open_path(actor, e))
	foes.sort_custom(func(a, b): return DECOY._time_to_hit(a) < DECOY._time_to_hit(b))
	foes = foes.slice(0, int(def.get("count", 1)))
	for foe in foes:
		FX.ankle(actor, foe, def.travel)
		_clock(actor, def.travel).timeout.connect(_bind_ankle.bind(actor.get_instance_id(), foe.get_instance_id(), power, def))
	return foes.size()


static func _bind_ankle(actor_id: int, foe_id: int, power: int, def: Dictionary) -> void:
	var actor := instance_from_id(actor_id) as MercenaryActor3D
	var foe := instance_from_id(foe_id) as EnemyActor3D
	if not is_instance_valid(actor) or not actor.is_inside_tree() or not actor.alive or not MELEE.ground_enemy(foe):
		return
	foe.set_eclipse_rate(actor_id, 0.0)
	_clock(foe, def.bind).timeout.connect(_free_ankle.bind(actor_id, foe_id))
	FX.bite(foe, def.bind)
	_turn_back(actor, foe)
	_hit(actor, foe, power * float(def.power) * might(actor, foe), def)


static func _free_ankle(source: int, foe_id: int) -> void:
	var foe := instance_from_id(foe_id) as EnemyActor3D
	if is_instance_valid(foe):
		foe.set_eclipse_rate(source, 1.0)


# --- 오르빈 ---

static func _post(actor: Node3D) -> Vector3:
	return actor.global_position if actor is WatchTower3D else actor.defense_point


static func _bow_gain(actor: Node3D, foe: Variant) -> float:
	var def := owned(actor, "bow_legend_read")
	return 1.0 + float(def.bonus) if not def.is_empty() and approaching(actor, foe) else 1.0


static func approaching(actor: Node3D, foe: Variant) -> bool:
	if not is_instance_valid(foe) or not foe is EnemyActor3D or not foe.alive:
		return false
	var pace: Vector3 = foe.velocity.slide(Vector3.UP)
	var goal: Vector3 = (_post(actor) - foe.global_position).slide(Vector3.UP)
	return pace.length_squared() > 0.01 and pace.normalized().dot(goal.normalized()) >= HEADING


## 방어 지점에 가까운 순서. 성벽 위에서도 땅의 적만 겨눈다.
static func _on_road(actor: Node3D, reach: float) -> Array:
	var origin: Vector3 = actor.top_position() if actor is WatchTower3D else actor.global_position
	var near := RangedSkills3D.enemies_in_range(actor.get_tree(), origin, reach)
	if near.is_empty():
		return []
	# 높은 자리에서 내려다볼 때 발밑의 탑이나 성벽 구간만 제외한다. 닫힌 문과 다른 시설은 여전히 시야를 막는다.
	var exclude: Array[RID] = []
	if actor is WatchTower3D:
		var model: Node3D = actor._tower_model()
		if model != null:
			for body in model.find_children("*", "StaticBody3D", true, false):
				exclude.append(body.get_rid())
	elif actor.on_wall and is_instance_valid(actor._wall_segment) and actor._wall_segment is StaticBody3D:
		exclude.append(actor._wall_segment.get_rid())
	var foes := near.filter(func(e):
		if not PLAN.grounded(actor, e):
			return false
		var point := WorldCoords3D.flatten(e.global_position)
		return PLAN.Ground.path_open(actor, origin, point, exclude) if actor is WatchTower3D or actor.on_wall else PLAN.sight(actor, origin, point))
	var home := _post(actor)
	foes.sort_custom(func(a, b): return WorldCoords3D.distance_xz(a.global_position, home) < WorldCoords3D.distance_xz(b.global_position, home))
	return foes


static func _heel(def: Dictionary, actor: Node3D, power: int, reach: float) -> int:
	var foes := _on_road(actor, reach)
	if foes.is_empty():
		return 0
	var foe: EnemyActor3D = foes[0]
	var survey := owned(actor, "bow_legend_survey")
	if not survey.is_empty():
		var known := foes.filter(func(e): return marked(e, SURVEYED))
		if not known.is_empty():
			foe = known[0]
	var sure := not survey.is_empty() and marked(foe, SURVEYED)
	var point := WorldCoords3D.flatten(foe.global_position + foe.velocity * float(def.delay))
	var amount := power * float(def.power) * _bow_gain(actor, foe) * (1.0 + float(survey.bonus) if sure else 1.0)
	FX.heel(actor._figures if actor is WatchTower3D else actor, point, def.radius, def.delay, foe if sure else null)
	_clock(actor, def.delay).timeout.connect(_heel_land.bind(actor.get_instance_id(), foe.get_instance_id() if sure else 0, point, amount, def))
	return 1


static func _heel_land(actor_id: int, sure_id: int, point: Vector3, amount: float, def: Dictionary) -> void:
	var actor := instance_from_id(actor_id) as Node3D
	if not is_instance_valid(actor) or not actor.is_inside_tree():
		return
	var foe := instance_from_id(sure_id) as EnemyActor3D if sure_id != 0 else null
	var sure := is_instance_valid(foe) and PLAN.grounded(actor, foe)
	if not sure:
		foe = null
		for other in EnemyGrid3D.near(actor.get_tree(), point, def.radius):
			if PLAN.grounded(actor, other) and (foe == null
					or WorldCoords3D.distance_xz(other.global_position, point) < WorldCoords3D.distance_xz(foe.global_position, point)):
				foe = other
	FX.heel_hit(actor.get_parent(), foe, point)
	if foe == null:
		return
	if sure:
		var left := float(actor._skill_cds.get("bow_legend_cordon", 0.0))
		actor._skill_cds["bow_legend_cordon"] = maxf(0.0, left - float(owned(actor, "bow_legend_survey").get("refund", 0.0)))
	_hit(actor, foe, amount, def)


static func _guide(def: Dictionary, actor: Node3D, power: int, reach: float) -> int:
	var foes := _on_road(actor, reach).filter(func(e): return approaching(actor, e))
	if foes.size() < int(def.min_targets):
		return 0
	var foe: EnemyActor3D = foes[0]
	var point := WorldCoords3D.flatten(foe.global_position + foe.velocity * float(def.ahead))
	if not PLAN.connected(actor, WorldCoords3D.flatten(foe.global_position), point) or not PLAN.Ground.floor_clear(actor, point, false):
		return 0
	FIELDS.Guide.new().begin(def, actor, point, power)
	return foes.size()


static func survey(actor: Node3D, foe: EnemyActor3D) -> void:
	var def := owned(actor, "bow_legend_survey")
	if not def.is_empty():
		foe.set_meta(SURVEYED, _clock(foe, def.window))
		FX.badge(foe, SURVEYED, def.window)


# --- 녹시아 ---

static func sees(actor: MercenaryActor3D, foe: Variant) -> bool:
	return is_instance_valid(foe) and foe is EnemyActor3D and foe.is_inside_tree() and foe.alive and foe.current_hp > 0 \
		and not foe.is_emerging() and foe.get_world_3d() == actor.get_world_3d() \
		and (actor.on_wall or foe.on_wall or ROUTES.clear_path(actor.get_world_3d().direct_space_state, actor.global_position, foe.global_position))


## 평타가 닿은 뒤 바늘이 한 번 더 지나간다. 룬과 이 패시브를 다시 부르지 않는다.
static func basic_landed(actor: MercenaryActor3D, foe: Node3D, amount: int) -> void:
	if actor.merc_data == null or actor.merc_data.merc_class != CLASS.MAGE:
		return
	var def := owned(actor, "s_moon_needle")
	if def.is_empty():
		return
	var sewn: Array = [foe]
	for i in int(def.get("hops", 1)):
		var from: Node3D = sewn.back()
		var next := nearest(actor, from.global_position, def.radius, sewn)
		if next == null:
			return
		FX.stitch(actor.get_parent(), from, next)
		sewn.append(next)
		next.take_rune_damage(maxi(1, roundi(amount * float(def.power))))


static func nearest(actor: MercenaryActor3D, at: Vector3, radius: float, skip: Array) -> EnemyActor3D:
	var best: EnemyActor3D
	for other in EnemyGrid3D.near(actor.get_tree(), at, radius):
		if not skip.has(other) and sees(actor, other) and (best == null
				or WorldCoords3D.distance_xz(other.global_position, at) < WorldCoords3D.distance_xz(best.global_position, at)):
			best = other
	return best


static func _tack(def: Dictionary, actor: MercenaryActor3D, power: int, reach: float) -> int:
	for foe in RangedSkills3D.enemies_in_range(actor.get_tree(), actor.global_position, reach):
		if not sees(actor, foe):
			continue
		var ends: Array = [foe]
		while ends.size() < int(def.get("count", 2)):
			var mate := nearest(actor, foe.global_position, def.radius, ends)
			if mate == null:
				break
			ends.append(mate)
		if ends.size() > 1:
			FIELDS.Tether.new().begin(def, actor, ends, power)
			return ends.size()
	return 0


static func _knot(def: Dictionary, actor: MercenaryActor3D, power: int, reach: float) -> int:
	var foe: EnemyActor3D
	for other in RangedSkills3D.enemies_in_range(actor.get_tree(), actor.global_position, reach):
		if sees(actor, other) and (foe == null or other.current_hp > foe.current_hp):
			foe = other
	if foe == null:
		return 0
	FIELDS.Knot.new().begin(def, actor, foe, power)
	return 1
