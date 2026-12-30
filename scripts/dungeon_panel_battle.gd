extends RefCounted
class_name DungeonPanelBattle

const MealBenefits := preload("res://scripts/meal_benefits.gd")

## 던전 노드 전투를 화면 패널에서 요약으로 진행한다 (2026-11-23 사용자 결정: "패널 요약").
## 3D 아레나 없이 체력·공격 간격으로 시간을 흘려 싸우고, 전투 기록을 남긴다.
## - 원정대: 앞줄이 먼저 맞는다. 뒷줄은 앞줄이 다 쓰러지면 맞는다(적 궁수는 아무나 쏜다).
## - 힐러는 체력 60% 아래 동료가 있으면 치유한다.
## - 포션: 치유 포션은 체력 30% 이하에서 자동 사용, 힘·철갑 물약은 전투 시작에 마신다.
## - 룬(RuneCombat3D, 밤 전투와 같은 규칙): 거리가 없어 "곁"은 앞뒤 칸이고, 밀침·발 묶임은 다음 공격이 늦어진다. 스킬도 룬을 발동한다.
## - 스킬: 용병이 가진(열린) 액티브 스킬을 ElementSkills3D에서 읽어, 공격 차례에 준비된 것이 있으면 평타 대신 쓴다.
##   맞는 수는 target_count가 기술 종류(kind)로 정한다. 피해가 없는 지원 기술은 아직 쓰지 않는다. 기절·둔화·화상은 그대로.
## - 적 특수 행동(special): 준비되면 windup 동안 멈춰 예고(charge에 노리는 용병)한 뒤 터진다. 기절·둔화를 걸면 그만큼 늦어진다.
## - 대신 맞기(guard): 방패지기가 guard초마다 한 번 동료 대신 맞는다. 집중 지정한 적은 대신 맞지 못한다.
## - 같은 seed면 같은 결과(테스트용).

const TRAITS := preload("res://scripts/merc_traits_3d.gd")
const Ward := preload("res://scripts/dungeon_ward_omen_seal.gd")
enum Result { RUNNING, VICTORY, DEFEAT, RETREAT }

signal acted(attacker: Dictionary, target: Dictionary, healing: bool)
signal skill_cast(caster: Dictionary, skill: Dictionary, targets: Array)
signal guarded(guard: Dictionary, target: Dictionary)
signal missed(target: Dictionary)
signal rune_fired(id: String, source: Dictionary, targets: Array)

const MAX_TIME := 45.0
const HEAL_BELOW := 0.6
const LOG_LIMIT := 60
const ALL := 99
## 전투 기록에 남길 룬 효과(매 타격 나오는 룬은 적지 않는다).
const RUNE_LOG := {"ff": "달아올라 터짐", "ww": "얼어붙음", "ef": "용암", "aw": "밀려남", "ew": "발 묶임", "ae": "눈가림",
	"eruption": "분화", "storm": "비구름", "blackbolt": "검은 번개", "typhoon": "태풍", "avalanche": "눈더미", "cloud": "먹구름", "mirage": "신기루", "glass": "유리막 깨짐", "spring": "회복"}
## 이 반경 이하의 작은 폭발은 적 전원이 아니라 뭉친 몇 명만 맞는다.
const SMALL_BLAST := 3.0
const SMALL_BLAST_TARGETS := 3

var party: Array = []
var enemies: Array = []
var elapsed := 0.0
var result: Result = Result.RUNNING
var log_lines: Array = []
var _rng := RandomNumberGenerator.new()
## 이번 전투에서 쓰러진 용병 id(호출자가 사망 처리).
var fallen: Array = []
const Brews = preload("res://scripts/potion_reactions.gd")
var potions_used := 0
var focus_target := -1
## 화면 속도: 전투 1초를 실제 몇 초에 보여 주는지의 역수(DungeonExpedition이 노드 길이에 맞춘다).
## 기록의 시각은 실제 시간(elapsed / pace)으로 적는다.
var rune_zones: Array = []
var pace := 1.0
var wards := Ward.new()


