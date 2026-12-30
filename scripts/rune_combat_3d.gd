extends RefCounted

## 룬의 전투 효과(2026-12-23 재기획, 24종). 밤 전투(Node3D)와 던전 패널 전투(Dictionary)가 함께 쓴다. 수치는 rune_config_3d.gd,
## 스킬에 붙는 반응은 rune_reactions_3d.gd에 있다.
## 지키는 규칙(SPEC 4-3, 4-4):
## - 룬 피해(derived)는 다른 룬이나 반응을 부르지 않고, 용병의 기본 공격력(might)으로만 계산한다.
## - 공격 한 번에 룬마다 한 번만 발동하고, 한 룬이 한 공격에서 건드리는 적은 MAX_TARGETS까지(_fresh). 스킬에는 첫 칸 룬 하나만 붙는다(begin).
## - 같은 상태는 센 것 하나만 남는다(status). 움직임을 막는 상태는 정예 절반·보스 4분의 1이고 끝난 뒤 4초 동안 다시 걸리지 않는다(hold).
##   특수 행동 중인 보스에게는 걸리지 않는다(steady).
## - 땅에 남는 효과(zone)는 rune_ground_3d.gd가 돌린다. 같은 종류는 적마다 한 박자에 한 번만 듣는다(pulse).
## - 받는 피해 감소는 60%까지(guard).
## 상태 이름: fight(교전 중) shell(돌 껍질) stone(반석) anchor(반석 유지) veil(안개) glass(유리막) blind(눈가림) lured(신기루에 속음)
##   ice·clay·lift·down(아무것도 못 함) root·iceroot(발 묶임) immune(다시 안 걸림) drag·chill(느려짐) weaken(공격 약화) crack(더 아픔)
##   haste(다음 평타 바로) ember(다음 평타에 불) heat@·frost@<공격자>(쌓임) big(큰 룬을 막 썼음). <이름>_left = 남은 시간.
const Vfx := preload("res://scripts/rune_vfx_3d.gd")
const Config := preload("res://scripts/rune_config_3d.gd")
const Reactions := preload("res://scripts/rune_reactions_3d.gd")
const Ground := preload("res://scripts/rune_ground_3d.gd")
const TRAITS := preload("res://scripts/merc_traits_3d.gd")
const N := Config.RUNES
const MAX_TARGETS := 8
const IMMUNE_SECONDS := 4.0
const FIGHT_SECONDS := 4.0
const GUARD_CAP := 0.6
const STACK_SECONDS := 6.0
const Brews = preload("res://scripts/potion_reactions.gd")
const NEAR := 4.0
const ROOTS := ["root", "iceroot"]
const ROOT_KEY := -7301   # EnemyActor3D.set_eclipse_rate 자리


static func state(unit: Variant) -> Dictionary:
	if unit is Dictionary:
		if not unit.has("rune_state"):
			unit.rune_state = {}
		return unit.rune_state
	if not unit.has_meta("rune_state"):
		unit.set_meta("rune_state", {})
	return unit.get_meta("rune_state")


static func fx_of(unit: Variant) -> Dictionary:
	var fx: Variant = unit.get("rune_fx")
	return fx if fx is Dictionary else {}


static func tick(unit: Variant, dt: float, battle: Variant = null) -> void:
	var fx := fx_of(unit)
	if fx.is_empty() and not (unit.has("rune_state") if unit is Dictionary else unit.has_meta("rune_state")):
		return
	var s := state(unit)
	for key in s.keys():
		if key.ends_with("_left"):
			s[key] -= dt
			if s[key] <= 0.00001:
				s.erase(key)
				s.erase(key.trim_suffix("_left"))
	if not fx.is_empty():
		_passive(unit, s, fx, dt, battle)


## 때리지 않아도 싸우는 동안 저절로 나오는 효과.
static func _passive(unit: Variant, s: Dictionary, fx: Dictionary, dt: float, battle: Variant) -> void:
	if fx.has("ee"):
		var moved := false
		if unit is Node3D:
			var at: Vector3 = unit.global_position
			moved = WorldCoords3D.distance_xz(at, s.get("at", at)) > dt   # 1초에 1칸보다 빠르면 움직이는 것
			s["at"] = at
		s["still"] = 0.0 if moved and not s.has("anchor") else float(s.get("still", 0.0)) + dt
		if s.still >= N.ee.after:
			s["stone"] = N.ee.guard * float(fx.ee)
			Vfx.mark(unit)
		else:
			s.erase("stone")
	if not s.has("fight"):
		return
	if fx.has("e") and not s.has("e_cd_left"):
		shell(unit, N.e.shell * float(fx.e))
	if fx.has("fw") and not s.has("fw_cd_left"):
		s["fw_cd_left"] = N.fw.every
		_veil(unit, float(fx.fw))
	if fx.has("glass") and not s.has("glass_cd_left") and not s.has("glass"):
		glass(unit, float(fx.glass))
	# 이 둘은 전투가 끝난 던전이나 판 밖에서는 부를 수 없어 battle을 함께 받는다.
	if fx.has("spring") and not s.has("spring_cd_left") and _spend(unit, "spring"):
		soothe(unit, N.spring, float(fx.spring), "spring", battle)
	if fx.has("mirage") and not s.has("mirage_cd_left") and _mirage(unit, float(fx.mirage), battle):
		_spend(unit, "mirage")


