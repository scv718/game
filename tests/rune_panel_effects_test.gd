extends SceneTree

## 2026-12-09 룬 ↔ 던전: 던전에서 얻은 룬 → 보관함 → 용병에게 장착 → 다음 원정 패널 전투에서 효과가 작동한다.
## 패널 전투(DungeonPanelBattle)의 룬 효과: 바람=공격 간격, 대지=받는 피해, 불=화상, 물=둔화, 수증기=빗나감, 모래폭풍=곁 적에게 튐.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _unit(runes: Array, dmg := 10, interval := 1.0) -> Dictionary:
	return {"merc_id": "m", "name": "용병", "hp": 1000, "max_hp": 1000, "dmg": dmg, "interval": interval,
		"ranged": false, "healer": false, "front": true, "potions": [], "runes": runes}


func _foe(hp := 1000, dmg := 10) -> Dictionary:
	return {"name": "해골", "hp": hp, "dmg": dmg, "interval": 1.0, "ranged": false}


const RC := Runes3D.Combat


func _fight(runes: Array) -> DungeonPanelBattle:
	var b := DungeonPanelBattle.new()
	b.setup([_unit(runes, 100)], [_foe(), _foe(), _foe(), _foe()], 234)
	for unit in b.enemies + b.party:
		unit.cd = 100.0
	return b


func _run() -> void:
	for rune in Runes3D.FUSED + Runes3D.BASE:
		var b := _fight([rune])
		var u: Dictionary = b.party[0]
		var e: Dictionary = b.enemies[0]
		var side: Dictionary = b.enemies[1]
		if rune in ["tempest", "haze"]:
			RC.dodge(u, u.rune_fx, 0.0)
		if rune == "obsidian":
			b._hit(e, u)
		b._hit(u, e)
		match rune:
			"fire", "firestorm", "haze":
				var dps: int = {"fire": 25, "haze": 15, "firestorm": 13}[rune]
				b.step(1.05)
				_check(e.hp == 900 - dps and side.hp == (1000 if rune == "fire" else 1000 - dps), rune + " burn")
			"lava", "geyser", "downpour":
				b.step(3.05)
				var d := 36 if rune == "lava" else 30
				_check(e.hp == 900 - d and side.hp == 1000 - d and b.enemies[3].hp == 1000 and b.rune_zones.is_empty(), rune + " three capped ticks")
				if rune != "lava":
					_check(side.slow_left > 0, rune + " zone delay")
			"swamp", "mud":
				b._hit(u, e)
				b._hit(u, e)
				_check(e.hp == (690 if rune == "swamp" else 685) and not RC.state(e).has("mark"), rune + " one mark consumed")
			"obsidian":
				b._hit(u, e)
				_check(e.hp == 775 and RC.state(u).obsidian == 80, "obsidian one opportunity")
			"ash":
				b._hit(side, u)
				_check(side.hp == 975 and RC.state(side).weaken == 0.15 and u.hp == 991, "ash splash and weakened damage")
			"tempest":
				_check(side.hp == 950 and b.enemies[2].hp == 950 and b.enemies[3].hp == 1000 and side.slow == 0.8 and not RC.state(u).has("tempest"), "tempest chains twice and consumes charge")
				b._hit(u, e)
				_check(side.hp == 900, "basic chain does not inherit skill cooldown")
			"water", "squall":
				_check(e.slow < 1 and (rune == "water" or side.slow < 1), rune + " movement becomes action delay")
			"sandstorm":
				_check(side.hp == 965 and side.slow == 0.8, "sandstorm")
			"steam":
				_check(Runes3D.evade_chance(u.rune_fx) == 0.25, "steam")
			"earth":
				_check(u.armor == 0.8, "earth")
			"wind":
				_check(u.interval == 0.8, "wind")
	var battle := _fight(["tempest", "fire"])
	battle.enemies[0].armor = 0.5
	battle.enemies[1].armor = 0.8
	battle._hit(battle.party[0], battle.enemies[0])
	battle.step(1.05)
	_check(battle.enemies[0].hp == 937 and battle.enemies[1].hp == 960, "each target applies armor once")
	var stacked := _fight(["lava", "lava"])
	stacked._hit(stacked.party[0], stacked.enemies[0])
	stacked._hit(stacked.party[0], stacked.enemies[0])
	_check(stacked.rune_zones.size() == 1, "duplicate effect and cooldown share one zone")
	stacked.step(1.1)
	_check(stacked.enemies[0].hp == 776, "zone power doubles")
	_check(Runes3D.evade_chance({"steam": 4}) == 0.6 and Runes3D.guard_multiplier({"earth": 4}) == 0.4 and Runes3D.interval_multiplier({"wind": 4}) == 0.5, "caps preserved")
	print("RUNE_PANEL checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