## party_units: [{merc_id, name, hp, max_hp, dmg, interval, ranged, healer, front, potions:Array, runes:Array, skills:Array(skills_of)}]
## enemy_units: [{name, hp, dmg, interval, ranged, must_defeat?, guard?, special?: {name, element, cooldown, first, windup, power, all?, burn?, stun?, slow?, drain?}}]
func setup(party_units: Array, enemy_units: Array, p_seed: int) -> void:
	wards.clear()
	potions_used = 0
	_rng.seed = p_seed
	rune_zones.clear()
	party.clear()
	enemies.clear()
	focus_target = -1
	for u in party_units:
		var unit: Dictionary = u.duplicate(true)
		unit["alive"] = int(unit.hp) > 0
		unit["cd"] = _rng.randf_range(0.2, float(unit.interval))
		unit["armor"] = 1.0
		unit["side"] = "party"
		unit["drank"] = false
		unit["slot"] = party.size()
		_apply_runes(unit)
		party.append(unit)
	for u in enemy_units:
		var unit: Dictionary = u.duplicate(true)
		unit["max_hp"] = int(unit.hp)
		unit["alive"] = true
		unit["cd"] = _rng.randf_range(0.4, float(unit.interval) + 0.4)
		unit["armor"] = 1.0
		unit["side"] = "enemy"
		unit["slot"] = enemies.size()
		unit["guard_left"] = 0.0
		unit["special_left"] = float(unit.get("special", {}).get("first", 0.0))
		unit["charge"] = []   # 예고 중인 특수 행동의 대상
		enemies.append(unit)
	_battle_start_potions()
	_check_end()


## 이 기술이 실제로 때리는 적의 수. 마을에서 kind마다 맞히는 방식(ElementSkills3D.cast)을 따른다.
## radius·width는 표적을 찾는 거리나 판정 폭으로도 쓰이므로 그것만 보고 범위 기술로 여기지 않는다.
static func target_count(def: Dictionary) -> int:
	if not def.has("power"):
		return 0   # 깃발·연막·쐐기·미끼처럼 피해가 없는 지원 기술
	match str(def.get("kind", "")):
		"area", "self_aoe", "proj_aoe", "rain", "nova", "meteor", "eclipse_suture", "volley_cordon", "compress", "collapse":
			return SMALL_BLAST_TARGETS if float(def.get("radius", ALL)) <= SMALL_BLAST else ALL
		"cone", "smash", "wave", "wave_zone", "fire_barrier", "judgment":
			return ALL
		"line", "chain":
			return int(def.get("count", 6))
		"multi", "pierce", "split_ridge":
			return int(def.get("count", 3))
		"barrage":
			return int(def.get("count", 8))
		"behead":
			return int(def.get("strikes", 5))
		"legend_orbin_guide":
			return int(def.get("limit", 5))
		"pressure_reversal", "legend_noxia_tack":
			return 2
	return 1


## 용병이 지금 쓸 수 있는 액티브 스킬(높은 칸부터). 스킬 배정이 바뀌면 여기서 자동으로 따라간다.
static func skills_of(merc: MercenaryData) -> Array:
	var out: Array = []
	if merc == null:
		return out
	var power := ElementSkills3D.passive_mod(merc, "power")
	var cooldown := ElementSkills3D.passive_mod(merc, "cooldown")
	for slot in ElementSkills3D.unlocked(merc):
		var def: Dictionary = slot.def
		if str(def.get("kind", "")) in ["passive", "trigger"] or float(def.get("cooldown", 0.0)) <= 0.0:
			continue
		var targets := target_count(def)
		if targets == 0:
			continue
		var slow = def.get("slow", [])
		if not slow is Array:
			slow = [float(slow), float(def.get("slow_time", 2.0))]
		out.append({
			"id": str(slot.id), "name": str(def.get("name", "?")), "element": str(def.get("element", "")),
			"power": float(def.get("power", 1.0)) * power, "cooldown": float(def.cooldown) * cooldown, "cd": 0.0,
			"targets": targets, "kind": str(def.get("kind", "")), "radius": float(def.get("radius", 0.0)),
			"stun": float(def.get("stun", 0.0)), "slow": slow, "burn": def.get("burn", []),
		})
	out.reverse()
	return out