## 때리거나 맞거나 치료하면 잠시 교전 중으로 친다(저절로 나오는 룬은 이때만 일한다).
static func engage(unit: Variant) -> void:
	if not fx_of(unit).is_empty():
		status(state(unit), "fight", 1.0, FIGHT_SECONDS)


static func status(s: Dictionary, key: String, strength: float, seconds: float) -> void:
	if float(s.get(key, 0)) > strength:
		return
	s[key] = strength
	s[key + "_left"] = seconds


## 공격 한 번. 스킬이면 def(속성, 모양, 범위, 위력)와 위력 패시브(boost)도 넘긴다. 반응은 그 값으로 정해진다.
static func action(source: Node, skill := true, def := {}, boost := 1.0) -> Dictionary:
	if not is_instance_valid(source) or not source.is_inside_tree():
		return {}
	var tower := source.has_method("get_elite")
	var fx: Dictionary = {}
	var owner_id := ""
	if tower:
		var m: MercenaryData = source.get_elite()
		if m == null:
			return {}
		owner_id = m.id
		fx = Runes3D.effects_for(Runes3D.active(source.get_tree(), m))
	elif source.get("rune_fx") is Dictionary:
		fx = source.rune_fx
	# 특성이 있으면 룬이 없어도 때린 사람을 넘긴다(상대에 따라 달라지는 특성, 마지막에 잡은 사람).
	if (fx.is_empty() and TRAITS.kit(source).is_empty() and (skill or not source.get_meta("rune_state", {}).has("ember"))) or (skill and source.has_meta("squad_rune_source")):
		if skill and source is MercenaryActor3D and source.merc_data and (source.merc_data.has_potion_slot() or source.expedition_potion_use.is_valid()):
			return begin({}, true).merged({"source": weakref(source), "owner": "", "brew_only": true})
		return {}
	return begin(fx, skill, def, boost).merged({"source": weakref(source), "owner": owner_id})


## used = 첫 적중이 지났는가, touched = 룬마다 이번 공격에서 이미 건드린 대상, react = 스킬에 붙는 반응("" = 룬 자체 효과).
static func begin(fx: Dictionary, skill: bool, def := {}, boost := 1.0) -> Dictionary:
	var a := {"fx": fx, "skill": skill, "used": false, "touched": {}, "react": ""}
	if skill and Config.on and not fx.is_empty():
		var first: String = fx.keys()[0]
		a.fx = {first: fx[first]}
		var key := "%s+%s" % [def.get("element", ""), Runes3D.react_of(first)]
		if Config.REACTIONS.has(key):
			a.merge({"react": key, "reacted": false, "kind": str(def.get("kind", "")), "power": float(def.get("power", 1.0)) * boost,
				"radius": float(def.get("radius", 0.0))}, true)
	return a


static func next_wait(unit: Node, duration: float) -> float:
	var s: Dictionary = unit.get_meta("rune_state", {})
	return 0.0 if s.erase("haste") else duration


static func owner_of(a: Dictionary) -> Node:
	if a.is_empty():
		return null
	var source: Node = a.source.get_ref()
	if not is_instance_valid(source) or not source.is_inside_tree() or source.is_queued_for_deletion() or source.get("alive") == false:
		return null
	if a.owner != "" and (source.elite_id != a.owner or not source.is_active()):
		return null
	return source


static func direct(a: Dictionary, target: Variant, damage: int, melee_attacker: EnemyActor3D = null, on_hp_loss: Callable = Callable(),
		hit_source: Node3D = null, basic_shooter: EnemyActor3D = null, tags := {}) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree() or target.is_queued_for_deletion() or target.get("alive") == false or damage <= 0:
		return
	var source := owner_of(a)
	if not a.is_empty() and source == null:
		return
	# 직접 타격과 룬의 별도 피해 사이에서만 실제 체력 감소를 알린다.
	var previous_hp := int(target.current_hp) if on_hp_loss.is_valid() else 0
	var attacker := hit_source if hit_source != null else source as Node3D
	var striker: Node3D = melee_attacker if melee_attacker != null else (basic_shooter if basic_shooter != null else attacker)
	if _misses(striker, randf) or (not a.get("skill", false) and TRAITS.fumbles(striker, randf)):
		target.set_meta("rune_missed", true)
		Vfx.miss(striker)
		return
	if melee_attacker != null and target is MercenaryActor3D and not tags.is_empty():
		target._receive_direct(damage, melee_attacker, null, tags)
	elif melee_attacker != null and target.has_method("_receive_damage"):
		target._receive_damage(damage, melee_attacker)
	elif basic_shooter != null and target is MercenaryActor3D:
		# 일반 사격이 전달한 출처만 쓴다. 액션 소유자를 사수로 추정하면 특수기까지 연막을 소모한다.
		target._receive_direct(damage, null, basic_shooter)
	elif attacker != null and target.has_method("take_damage_from"):
		if target is EnemyActor3D and attacker is MercenaryActor3D:
			target.take_direct_brew_hit(damage, attacker, a.get("skill", false))
		else:
			target.take_damage_from(damage, attacker)
	else:
		target.take_damage(damage)
	if previous_hp > 0 and is_instance_valid(target) and target.current_hp < previous_hp:
		on_hp_loss.call()
	if source == null or a.get("brew_only", false) or not is_instance_valid(target) or target.get_meta("rune_missed", false):
		return
	if not a.skill:
		TRAITS.spark(source, target)
	trigger(source, target, a)


