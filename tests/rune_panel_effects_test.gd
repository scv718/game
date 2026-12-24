extends SceneTree

## 2026-12-23 룬 재기획 첫 버전: 던전 패널 전투(DungeonPanelBattle)에서 14종이 하는 일. 밤 전투와 같은 규칙이고, 거리가 없어
## 곁은 가까운 칸, 밀침·발 묶임은 다음 공격이 늦어지는 것으로 바뀐다. 스킬도 룬을 발동한다.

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


## 용병이 첫 적을 평타로 times번 때린다.
func _swing(b: DungeonPanelBattle, times := 1) -> void:
	for i in times:
		b._hit(b.party[0], b.enemies[0])


func _skill(b: DungeonPanelBattle, targets: int) -> void:
	b._cast(b.party[0], {"id": "t", "name": "시험", "element": "", "power": 1.0, "cooldown": 1.0, "cd": 0.0, "targets": targets, "stun": 0.0, "slow": [], "burn": []})


func _hp(b: DungeonPanelBattle) -> Array:
	return b.enemies.map(func(e): return int(e.hp))


func _has(b: DungeonPanelBattle, key: String) -> Array:
	return b.enemies.map(func(e): return RC.state(e).has(key))


func _run() -> void:
	var b := _fight(["f"])
	_swing(b)
	b.step(1.05)
	_check(_hp(b) == [870, 1000, 1000, 1000], "불: 1초 30%% %s" % [_hp(b)])
	b = _fight(["f"])
	_skill(b, 4)
	b.step(3.0)
	_check(_hp(b) == [840, 840, 840, 840], "불 스킬: 맞은 적 모두 2초 %s" % [_hp(b)])
	b = _fight(["w"])
	_swing(b)
	b.step(1.0)
	_check(is_equal_approx(b.enemies[0].cd, 99.25) and is_equal_approx(b.enemies[1].cd, 99.0), "물: 행동이 25% 느려진다")
	b = _fight(["a"])
	_swing(b, 3)
	_check(_hp(b)[0] == 630, "바람: 세 번째마다 70% 한 번 더")
	_skill(b, 1)
	_check(b.party[0].cd == 0.0, "바람 스킬: 다음 평타가 바로")
	b = _fight(["e"])
	b.step(0.1)
	_check(not RC.state(b.party[0]).has("shell"), "대지: 싸우기 전에는 껍질이 없다")
	_swing(b)
	b.step(0.1)
	b._hit(b.enemies[0], b.party[0])
	_check(b.party[0].hp == 1000 and RC.state(b.party[0]).shell == 190, "대지: 껍질이 먼저 받는다")
	b = _fight(["ff"])
	_swing(b, 5)
	_check(_hp(b) == [300, 1000, 1000, 1000], "백열: 다섯 번째에 200%% %s" % [_hp(b)])
	b = _fight(["ww"])
	_swing(b, 3)
	_check(RC.state(b.enemies[0]).has("ice") and is_equal_approx(b.enemies[0].cd, 102.5), "서리: 세 번째에 2.5초 언다")
	b = _fight(["ww"])
	b.enemies[0]["must_defeat"] = true
	_swing(b, 3)
	_check(is_equal_approx(b.enemies[0].cd, 100.625), "서리: 보스는 4분의 1")
	b = _fight(["aa"])
	_swing(b)
	_check(_hp(b) == [900, 978, 978, 978], "칼바람: 뒤 칸 셋까지 22%% %s" % [_hp(b)])
	b = _fight(["ee"])
	b.step(2.1)
	b._hit(b.enemies[0], b.party[0])
	_check(b.party[0].hp == 993, "반석: 받는 피해 30% 감소")
	b = _fight(["fw"])
	_swing(b)
	b.step(0.1)
	var misses := [0]
	b.missed.connect(func(_t): misses[0] += 1)
	b._hit(b.enemies[0], b.party[0])
	b.step(1.5)
	b._hit(b.enemies[0], b.party[0])
	_check(b.party[0].hp == 990 and misses[0] == 1, "안개: 1.5초 동안만 빗나간다")
	b = _fight(["af"])
	_swing(b)
	b.step(1.05)
	_check(_hp(b) == [885, 985, 985, 985], "들불: 곁으로 번진다 %s" % [_hp(b)])
	b = _fight(["ef"])
	_swing(b, 2)
	b.step(3.05)
	_check(_hp(b) == [710, 910, 1000, 1000] and b.rune_zones.is_empty(), "용암: 맞은 적과 앞뒤 칸, 6초에 한 번 %s" % [_hp(b)])
	b = _fight(["aw"])
	_swing(b, 2)
	_check(b.enemies.map(func(e): return e.cd) == [101.0, 101.0, 101.0, 100.0], "물보라: 셋의 다음 공격이 1초 늦어진다")
	b = _fight(["ew"])
	b.enemies[1]["ranged"] = true
	_swing(b)
	_check(b.enemies.map(func(e): return e.cd) == [103.0, 101.0, 103.0, 100.0], "진흙: 근접은 3초, 원거리는 1초 %s" % [b.enemies.map(func(e): return e.cd)])
	b = _fight(["ae"])
	_swing(b)
	_check(_has(b, "blind") == [true, true, true, true], "모래바람: 곁까지 눈을 가린다")
	var missed := 0
	for i in 400:
		RC.status(RC.state(b.enemies[0]), "blind", 0.35, 3.0)
		missed += 0 if b._strike(b.enemies[0], b.party[0], 0.01) else 1
	_check(missed > 110 and missed < 170, "눈이 가리면 35%%쯤 빗맞힌다 (%d/400)" % missed)

	b = _fight(["ff", "aa", "aa"])
	b.party[0].dmg = 200   # 힘의 물약을 마신 셈
	b.enemies[1].armor = 0.5
	_swing(b)
	_check(b.party[0].rune_fx == {"ff": 1.0, "aa": 1.0} and _hp(b) == [800, 989, 978, 978], "같은 룬은 하나만, 룬 피해는 물약 전 공격력, 방어는 한 번 %s" % [_hp(b)])
	for id in Runes3D.DEFS:   # 어떤 룬을 껴도 끝까지 싸운다
		b = DungeonPanelBattle.new()
		b.setup([_unit([id], 60), _unit([id], 60)], [_foe(400, 20), _foe(400, 20), _foe(400, 20)], 7)
		b.step(60.0)
		_check(b.result == DungeonPanelBattle.Result.VICTORY, "%s로 끝까지 싸운다 (%.1f초)" % [Runes3D.name_of(id), b.elapsed])
	_new_ones()
	print("RUNE_PANEL checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)


## 2026-12-23 반응 24가지와 새 룬 10종. 자리는 맞은 칸과 앞뒤 칸, 밀기·끌기·띄우기는 다음 공격이 늦어진다. 기본 공격력 100, 스킬 위력 1.
func _new_ones() -> void:
	var hurt := {   # 반응 → 4초 뒤 네 칸이 잃은 체력(스킬이 첫 칸에 준 100 포함)
		"lightning+f": [120, 20, 0, 0], "lightning+w": [120, 20, 20, 20], "lightning+a": [180, 0, 0, 0], "lightning+e": [100, 0, 0, 0],
		"fire+f": [200, 0, 0, 0], "fire+w": [120, 20, 0, 0], "fire+a": [145, 45, 0, 0], "fire+e": [100, 20, 20, 20],
		"water+f": [145, 45, 0, 0], "water+w": [120, 20, 0, 0], "water+a": [120, 0, 0, 0], "water+e": [100, 0, 0, 0],
		"ice+f": [100, 0, 0, 0], "ice+w": [100, 0, 0, 0], "ice+a": [100, 0, 0, 0], "ice+e": [145, 45, 0, 0],
		"wind+f": [145, 45, 0, 0], "wind+w": [100, 0, 0, 0], "wind+a": [100, 0, 0, 0], "wind+e": [145, 45, 0, 0],
		"earth+f": [140, 40, 0, 0], "earth+w": [100, 0, 0, 0], "earth+a": [100, 0, 0, 0], "earth+e": [100, 0, 0, 0]}
	var delay := {"lightning+w": [0.4, 0.4, 0.4, 0.4], "lightning+e": [0.0, 1.0, 1.0, 1.0], "fire+w": [1.0, 1.0, 0.0, 0.0], "fire+e": [1.0, 0.0, 0.0, 0.0],
		"water+a": [0.8, 0.0, 0.0, 0.0], "water+e": [1.0, 1.0, 0.0, 0.0], "ice+w": [0.0, 1.0, 1.0, 1.0], "earth+w": [1.0, 0.0, 0.0, 0.0]}
	_check(hurt.size() == Runes3D.Config.REACTIONS.size(), "반응 24가지를 모두 본다")
	for key: String in hurt:
		var pair := key.split("+")
		var b := DungeonPanelBattle.new()
		b.setup([_unit([pair[1]], 100), _unit([], 100)], [_foe(), _foe(), _foe(), _foe()], 234)
		for unit in b.enemies + b.party:
			unit.cd = 100.0
		b.party[1].hp = 500
		var fired := []
		b.rune_fired.connect(func(id, _s, _t): fired.append(id))
		b._cast(b.party[0], {"id": "t", "name": "시험", "element": pair[0], "kind": "single", "radius": 0.0, "power": 1.0, "cooldown": 1.0, "cd": 0.0, "targets": 1, "stun": 0.0, "slow": [], "burn": []})
		var state := {}
		b.step(0.1)
		for i in 4:
			state[i] = RC.state(b.enemies[i]).duplicate()
		var ally: int = b.party[1].hp
		var ready: bool = b.party.all(func(u): return u.cd < 5.0)
		var shells: Array = b.party.map(func(u): return RC.state(u).get("shell", 0))
		var cds: Array = b.enemies.map(func(e): return e.cd)
		b.step(4.1)
		var lost := _hp(b).map(func(hp): return 1000 - hp)
		var ok: bool = (lost == hurt[key] or key == "wind+a") and fired.has(key)
		if delay.has(key):
			ok = ok and range(4).all(func(i): return absf(cds[i] - (99.9 + delay[key][i])) < 0.06)
		match key:
			"ice+f": ok = ok and state[0].has("crack") and not state[1].has("crack")
			"ice+a": ok = ok and state[1].get("chill", 0) == 0.35 and not state[2].has("chill")
			"earth+a": ok = ok and state[1].get("blind", 0) == 0.3 and not state[2].has("blind")
			"wind+w": ok = ok and ally == 540
			"wind+a": ok = ok and ready
			"earth+e": ok = ok and shells == [200.0, 100.0]   # 자기 대지 룬의 껍질(20%)이 더 세다
		_check(ok, "반응 %s %s 대기 %s 껍질 %s" % [Runes3D.reaction_name(key), lost, cds.map(func(c): return snappedf(c, 0.01)), shells])
	# 새 룬
	var fires := {}
	for id in ["spring", "volt", "cloud", "mirage", "avalanche", "eruption", "storm", "glass", "blackbolt", "typhoon"]:
		var b := _fight([id])
		b.party[0].hp = 500
		b.rune_fired.connect(func(rune, _s, _t): fires[rune] = true)
		b.enemies[3].hp = 2000
		_swing(b)
		b.step(0.2)
		var early := b.enemies.map(func(e): return RC.state(e).duplicate())
		var cds: Array = b.enemies.map(func(e): return snappedf(e.cd, 0.01))
		var hp: int = b.party[0].hp
		b._hit(b.enemies[0], b.party[0])
		var after: int = b.party[0].hp
		b.step(6.2)
		var lost: Array = b.enemies.map(func(e): return (2000 if e.slot == 3 else 1000) - int(e.hp))
		var ok := false
		match id:
			"spring": ok = hp == 550 and after == 540
			"volt": ok = lost == [100, 25, 25, 25]
			"cloud": ok = early.all(func(s): return s.has("weaken") == (s != early[3])) and after == 492
			"mirage": ok = early[0].has("lured") and after == 500
			"avalanche": ok = early.all(func(s): return s.has("down")) and cds == [100.8, 100.8, 100.8, 100.8]
			"eruption": ok = lost == [260, 120, 40, 40]
			"storm": ok = lost.reduce(func(s, v): return s + v) == 100 + 18 * 45 and lost[3] == 0
			"glass": ok = after == 500 and lost == [160, 60, 60, 60]
			"blackbolt": ok = lost == [100, 0, 0, 300]
			"typhoon": ok = lost == [200, 100, 100, 0]
		_check(ok, "%s 던전 %s 체력 %d→%d 대기 %s" % [Runes3D.DEFS[id].name, lost, hp, after, cds])
	_check(fires.size() >= 11, "새 룬이 모두 무대에 알려진다 %s" % [fires.keys()])
	# 치료사, 그리고 끈 상태
	for rune in ["f", "w", "a", "e"]:
		var b := DungeonPanelBattle.new()
		var healer := _unit([rune], 100)
		healer.healer = true
		b.setup([healer, _unit([], 100), _unit([], 100)], [_foe()], 5)
		for unit in b.party + b.enemies:
			unit.cd = 100.0
		b.party[1].hp = 100
		b.party[2].hp = 700
		b._party_act(b.party[0])
		var got: int = b.party[1].hp - 100
		if rune == "f":
			b._hit(b.party[1], b.enemies[0])
			b.step(1.05)
		_check(got > 0 and {"f": b.enemies[0].hp == 870, "w": b.party[2].hp == 700 + roundi(got * 0.5), "a": b.party[1].cd == 0.0, "e": RC.state(b.party[1]).get("shell", 0) == 80}[rune], "던전 치료사 %s" % Runes3D.DEFS[rune].name)
	Runes3D.Config.on = false
	var off := _fight(["f", "w"])
	off._cast(off.party[0], {"id": "t", "name": "시험", "element": "lightning", "power": 1.0, "cooldown": 1.0, "cd": 0.0, "targets": 1, "stun": 0.0, "slow": [], "burn": []})
	_check(off.enemies[0].burn_dps == 30 and off.enemies[0].slow == 0.75 and _hp(off)[1] == 1000, "끄면 던전 스킬에도 낀 룬이 모두 붙고 반응은 없다")
	Runes3D.Config.on = true