func _apply_runes(u: Dictionary) -> void:
	var list := Runes3D.unique(u.get("runes", []))
	u["rune_fx"] = Runes3D.effects_for(list)
	u["rune_dmg"] = u.dmg   # 룬 피해는 물약을 마시기 전 공격력으로 계산한다
	if list.is_empty():
		return
	var names: Array = list.map(func(id): return Runes3D.name_of(id))
	_log("%s %s 발동" % [u.name, ", ".join(PackedStringArray(names))], "rune")


func _battle_start_potions() -> void:
	for u in party:
		if not u.alive:
			continue
		var kept: Array = []
		for pid in u.potions:
			var data := PotionData.get_definition(str(pid))
			if not u.drank and data != null and data.trigger_type == PotionData.TriggerType.BATTLE_START:
				u.drank = true
				if data.effect_type == PotionData.EffectType.ATTACK_BUFF:
					u["potion_attack"] = maxf(float(u.get("potion_attack", 0.0)), data.effect_amount / 100.0)
				elif data.effect_type == PotionData.EffectType.ARMOR_BUFF:
					u["potion_guard"] = maxf(float(u.get("potion_guard", 0.0)), data.effect_amount / 100.0)
				potions_used += 1
				_log("%s %s 마심" % [u.name, data.display_name], "potion")
			else:
				kept.append(pid)
		u.potions = kept


func is_over() -> bool:
	return result != Result.RUNNING


func set_focus_target(index: int) -> bool:
	if is_over() or index < -1 or index >= enemies.size():
		return false
	if index >= 0 and not enemies[index].alive:
		return false
	focus_target = index
	return true


func step(dt: float) -> void:
	if is_over() or dt <= 0.0:
		return
	var left := dt
	# 큰 dt도 같은 결과가 나오게 0.1초씩 나눠 진행한다.
	while left > 0.0 and not is_over():
		var d := minf(0.1, left)
		left -= d
		elapsed += d
		for zone in rune_zones.duplicate():
			zone.wait -= d
			if zone.wait <= 0.00001:
				if zone.source.alive:
					Runes3D.Combat.pulse(zone.source, zone, self)
				zone.wait += zone.every
				if zone.index >= zone.count or not zone.source.alive:
					rune_zones.erase(zone)
		for u in party:
			_tick(u, d)
		for u in enemies:
			_tick(u, d)
		_check_end()
		if not is_over() and elapsed >= MAX_TIME:
			if enemies.any(func(e): return e.alive and e.get("must_defeat", false)):
				result = Result.RETREAT
				_log("우두머리를 쓰러뜨리지 못해 원정대가 철수했다", "end")
			else:
				result = Result.VICTORY
				_log("남은 적이 물러났다", "end")
		wards.refresh(self)


	if is_over():
		rune_zones.clear()
		for unit in party + enemies:
			unit.erase("rune_state")


func _tick(u: Dictionary, d: float) -> void:
	if not u.alive:
		return
	for s in u.get("skills", []):
		s.cd = maxf(0.0, float(s.cd) - d)
	if u.side == "enemy":
		u.guard_left = maxf(0.0, float(u.guard_left) - d)
		u.special_left = maxf(0.0, float(u.special_left) - d)
	Runes3D.Combat.tick(u, d, self)
	if u.side == "party" and not u.drank and not u.potions.is_empty():
		Brews.retry(u, self)
		_try_heal_potion(u)
	if float(u.get("burn_left", 0.0)) > 0.0:
		_burn_tick(u, d)
		if not u.alive:
			return
	if float(u.get("slow_left", 0.0)) > 0.0:
		u.slow_left = float(u.slow_left) - d
		d *= float(u.slow)
	if u.side == "party" and u.has("fatigue"):
		d *= Brews.Meal.fatigue_multiplier(float(u.fatigue), u.get("meal_effects", {}),
				0.5 if u.get("rune_state", {}).has("brew_vigor") else 0.0)
	u.cd = float(u.cd) - d * (1.3 if u.get("rune_state", {}).has("brew_frenzy") else 1.0) * (1.0 - float(u.get("rune_state", {}).get("chill", 0)))
	if float(u.cd) > 0.0:
		return
	u.cd = float(u.interval)
	if u.side == "party":
		_party_act(u)
	else:
		_enemy_act(u)