## 눈이 가렸거나 신기루에 속은 쪽의 공격이 이번에 빗나가는가.
static func _misses(unit: Variant, roll: Callable) -> bool:
	if unit == null or not (unit is Dictionary or is_instance_valid(unit)):
		return false
	var s: Dictionary = unit.get("rune_state", {}) if unit is Dictionary else unit.get_meta("rune_state", {})
	return s.has("lured") or (s.has("blind") and roll.call() < float(s.blind))


## 안개로 몸이 흐려져 있으면 직접 공격이 모두 빗나간다.
static func dodge(unit: Variant) -> bool:
	engage(unit)
	var s: Dictionary = unit.get("rune_state", {}) if unit is Dictionary else unit.get_meta("rune_state", {})
	return s.has("veil")


static func full_hp(unit: Variant) -> int:
	return unit.max_hp if unit is Dictionary or unit.get("merc_data") == null else unit.merc_data.max_hp


## 돌 껍질(최대 체력 비율). 깎이면 없어지고 대지 룬의 대기시간 뒤 다시 생긴다.
static func shell(unit: Variant, fraction: float) -> void:
	state(unit)["e_cd_left"] = N.e.every
	lend_shell(unit, fraction)


## 대지 룬의 대기시간을 건드리지 않고 껍질만 입힌다(반응과 치료).
static func lend_shell(unit: Variant, fraction: float) -> void:
	status(state(unit), "shell", maxi(1, roundi(full_hp(unit) * fraction)), N.e.every + 1.0)
	Vfx.mark(unit)


## 유리막: 다음에 맞을 때 한 번 막고 깨진다(absorb).
static func glass(unit: Variant, power: float) -> void:
	status(state(unit), "glass", maxi(1, roundi(full_hp(unit) * N.glass.shield * power)), N.glass.every + 1.0)
	Vfx.mark(unit)


static func _veil(unit: Variant, power: float) -> void:
	status(state(unit), "veil", 1.0, N.fw.sec * power)
	Vfx.mark(unit)


## 실제로 깎일 체력: 금 간 몸은 더 아프고, 반석으로 줄이고, 남은 것을 유리막과 돌 껍질이 먼저 받는다. attacker = 때린 쪽(모르면 null).
static func absorb(unit: Variant, amount: int, attacker: Variant = null, battle: Variant = null) -> int:
	engage(unit)
	var s := state(unit)
	if s.has("crack") and amount > 0:
		amount = roundi(amount * (1.0 + float(s.crack)))
	if s.has("stone") and amount > 0:
		amount = maxi(1, roundi(amount * (1.0 - minf(GUARD_CAP, float(s.stone)))))
	if s.has("glass") and amount > 0 and not _deriving:
		var kept := mini(amount, int(s.glass))
		amount -= kept
		_break_glass(unit, s, attacker, battle)
	var used := mini(amount, int(s.get("shell", 0)))
	if used > 0:
		s.shell -= used
		if s.shell <= 0:
			s.erase("shell")
			s.erase("shell_left")
	return amount - used


static func _break_glass(unit: Variant, s: Dictionary, attacker: Variant, battle: Variant) -> void:
	s.erase("glass")
	s.erase("glass_left")
	s["glass_cd_left"] = N.glass.every
	var power := float(fx_of(unit).get("glass", 1.0))
	var known: bool = attacker != null and (attacker.has("slot") if attacker is Dictionary else is_instance_valid(attacker))
	var center: Variant = (attacker if known else unit)
	center = center.slot if battle != null else center.global_position
	var hits: Array = [attacker] if known and _alive(attacker) else []
	hits += nearby(unit, center, attacker if known else null, NEAR, int(N.glass.count) + 1 - hits.size(), battle)
	var damage := maxi(1, roundi(might(unit, battle) * N.glass.hit * power))
	for e in hits:
		derived(e, damage, battle, unit)
	_show("glass", unit, hits, false, battle)


