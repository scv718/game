extends RefCounted
class_name DungeonPanelBattle

## 던전 노드 전투를 화면 패널에서 요약으로 진행한다 (2026-11-23 사용자 결정: "패널 요약").
## 3D 아레나 없이 체력·공격 간격으로 시간을 흘려 싸우고, 전투 기록을 남긴다.
## - 원정대: 앞줄이 먼저 맞는다. 뒷줄은 앞줄이 다 쓰러지면 맞는다(적 궁수는 아무나 쏜다).
## - 힐러는 체력 60% 아래 동료가 있으면 치유한다.
## - 포션: 치유 포션은 체력 30% 이하에서 자동 사용, 힘·철갑 물약은 전투 시작에 마신다.
## - 룬(Runes3D): 바람=공격 간격, 대지=받는 피해, 수증기·폭풍=빗나감, 불=화상, 물=둔화, 모래폭풍·폭풍=곁(앞뒤 칸) 적에게 튐.
## - 같은 seed면 같은 결과(테스트용).

enum Result { RUNNING, VICTORY, DEFEAT, RETREAT }

signal acted(attacker: Dictionary, target: Dictionary, healing: bool)

const MAX_TIME := 45.0
const HEAL_BELOW := 0.6
const LOG_LIMIT := 60

var party: Array = []
var enemies: Array = []
var elapsed := 0.0
var result: Result = Result.RUNNING
var log_lines: Array = []
var _rng := RandomNumberGenerator.new()
## 이번 전투에서 쓰러진 용병 id(호출자가 사망 처리).
var fallen: Array = []
var potions_used := 0
var focus_target := -1
## 화면 속도: 전투 1초를 실제 몇 초에 보여 주는지의 역수(DungeonExpedition이 노드 길이에 맞춘다).
## 기록의 시각은 실제 시간(elapsed / pace)으로 적는다.
var pace := 1.0


## party_units: [{merc_id, name, hp, max_hp, dmg, interval, ranged, healer, front, potions:Array, runes:Array}]
## enemy_units: [{name, hp, dmg, interval, ranged, must_defeat?}]
func setup(party_units: Array, enemy_units: Array, p_seed: int) -> void:
	_rng.seed = p_seed
	party.clear()
	enemies.clear()
	focus_target = -1
	for u in party_units:
		var unit: Dictionary = u.duplicate(true)
		unit["alive"] = int(unit.hp) > 0
		unit["cd"] = _rng.randf_range(0.2, float(unit.interval))
		unit["armor"] = 1.0
		unit["side"] = "party"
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
		enemies.append(unit)
	_battle_start_potions()
	_check_end()


func _apply_runes(u: Dictionary) -> void:
	var list: Array = u.get("runes", [])
	u["rune_fx"] = Runes3D.effects_for(list)
	if u.rune_fx.is_empty():
		return
	u.interval = float(u.interval) * Runes3D.interval_multiplier(u.rune_fx)
	u.armor = float(u.armor) * Runes3D.guard_multiplier(u.rune_fx)
	var names: Array = Runes3D.resolve(list).active.map(func(id): return Runes3D.name_of(id))
	_log("%s %s 발동" % [u.name, ", ".join(PackedStringArray(names))], "rune")


func _battle_start_potions() -> void:
	for u in party:
		if not u.alive:
			continue
		var kept: Array = []
		var potion_armor := 1.0
		for pid in u.potions:
			var data := PotionData.get_definition(str(pid))
			if data != null and data.trigger_type == PotionData.TriggerType.BATTLE_START:
				if data.effect_type == PotionData.EffectType.ATTACK_BUFF:
					u.dmg = roundi(float(u.dmg) * (1.0 + data.effect_amount / 100.0))
				elif data.effect_type == PotionData.EffectType.ARMOR_BUFF:
					potion_armor = 1.0 - data.effect_amount / 100.0
				potions_used += 1
				_log("%s %s 마심" % [u.name, data.display_name], "potion")
			else:
				kept.append(pid)
		u.armor = float(u.armor) * potion_armor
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


func _tick(u: Dictionary, d: float) -> void:
	if not u.alive:
		return
	if float(u.get("burn_left", 0.0)) > 0.0:
		_burn_tick(u, d)
		if not u.alive:
			return
	if float(u.get("slow_left", 0.0)) > 0.0:
		u.slow_left = float(u.slow_left) - d
		d *= float(u.slow)
	u.cd = float(u.cd) - d
	if float(u.cd) > 0.0:
		return
	u.cd = float(u.interval)
	if u.side == "party":
		_party_act(u)
	else:
		_enemy_act(u)


func _party_act(u: Dictionary) -> void:
	if u.get("healer", false):
		var hurt := _most_hurt()
		if not hurt.is_empty() and float(hurt.hp) / float(hurt.max_hp) < HEAL_BELOW:
			var amount := roundi(float(u.dmg) * MercenaryData.HEAL_POWER)
			hurt.hp = mini(int(hurt.max_hp), int(hurt.hp) + amount)
			_log("%s → %s 치유 +%d" % [u.name, hurt.name, amount], "heal")
			acted.emit(u, hurt, true)
			return
	var target := _enemy_target(bool(u.get("ranged", false)))
	if target.is_empty():
		return
	_hit(u, target)