func _party_act(u: Dictionary) -> void:
	if u.get("healer", false):
		var hurt := _most_hurt(party)
		if not hurt.is_empty() and float(hurt.hp) / float(hurt.max_hp) < HEAL_BELOW:
			var amount := roundi(float(u.dmg) * MercenaryData.HEAL_POWER)
			hurt.hp = mini(int(hurt.max_hp), int(hurt.hp) + amount)
			_log("%s → %s 치유 +%d" % [u.name, hurt.name, amount], "heal")
			Runes3D.Combat.engage(u)
			acted.emit(u, hurt, true)
			Runes3D.Combat.Reactions.healed(u, hurt, amount, self)
			return
	var ready := _ready_skill(u)
	if not ready.is_empty() and _cast(u, ready):
		return
	var target := _enemy_target(bool(u.get("ranged", false)))
	if target.is_empty():
		return
	_hit(u, target)


func _ready_skill(u: Dictionary, automatic := true) -> Dictionary:
	for s in u.get("skills", []):
		if float(s.cd) <= 0.00001:
			if s.get("id", "") == Ward.ID and (not automatic or not wards.ready(self)):
				continue
			return s
	return {}


## 화면 버튼: 이 용병의 준비된 스킬을 지금 바로 쓴다(공격 차례를 기다리지 않음).
func use_skill(slot: int) -> bool:
	if is_over() or slot < 0 or slot >= party.size() or not party[slot].alive:
		return false
	var ready := _ready_skill(party[slot], false)
	if ready.is_empty() or not _cast(party[slot], ready):
		return false
	_check_end()
	return true


## 버튼 표시용: 준비된 스킬, 없으면 가장 빨리 돌아오는 스킬. 스킬이 없으면 {}.
func next_skill(slot: int) -> Dictionary:
	var best := {}
	for s in party[slot].get("skills", []):
		if s.get("id", "") == Ward.ID:
			continue   # 봉문 인장은 마법사의 공격 차례를 쓰는 자동 전용 시험 슬롯
		if best.is_empty() or float(s.cd) < float(best.cd) - 0.00001:
			best = s
	return best


func _cast(u: Dictionary, s: Dictionary) -> bool:
	if s.get("id", "") == Ward.ID:
		return wards.cast(self, u, s)
	var first := _enemy_target(bool(u.get("ranged", false)))
	if first.is_empty():
		return false
	if int(s.targets) == 1:
		first = _guard_for(first)
	var hits: Array = [first]
	for e in enemies:
		if e.alive and not is_same(e, first) and hits.size() < int(s.targets):
			hits.append(e)
	s.cd = MealBenefits.spell_cooldown(float(s.cooldown), u.get("meal_effects", {})) if u.get("spellcaster", false) else float(s.cooldown)
	_log("%s %s" % [u.name, s.name], "skill")
	skill_cast.emit(u, s, hits)
	var amount := maxi(1, roundi(_direct_attack(u) * float(s.power)))
	var runes: Dictionary = Runes3D.Combat.begin(u.get("rune_fx", {}), true, s)
	Runes3D.Combat.Reactions.aim(runes, hits, hits[hits.size() / 2].slot if s.get("kind", "") == "area" else first.slot, self)
	for t in hits:
		if not t.alive:
			continue   # 앞서 맞은 적에게서 번진 룬 피해로 이미 쓰러졌다
		_damage(u, t, maxi(1, roundi(amount * float(t.armor))), "", {}, {"skill": true, "spell": u.get("spellcaster", false)})
		Runes3D.Combat.trigger(u, t, runes, self)
		if not t.alive:
			continue
		if float(s.stun) > 0.0:
			t.cd = float(t.cd) + float(s.stun)
		if (s.slow as Array).size() == 2:
			Runes3D.Combat.slow(t, 1.0 - float(s.slow[0]), float(s.slow[1]))
		if (s.burn as Array).size() == 2:
			Runes3D.Combat.burn(t, u, maxi(1, roundi(float(u.dmg) * float(s.burn[0]))), float(s.burn[1]))
	Runes3D.Combat.Reactions.settle(runes, self, u)
	return true