## 용병 이동 배율(적은 RangedSkills3D._slow와 set_eclipse_rate가 맡는다).
static func pace(unit: Node) -> float:
	var s: Dictionary = unit.get_meta("rune_state", {})
	return 0.0 if s.has("root") or s.has("iceroot") else 1.0 - float(s.get("drag", 0.0))


## 룬 피해를 주는 동안에는 유리막이 깨지지 않는다(룬이 룬을 부르지 않는다).
static var _deriving := false


static func derived(target: Variant, damage: int, battle: Variant = null, source: Variant = null) -> void:
	var outer := _deriving
	_deriving = true
	_wound(target, damage, battle, source)
	_deriving = outer


static func _wound(target: Variant, damage: int, battle: Variant, source: Variant) -> void:
	if battle != null:
		battle._damage(source, target, maxi(1, roundi(damage * float(target.armor))), " (룬)")
	elif is_instance_valid(target) and target.get("alive") != false and not target.is_queued_for_deletion():
		if target.has_method("take_rune_damage"):
			target.take_rune_damage(damage)
		elif target.has_method("take_damage"):
			target.take_damage(damage)


static func _alive(unit: Variant) -> bool:
	return unit.alive if unit is Dictionary else is_instance_valid(unit) and unit.get("alive") != false and not unit.is_queued_for_deletion()


## 곁의 적. 던전에는 거리가 없어 칸이 가까운 차례로 센다.
static func nearby(source: Variant, center: Variant, skip: Variant, radius: float, limit: int, battle: Variant) -> Array:
	if battle != null:
		var units: Array = (battle.enemies if source.side == "party" else battle.party).filter(func(u): return u.alive and not is_same(u, skip))
		units.sort_custom(func(a, b): return [absi(a.slot - center), a.slot] < [absi(b.slot - center), b.slot])
		return units.slice(0, limit)
	var group := "mercenaries_3d" if source.is_in_group("enemies_3d") else "enemies_3d"
	return Runes3D._near(source.get_tree(), group, center, radius, skip, limit)


## target 뒤로 한 줄에 선 적.
static func _line(source: Variant, target: Variant, limit: int, battle: Variant) -> Array:
	if battle != null:
		return nearby(source, target.slot, target, 0.0, 99, battle).filter(func(u): return u.slot > target.slot).slice(0, limit)
	var from: Vector3 = target.global_position
	var dir: Vector3 = (from - source.global_position).slide(Vector3.UP).normalized()
	return nearby(source, from, target, 7.5, 99, null).filter(func(e):
		var to: Vector3 = (e.global_position - from).slide(Vector3.UP)
		return to.dot(dir) > -0.3 and absf(to.cross(dir).y) <= 1.5).slice(0, limit)


## 움직임과 공격을 함께 늦춘다.
static func hinder(unit: Variant, amount: float, seconds: float) -> void:
	slow(unit, amount, seconds)
	if not unit is Dictionary:
		status(state(unit), "chill", amount, seconds)
		if unit is MercenaryActor3D:
			status(state(unit), "drag", amount, seconds)
		Vfx.mark(unit)


static func slow(unit: Variant, amount: float, seconds: float) -> void:
	var factor := maxf(0.05, 1.0 - amount)
	if unit is Dictionary:
		if unit.get("slow_left", 0.0) <= 0 or unit.slow >= factor:
			unit.slow = factor
			unit.slow_left = seconds
	elif is_instance_valid(unit) and unit.is_inside_tree() and not unit.is_queued_for_deletion():
		RangedSkills3D._slow(unit, factor, seconds)


static func burn(unit: Variant, source: Variant, dps: int, seconds: float) -> void:
	if unit is Dictionary:
		if int(unit.get("burn_dps", 0)) <= dps:
			unit.burn_dps = dps
			unit.burn_left = seconds
			unit.burn_acc = unit.get("burn_acc", 0.0)
			unit.burn_by = source.name
	elif unit.get("alive") != false and not unit.is_queued_for_deletion():
		Runes3D.burn(unit, dps, seconds)


## 묶임·얼림·밀침이 듣는 정도: 일반 1, 정예와 용병(망령이 걸 때) 절반, 보스 4분의 1.
static func weight(unit: Variant) -> float:
	if unit is Dictionary:
		return 0.25 if unit.get("must_defeat", false) else (0.5 if unit.side == "party" or unit.has("special") else 1.0)
	if unit is MercenaryActor3D or unit.is_in_group("ghosts_3d"):
		return 0.5
	return {"elite": 0.5, "boss": 0.25}.get(str(unit.get_meta("tier", "common")), 1.0)


## 특수 행동 중인 보스. 룬과 반응으로 그 행동을 끊지 못한다.
static func steady(unit: Variant) -> bool:
	if unit is Dictionary:
		return unit.get("must_defeat", false) and not unit.get("charge", []).is_empty()
	var specials: Variant = unit.get("_specials")
	return specials != null and specials.boss and specials.active != ""