func _enemy_act(u: Dictionary) -> void:
	var target := _party_target(bool(u.get("ranged", false)))
	if target.is_empty():
		return
	_hit(u, target)


func _hit(attacker: Dictionary, target: Dictionary) -> void:
	var evade := Runes3D.evade_chance(target.get("rune_fx", {}))
	if evade > 0.0 and _rng.randf() < evade:
		_log("%s의 공격이 %s 룬 안개에 빗나감" % [attacker.name, target.name], "rune")
		acted.emit(attacker, target, false)
		return
	var amount := maxi(1, roundi(float(attacker.dmg) * float(target.armor)))
	_damage(attacker, target, amount)
	var fx: Dictionary = attacker.get("rune_fx", {})
	if not fx.is_empty():
		_rune_on_hit(attacker, target, amount, fx)
	acted.emit(attacker, target, false)


## 피해를 주고 쓰러지면 기록한다. 쓰러졌으면 true.
func _damage(attacker: Dictionary, target: Dictionary, amount: int, cause: String = "") -> bool:
	if not target.alive:
		return false
	target.hp = maxi(0, int(target.hp) - amount)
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


## 룬 타격 효과(Runes3D.on_hit의 패널 판). 패널엔 거리가 없어 '곁의 적'은 앞뒤 칸 적이다.
func _rune_on_hit(attacker: Dictionary, target: Dictionary, amount: int, fx: Dictionary) -> void:
	if target.alive and fx.has("fire"):
		# 새로 걸리면 더 센 쪽 피해 · 시간은 다시 3초(Runes3D.burn과 같다).
		target.burn_dps = maxi(int(target.get("burn_dps", 0)), maxi(1, roundi(amount * Runes3D.BURN_RATIO * float(fx.fire))))
		target.burn_left = Runes3D.BURN_SECONDS
		target.burn_acc = float(target.get("burn_acc", 0.0))
		target.burn_by = attacker.name
	if target.alive and fx.has("water"):
		target.slow = 1.0 - (1.0 - Runes3D.SLOW_FACTOR) * minf(2.0, float(fx.water))
		target.slow_left = Runes3D.SLOW_SECONDS
	var foes: Array = enemies if target.side == "enemy" else party
	if fx.has("sandstorm"):
		for e in _beside(foes, target, 99):
			_damage(attacker, e, maxi(1, roundi(amount * Runes3D.SAND_SPLASH * float(fx.sandstorm))), " (모래폭풍)")
			if e.alive:
				e.slow = 0.8
				e.slow_left = 1.5
	if fx.has("tempest"):
		for e in _beside(foes, target, Runes3D.TEMPEST_TARGETS):
			_damage(attacker, e, maxi(1, roundi(amount * Runes3D.TEMPEST_CHAIN * float(fx.tempest))), " (폭풍)")


## 앞뒤 칸의 살아 있는 적(가까운 칸부터 limit명).
func _beside(units: Array, target: Dictionary, limit: int) -> Array:
	var out: Array = []
	for offset in [1, -1, 2, -2]:
		var i: int = int(target.slot) + offset
		if i >= 0 and i < units.size() and units[i].alive and out.size() < limit:
			out.append(units[i])
	return out


func _burn_tick(u: Dictionary, d: float) -> void:
	var active_time := minf(float(u.burn_left), d)
	u.burn_left = float(u.burn_left) - active_time
	var tick_time := float(u.burn_acc) + active_time
	u.burn_acc = tick_time
	if tick_time >= 1.0 or is_equal_approx(tick_time, 1.0):
		u.burn_acc = maxf(0.0, tick_time - 1.0)
		_damage({"name": u.burn_by}, u, int(u.burn_dps), " (화상)")
	if is_zero_approx(float(u.burn_left)):
		u.burn_left = 0.0
		u.burn_dps = 0
		u.burn_acc = 0.0


func _try_heal_potion(u: Dictionary) -> void:
	for i in u.potions.size():
		var data := PotionData.get_definition(str(u.potions[i]))
		if data == null or data.effect_type != PotionData.EffectType.HEAL:
			continue
		if float(u.hp) / float(u.max_hp) > data.trigger_value:
			return
		var before := roundi(100.0 * float(u.hp) / float(u.max_hp))
		u.hp = mini(int(u.max_hp), int(u.hp) + int(data.effect_amount))
		u.potions.remove_at(i)
		potions_used += 1
		_log("%s 체력 %d%% → %s 자동 사용" % [u.name, before, data.display_name], "potion")
		return


func _most_hurt() -> Dictionary:
	var best := {}
	for u in party:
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
		return alive[_rng.randi_range(0, alive.size() - 1)]
	var front := alive.filter(func(p): return p.front)
	var pool: Array = front if not front.is_empty() else alive
	return pool[_rng.randi_range(0, pool.size() - 1)]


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