func _enemy_act(u: Dictionary) -> void:
	if not (u.charge as Array).is_empty():
		_release_special(u)
		return
	var target := _party_target(bool(u.get("ranged", false)))
	if target.is_empty():
		return
	var special: Dictionary = u.get("special", {})
	if not special.is_empty() and float(u.special_left) <= 0.00001:
		u.charge = party.filter(func(p): return p.alive) if special.get("all", false) else [target]
		u.cd = float(special.windup)
		_log("%s %s 준비" % [u.name, special.name], "warn")
		return
	_hit(u, target)


## 예고가 끝난 특수 행동. 노리던 용병이 그사이 쓰러졌으면 다른 용병을 노린다.
func _release_special(u: Dictionary) -> void:
	var special: Dictionary = u.special
	var seal := wards.release(self, u)
	var targets: Array = u.charge.filter(func(p): return p.alive)
	u.charge = []
	u.special_left = float(special.cooldown)
	if targets.is_empty():
		var other := _party_target(bool(u.get("ranged", false)))
		if other.is_empty():
			return
		targets = [other]
	_log("%s %s" % [u.name, special.name], "warn")
	skill_cast.emit(u, special, targets)
	for t in targets:
		var before := int(t.hp)
		if not _strike(u, t, float(special.power), Ward.for_strike(seal, t), {"spell": special.get("spell", false), "area": special.get("all", false), "projectile": special.get("projectile", false)}):
			continue
		if special.has("drain"):
			_drain(u, roundi((before - int(t.hp)) * float(special.drain)))
		if not t.alive:
			continue
		if special.has("stun"):
			t.cd = float(t.cd) + float(special.stun)
			Runes3D.Combat.status(Runes3D.Combat.state(t), "stun", 1, float(special.stun))
		if special.has("slow"):
			Runes3D.Combat.slow(t, 1.0 - float(special.slow[0]), float(special.slow[1]))
			Brews.remedy(t, "slow", self)
		if special.has("burn"):
			Runes3D.Combat.burn(t, u, maxi(1, roundi(float(u.dmg) * float(special.burn[0]))), float(special.burn[1]))
			Brews.remedy(t, "burn", self)
	wards.close(seal)


## 빼앗은 체력으로 가장 많이 다친 적(자신 포함)을 회복시킨다.
func _drain(u: Dictionary, amount: int) -> void:
	var hurt := _most_hurt(enemies)
	if amount <= 0 or hurt.is_empty() or int(hurt.hp) >= int(hurt.max_hp):
		return
	hurt.hp = mini(int(hurt.max_hp), int(hurt.hp) + amount)
	_log("%s → %s 회복 +%d" % [u.name, hurt.name, amount], "warn")


## 방패지기가 준비돼 있으면 그가 대신 맞는다.
func _guard_for(target: Dictionary) -> Dictionary:
	if target.side != "enemy" or int(target.slot) == focus_target or target.has("guard"):
		return target
	for e in enemies:
		if e.alive and e.has("guard") and float(e.guard_left) <= 0.00001:
			e.guard_left = float(e.guard)
			_log("%s, %s 대신 맞음" % [e.name, target.name], "warn")
			guarded.emit(e, target)
			return e
	return target


func _hit(attacker: Dictionary, target: Dictionary) -> void:
	target = _guard_for(target)
	_strike(attacker, target)
	acted.emit(attacker, target, false)