## kind가 ROOTS면 제자리에 묶임(닿는 적은 때린다), 나머지(ice·clay·lift·down)는 아무것도 못 함. 걸었으면 true.
static func hold(target: Variant, kind: String, seconds: float, battle: Variant = null) -> bool:
	var s := state(target)
	if s.has("immune") or not _alive(target) or steady(target):
		return false
	var t := seconds * weight(target)
	if kind == "ice" and Brews.remedy(target, "ice", battle):
		return true
	status(s, kind, 1.0, t)
	status(s, "immune", 1.0, t + IMMUNE_SECONDS)
	Vfx.mark(target)
	if battle != null:
		# 던전에는 거리가 없다. 발이 묶인 근접 적은 그동안 때리지 못하고, 멀리서 쏘는 적은 1초만 늦어진다.
		target.cd = float(target.cd) + (minf(t, 1.0) if kind in ROOTS and target.get("ranged", false) else t)
	elif not kind in ROOTS:
		ElementSkills3D.stun(target, t / maxf(Engine.time_scale, 0.01))   # stun은 실제 시각을 쓴다
	elif target is EnemyActor3D:
		target.set_eclipse_rate(ROOT_KEY, 0.0)
		var id: int = target.get_instance_id()
		target.get_tree().create_timer(t, false).timeout.connect(func():
			var e := instance_from_id(id) as EnemyActor3D
			if is_instance_valid(e):
				e.set_eclipse_rate(ROOT_KEY, 1.0))
	return true


## 짧게 움찔한다. 다시 안 걸리는 시간은 없다.
static func flinch(target: Variant, seconds: float, battle: Variant = null) -> void:
	if not _alive(target) or steady(target):
		return
	var t := seconds * weight(target)
	if battle != null:
		target.cd = float(target.cd) + t
		if target.get("side") == "party":
			status(state(target), "stun", 1, t)
	else:
		ElementSkills3D.stun(target, t / maxf(Engine.time_scale, 0.01))


## 뒤로 밀친다. 굳은 반석과 벽을 타는 적은 밀리지 않는다. 던전에서는 다음 공격이 1초 늦어진다.
static func shove(source: Variant, target: Variant, distance: float, battle: Variant = null) -> bool:
	return push_from(null if battle != null else source.global_position, target, distance, battle)


## at에서 바깥으로 민다. distance가 음수면 at 쪽으로 끌되 지나치지 않는다.
static func push_from(at: Variant, target: Variant, distance: float, battle: Variant = null) -> bool:
	if not _alive(target) or state(target).has("stone"):
		return false
	if battle != null:
		target.cd = float(target.cd) + (weight(target) * 0.5 if distance != 0 and Brews.displace(target, distance, battle) != distance else weight(target))
		return true
	if target.get("on_wall") == true or (target.get("_climber") != null and target._climber.is_climbing()):
		return false
	var gap: Vector3 = (target.global_position - at).slide(Vector3.UP)
	var step := maxf(distance * weight(target), -maxf(0.0, gap.length() - 1.2))
	if not gap.is_zero_approx():
		step = Brews.displace(target, step)
	ElementSkills3D._shove(target, target.global_position + gap.normalized() * step, 0.28, true)
	return true


## 룬 피해의 바탕: 물약·군령·유리 같은 강화를 뺀 기본 공격력.
static func might(source: Variant, battle: Variant = null) -> float:
	if battle != null:
		return float(source.get("rune_dmg", source.dmg))
	var m: MercenaryData = source.get_elite() if source.has_method("get_elite") else source.get("merc_data")
	return float(m.attack_damage if m != null else source.attack_damage)


static func _key(unit: Variant) -> Variant:
	return str(unit.side) + str(unit.slot) if unit is Dictionary else unit.get_instance_id()


## 이 룬이 이번 공격에서 아직 건드리지 않은 살아 있는 대상만, 합쳐서 MAX_TARGETS까지.
static func _fresh(a: Dictionary, id: String, units: Array) -> Array:
	var seen: Dictionary = a.touched.get_or_add(id, {})
	var out: Array = []
	for u in units:
		if seen.size() < MAX_TARGETS and _alive(u) and not seen.has(_key(u)):
			seen[_key(u)] = true
			out.append(u)
	return out


## 몇 초마다 나오는 평타 효과가 준비됐으면 쓴다. 부대는 전원의 대기시간을 함께 돌린다.
static func _spend(source: Variant, id: String) -> bool:
	if state(source).has(id + "_cd_left"):
		return false
	var group: Array = [source]
	if source is Node and source.has_meta("squad_id"):
		var squads: Node = source.get_tree().get_first_node_in_group("squad_roster_3d")
		if squads != null:
			group += squads.get_actors(source.get_meta("squad_id"))
	for unit in group:
		if is_instance_valid(unit) if unit is Object else true:
			state(unit)[id + "_cd_left"] = N[id].every
	return true


## 같은 적을 때릴 때마다 쌓인다. 다 차면 비우고 true.
static func _stack(source: Variant, target: Variant, kind: String, add: int, full: int) -> bool:
	var s := state(target)
	var key := "%s@%s" % [kind, _key(source)]
	var n := int(s.get(key, 0)) + add
	if n >= full:
		s.erase(key)
		s.erase(key + "_left")
		return true
	status(s, key, n, STACK_SECONDS)
	Vfx.mark(target)
	return false


## 직접 때린 순간. 평타는 첫 적중에만, 스킬은 맞은 적마다 부른다(룬별 한도는 _fresh).
static func trigger(source: Variant, target: Variant, a: Dictionary, battle: Variant = null) -> void:
	var skill: bool = a.skill
	var first: bool = not a.used
	if not (first or skill):
		return
	if first and not skill:
		_ember(source, target)
	if a.fx.is_empty():
		return
	a.used = true
	engage(source)
	var s := state(source)
	if first:
		s["actions"] = int(s.get("actions", 0)) + 1
	if a.react != "":
		Reactions.touch(source, target, a, battle)
		return
	var tower: bool = battle == null and source.has_method("get_elite")
	var base := might(source, battle)
	var center: Variant = target.slot if battle != null else target.global_position
	var near := func(limit: int, radius := NEAR) -> Array: return [target] + nearby(source, center, target, radius, limit - 1, battle)
	for id in a.fx:
		var power := float(a.fx[id])
		var n: Dictionary = N[id]
		var hurt := func(ratio: float) -> int: return maxi(1, roundi(base * ratio * power))
		var hits: Array = []
		if id in Config.BIG:
			if first and (skill or (not s.has("big") and _spend(source, id))):
				status(s, "big", 1.0, Config.BIG_GAP)
				_big(id, source, target, center, power, battle)
			continue
		match id:
			"f":
				hits = _fresh(a, id, [target])
				for e in hits:
					burn(e, source, hurt.call(n.dot), n.skill_sec if skill else n.sec)
			"w":
				hits = _fresh(a, id, [target])
				for e in hits:
					hinder(e, n.slow * power, n.sec)
			"a":
				if skill:
					if first:
						quicken(source, battle)
				else:
					s["gust"] = (int(s.get("gust", 0)) + 1) % int(n.nth)
					if s.gust == 0:
						hits = _fresh(a, id, [target])
						for e in hits:
							derived(e, hurt.call(n.hit), battle, source)
			"e":
				if skill and first and not tower:
					shell(source, n.shell * power)
			"ee":
				if skill and first and not tower:
					s["still"] = n.after
					status(s, "anchor", 1.0, n.anchor)
			"fw":
				if skill and first and not tower:
					_veil(source, power)
					for ally in _allies(source, battle).slice(0, 1):
						_veil(ally, power)
			"ff":
				for e in _fresh(a, id, [target]):
					if _stack(source, e, "heat", n.skill_add if skill else 1, n.full):
						hits.append(e)
						derived(e, hurt.call(n.hit), battle, source)
			"ww":
				for e in _fresh(a, id, [target]):
					if not state(e).has("immune") and not steady(e) and _stack(source, e, "frost", 1, n.full) and hold(e, "ice", n.sec * power, battle):
						hits.append(e)
			"aa":
				if first:
					hits = _fresh(a, id, _line(source, target, n.count, battle))
					for e in hits:
						derived(e, hurt.call(n.hit), battle, source)
			"af":
				hits = _fresh(a, id, near.call(n.count))
				for e in hits:
					burn(e, source, hurt.call(n.dot), n.sec)
			"ef":
				if first and (skill or _spend(source, id)):
					hits = [target]
					var dps: int = hurt.call(n.dot)
					zone(source, battle, {"id": id, "center": center, "radius": n.skill_radius if skill else n.radius, "limit": n.skill_count if skill else n.count,
						"reach": 2 if skill else 1, "count": int(n.sec)}, func(foes, z, from, fight):
							for e in foes:
								derived(e, dps, fight, from))
			"aw":
				if skill or _spend(source, id):
					hits = _fresh(a, id, [target] if skill else near.call(n.count)).filter(func(e): return shove(source, e, n.push * power, battle))
			"ew":
				if skill or _spend(source, id):
					hits = _fresh(a, id, [target] if skill else near.call(n.count)).filter(func(e): return hold(e, "root", (n.skill_sec if skill else n.sec) * power, battle))
			"ae":
				if first and (skill or _spend(source, id)):
					hits = _fresh(a, id, near.call(n.skill_count if skill else n.count, 6.0 if skill else NEAR))
					for e in hits:
						status(state(e), "blind", n.blind * power, n.sec)
						Vfx.mark(e)
			"spring":
				if first and (skill or (tower and _spend(source, id))):
					soothe(source, n, power, id, battle)
			"volt":
				if first:
					hits = [target] + _fresh(a, id, nearby(source, center, target, 6.0, n.skill_count if skill else n.count, battle))
					for e in hits.slice(1):
						derived(e, hurt.call(n.hit), battle, source)
			"cloud":
				if first and (skill or _spend(source, id)):
					hits = [target]
					var weaken: float = n.weaken * power
					zone(source, battle, {"id": id, "center": center, "radius": n.radius, "limit": n.skill_count if skill else n.count, "reach": 2,
						"first": 0.1, "every": 0.5, "count": roundi(n.sec * 2.0), "gate": false}, func(foes, _z, _from, _fight):
							for e in foes:
								status(state(e), "weaken", weaken, 0.7)
								Vfx.mark(e))
			"mirage":
				if skill and first and not tower:
					_mirage(source, power, battle)
			"glass":
				if skill and first and not tower:
					glass(source, power)
		if not hits.is_empty():
			_show(id, source, hits, skill, battle)