## 무기로 한 번 친다. 눈이 가려졌거나 상대가 룬 안개에 흐려져 있으면 빗나가고 false.
func _strike(attacker: Dictionary, target: Dictionary, power := 1.0, seal: Dictionary = {}, tags := {}) -> bool:
	if Runes3D.Combat._misses(attacker, _rng.randf):
		_log(("%s, 신기루를 때림" if attacker.rune_state.has("lured") else "%s, 모래에 눈이 가려 빗나감") % attacker.name, "rune")
		missed.emit(target)
		return false
	if TRAITS.fumbles(attacker, _rng.randf):
		_log("%s의 공격이 빗나감" % attacker.name, "warn")
		missed.emit(target)
		return false
	if Runes3D.Combat.dodge(target):
		_log("%s의 공격이 %s 룬 안개에 빗나감" % [attacker.name, target.name], "rune")
		missed.emit(target)
		return false
	var amount := maxi(1, roundi(_direct_attack(attacker) * power * (1.0 - float(attacker.get("rune_state", {}).get("weaken", 0)))))
	_damage(attacker, target, maxi(1, roundi(amount * float(target.armor))), "", seal, tags if not tags.is_empty() else {"projectile": attacker.get("ranged", false)})
	Runes3D.Combat.trigger(attacker, target, Runes3D.Combat.begin(attacker.get("rune_fx", {}), false), self)
	return true


func _direct_attack(unit: Dictionary) -> float:
	return float(unit.dmg) * MealBenefits.attack_multiplier(unit.get("meal_effects", {}),
		bool(unit.get("physical_ranged", false)), float(unit.get("potion_attack", 0.0)))


## 룬이 터졌다(RuneCombat3D가 부른다): 화면에 알리고, 드물게 나오는 효과만 기록한다.
func rune_hit(id: String, source: Dictionary, targets: Array) -> void:
	rune_fired.emit(id, source, targets)
	if Runes3D.Config.REACTIONS.has(id):
		_log("%s %s 반응" % [source.name, Runes3D.reaction_name(id)], "rune")
	elif RUNE_LOG.has(id):
		_log("%s %s · %s %s" % [source.name, Runes3D.name_of(id), ", ".join(PackedStringArray(targets.map(func(t): return t.name))), RUNE_LOG[id]], "rune")


## 피해를 주고 쓰러지면 기록한다. 쓰러졌으면 true.
func _damage(attacker: Dictionary, target: Dictionary, amount: int, cause: String = "", seal: Dictionary = {}, tags := {}) -> bool:
	if not target.alive:
		return false
	# 룬 피해와 화상에는 때린 쪽 특성이 붙지 않는다.
	var factor := TRAITS.guard(target, attacker, enemies.filter(func(e): return e.alive).size()) * (TRAITS.edge(attacker, target, self) if cause == "" else 1.0)
	if factor != 1.0:
		amount = 0 if factor == 0.0 else maxi(1, roundi(amount * factor))
	if cause == "" and amount > 0:
		if target.side == "party":
			amount = Brews.incoming(target, amount, tags, self)
		elif attacker.get("side") == "party":
			amount = Brews.outgoing(attacker, target, amount, tags.get("spell", false), self)
	elif target.side == "party" and amount > 0:
		amount = Brews.incoming(target, amount, {"direct": false}, self)
	amount = Runes3D.Combat.absorb(target, amount, attacker, self)
	if seal.is_empty():
		target.hp = maxi(0, int(target.hp) - amount)
	else:
		var hp := int(target.hp)
		var original := mini(hp, amount)
		amount = Ward.reduced(amount)
		target.hp = maxi(0, hp - amount)
		wards.hit(seal, original, hp - int(target.hp))
	if cause == "" and amount > 0 and target.side == "enemy" and attacker.get("side") == "party":
		Brews.landed(attacker, target, not tags.get("skill", false), self)
	TRAITS.panel_wounded(self, attacker, target, amount)
	if int(target.hp) > 0:
		if target.side == "party":
			_try_heal_potion(target)
		return false
	target.alive = false
	if target.side == "party":
		fallen.append(str(target.merc_id))
		_log("%s 쓰러짐 (%s의 공격)" % [target.name, attacker.name], "death")
	else:
		_log("%s → %s 쓰러뜨림%s" % [attacker.name, target.name, cause], "kill")
	return true


func _burn_tick(u: Dictionary, d: float) -> void:
	var active_time := minf(float(u.burn_left), d)
	u.burn_left = float(u.burn_left) - active_time
	var tick_time := float(u.burn_acc) + active_time
	u.burn_acc = tick_time
	if tick_time >= 1.0 or is_equal_approx(tick_time, 1.0):
		u.burn_acc = maxf(0.0, tick_time - 1.0)
		_damage({"name": u.burn_by}, u, maxi(1, roundi(u.burn_dps * float(u.armor))), " (화상)")
	if is_zero_approx(float(u.burn_left)):
		u.burn_left = 0.0
		u.burn_dps = 0
		u.burn_acc = 0.0


func _try_heal_potion(u: Dictionary) -> void:
	if u.get("drank", false) or u.hp <= 0 or Brews.incapacitated(u) or u.get("rune_state", {}).has("heal_block"):
		return
	for i in u.potions.size():
		var data := PotionData.get_definition(str(u.potions[i]))
		if data == null or data.effect_type != PotionData.EffectType.HEAL:
			continue
		if float(u.hp) / float(u.max_hp) > data.trigger_value:
			return
		var before := roundi(100.0 * float(u.hp) / float(u.max_hp))
		u.hp = mini(int(u.max_hp), int(u.hp) + int(data.effect_amount))
		u.potions.remove_at(i)
		u.drank = true
		potions_used += 1
		_log("%s 체력 %d%% → %s 자동 사용" % [u.name, before, data.display_name], "potion")
		return


func _most_hurt(units: Array) -> Dictionary:
	var best := {}
	for u in units:
		if u.alive and (best.is_empty() or float(u.hp) / float(u.max_hp) < float(best.hp) / float(best.max_hp)):
			best = u
	return best


func _enemy_target(ranged: bool) -> Dictionary:
	if focus_target >= 0:
		if enemies[focus_target].alive:
			return enemies[focus_target]
		focus_target = -1
	var alive := enemies.filter(func(e): return e.alive)
	if alive.is_empty():
		return {}
	if ranged:
		# 원거리는 가장 약한 적을 노린다.
		alive.sort_custom(func(a, b): return int(a.hp) < int(b.hp))
	return alive[0]


func _party_target(ranged: bool) -> Dictionary:
	var alive := party.filter(func(p): return p.alive)
	if alive.is_empty():
		return {}
	if ranged:
		return TRAITS.panel_pick(party, alive, alive[_rng.randi_range(0, alive.size() - 1)], _rng)
	var front := alive.filter(func(p): return p.front)
	var pool: Array = front if not front.is_empty() else alive
	return TRAITS.panel_pick(party, pool, pool[_rng.randi_range(0, pool.size() - 1)], _rng)


func _check_end() -> void:
	if result != Result.RUNNING:
		return
	if party.filter(func(p): return p.alive).is_empty():
		result = Result.DEFEAT
		_log("원정대가 모두 쓰러졌다", "end")
	elif enemies.filter(func(e): return e.alive).is_empty():
		result = Result.VICTORY
		_log("승리", "end")


func _log(text: String, kind: String) -> void:
	var t := int(shown_elapsed())
	log_lines.append({"time": "%d:%02d" % [t / 60, t % 60], "text": text, "kind": kind})
	if log_lines.size() > LOG_LIMIT:
		log_lines.pop_front()


## 화면에 보이는(실제) 경과 시간.
func shown_elapsed() -> float:
	return elapsed / maxf(pace, 0.001)


func party_hp(merc_id: String) -> int:
	for u in party:
		if str(u.merc_id) == merc_id:
			return int(u.hp)
	return 0


func party_potions(merc_id: String) -> Array:
	for u in party:
		if str(u.merc_id) == merc_id:
			return (u.potions as Array).duplicate()
	return []