static func _show(id: String, source: Variant, hits: Array, skill: bool, battle: Variant) -> void:
	if battle != null:
		battle.rune_hit(id, source, hits)
	else:
		Vfx.hit(id, source, hits, skill)


## 몇 초마다 크게 터지는 룬.
static func _big(id: String, source: Variant, target: Variant, center: Variant, power: float, battle: Variant) -> void:
	var n: Dictionary = N[id]
	var base := might(source, battle) * power
	match id:
		"eruption":
			var hits := nearby(source, center, null, n.radius, n.count, battle).filter(func(e): return battle == null or absi(int(e.slot) - int(center)) <= 1)
			var balls := nearby(source, center, null, 8.0, 99, battle).filter(func(e): return not hits.any(func(h): return is_same(h, e)))
			balls = (balls + hits).slice(0, n.balls)
			for e in hits:
				derived(e, maxi(1, roundi(base * n.hit)), battle, source)
			_show(id, source, [target] + balls, false, battle)
			var spark := maxi(1, roundi(base * n.ball_hit))
			zone(source, battle, {"id": id, "center": center, "radius": 0.0, "limit": 0, "first": 0.55, "count": 1, "ground": false}, func(_foes, _z, from, fight):
				for e in balls:
					if (e is Dictionary or is_instance_valid(e)) and _alive(e):
						derived(e, spark, fight, from))
		"storm":
			var volt := maxi(1, roundi(base * n.hit))
			zone(source, battle, {"id": id, "center": center, "radius": n.radius, "limit": MAX_TARGETS, "reach": 2, "count": int(n.sec)}, func(foes, z, from, fight):
				# 안의 적을 돌아가며 친다.
				var struck: Array = []
				for i in mini(n.count, foes.size()):
					struck.append(foes[((z.index - 1) * int(n.count) + i) % foes.size()])
				for e in struck:
					derived(e, volt, fight, from)
				if not struck.is_empty():
					_show("storm_bolt", from, struck, false, fight))
			_show(id, source, [target], false, battle)
		"typhoon":
			var gale := maxi(1, roundi(base * n.dot))
			zone(source, battle, {"id": id, "center": center, "radius": n.radius, "limit": n.count, "reach": 2, "count": int(n.sec)}, func(foes, z, from, fight):
				for e in foes:
					derived(e, gale, fight, from)
					if fight == null or z.index == 1:   # 던전에서는 처음 한 번만 다음 공격이 늦어진다
						push_from(null if fight != null else z.center, e, -n.pull * power, fight))
			_show(id, source, [target], false, battle)
		"blackbolt":
			var from: Variant = source.slot if battle != null else source.global_position
			var foes := nearby(source, from, null, n.radius, 99, battle)
			if foes.is_empty():
				foes = [target]
			var most: Variant = foes[0]
			for e in foes:
				if int(_hp(e)) > int(_hp(most)):
					most = e
			_show(id, source, [most], false, battle)
			derived(most, maxi(1, roundi(base * n.hit)), battle, source)
		"avalanche":
			if battle != null:
				for e in nearby(source, center, null, 0.0, n.count, battle):
					hold(e, "down", n.sec * power, battle)
				_show(id, source, [target], false, battle)
				return
			var start: Vector3 = source.global_position
			var dir: Vector3 = (target.global_position - start).slide(Vector3.UP).normalized()
			var fallen := {}
			_show(id, source, [target], false, null)
			zone(source, null, {"id": id, "center": start + dir * n.length * 0.5, "radius": n.length * 0.75, "limit": 99, "first": 0.12, "every": 0.12, "count": 5, "ground": false, "gate": false},
				func(foes, z, _from, _fight):
					for e in foes:   # 눈더미 앞면이 지나간 데까지
						var to: Vector3 = (e.global_position - start).slide(Vector3.UP)
						if fallen.size() < int(n.count) and not fallen.has(_key(e)) and to.dot(dir) > -0.5 and to.dot(dir) <= n.length * z.index / 5.0 and absf(to.cross(dir).y) <= n.width:
							fallen[_key(e)] = true
							hold(e, "down", n.sec * power))


static func _hp(unit: Variant) -> int:
	return unit.hp if unit is Dictionary else unit.current_hp


## 치료받아 불씨를 품은 용병의 평타(룬이 없어도 듣는다).
static func _ember(source: Variant, target: Variant) -> void:
	var s: Dictionary = source.get("rune_state", {}) if source is Dictionary else source.get_meta("rune_state", {})
	if s.has("ember") and _alive(target):
		burn(target, source, int(s.ember), Config.HEALING.f.sec)
		s.erase("ember")
		s.erase("ember_left")


## 가짜 분신: 가까운 적 몇이 그쪽을 때린다. 속일 적이 없으면 세우지 않는다.
static func _mirage(unit: Variant, power: float, battle: Variant) -> bool:
	var n: Dictionary = N.mirage
	if battle == null and (not unit is Node3D or not unit.is_inside_tree()):
		return false
	var center: Variant = unit.slot if battle != null else unit.global_position
	var foes := nearby(unit, center, null, n.radius, 99, battle).filter(func(e): return weight(e) > 0.25 and not (e is EnemyActor3D and not e.can_be_lured())).slice(0, n.count)
	if foes.is_empty():
		return false
	if battle == null:
		Ground.mirage(unit, foes, n.sec * power)
	for e in foes:
		status(state(e), "lured", 1.0, n.sec * power * weight(e))
	if battle != null:
		_show("mirage", unit, foes, false, battle)
	return true


## 가장 다친 아군(자신 포함) 몇의 체력을 돌려준다.
static func soothe(source: Variant, n: Dictionary, power: float, id: String, battle: Variant) -> void:
	var group := _allies(source, battle)
	if source is Dictionary or not source.has_method("get_elite"):
		group.append(source)
	group = group.filter(func(u): return int(_hp(u)) < full_hp(u))
	group.sort_custom(func(x, y): return float(_hp(x)) / full_hp(x) < float(_hp(y)) / full_hp(y))
	group = group.slice(0, n.count)
	for u in group:
		heal(u, roundi(full_hp(u) * float(n.heal) * power))
	if not group.is_empty():
		_show(id, source, group, false, battle)


static func heal(unit: Variant, amount: int) -> void:
	if unit is Dictionary:
		unit.hp = mini(full_hp(unit), int(unit.hp) + amount)
	else:
		unit.current_hp = mini(full_hp(unit), int(unit.current_hp) + amount)
		if unit.has_signal("healed"):
			unit.emit_signal("healed", amount)


## 다음 평타가 바로 나간다.
static func quicken(source: Variant, battle: Variant) -> void:
	if battle != null:
		source.cd = 0.0
		return
	var slot := "_elite_cd" if source.has_method("get_elite") else "_attack_cd"
	if slot in source and source.get(slot) > 0.0:
		source.set(slot, 0.0)
	else:
		status(state(source), "haste", 1.0, 4.0)


## 곁의 살아 있는 아군, 가까운 차례.
static func _allies(source: Variant, battle: Variant) -> Array:
	if battle != null:
		return (battle.party if source.side == "party" else battle.enemies).filter(func(u): return u.alive and not is_same(u, source))
	return Runes3D._near(source.get_tree(), "enemies_3d" if source.is_in_group("enemies_3d") else "mercenaries_3d", source.global_position, Config.ALLY_REACH, source, 8)


static var _zones := 0


## 땅에 자리 잡는 효과 하나. spec: id, center, radius, limit(적 수), reach(던전에서 앞뒤 몇 칸), first·every(초), count(번),
## ground(화면에 남는 효과로 세는가), gate(같은 종류를 겹쳐 밟아도 한 박자에 한 번), react(용병당 하나).
## act(안의 적들, zone, 시전자, battle)를 count번 부른다. 시전자가 사라지면 멈춘다.
static func zone(source: Variant, battle: Variant, spec: Dictionary, act: Callable) -> Dictionary:
	var z := {"id": "", "center": null, "radius": NEAR, "limit": MAX_TARGETS, "reach": 1, "every": 1.0, "count": 1, "ground": true, "gate": true, "react": false, "index": 0, "act": act}
	z.merge(spec, true)
	z["wait"] = float(z.get("first", z.every))
	_zones += 1
	z["serial"] = _zones
	if battle != null:
		z.source = source
		if z.react:
			battle.rune_zones = battle.rune_zones.filter(func(o): return not (o.react and is_same(o.source, source)))
		battle.rune_zones.append(z)
	else:
		Ground.lay(source, z)
	return z


static func pulse(source: Variant, z: Dictionary, battle: Variant = null) -> void:
	z.index += 1
	var foes := nearby(source, z.center, null, z.radius, z.limit, battle) if z.limit > 0 else []
	if battle != null:
		foes = foes.filter(func(e): return absi(int(e.slot) - int(z.center)) <= z.reach)
	if z.gate and Config.on:
		var key: String = "trod_" + z.id   # 이 적을 방금 다치게 한 같은 종류의 자리
		foes = foes.filter(func(e): return state(e).get(key, z.serial) == z.serial)
		for e in foes:
			state(e)[key] = z.serial
			state(e)[key + "_left"] = z.every * 0.85
	z.act.call(foes, z, source, battle)
