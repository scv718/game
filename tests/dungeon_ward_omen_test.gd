extends SceneTree

## Dungeon-only trial. Combat steps drive targeting, casting and release. A direct release is
## used only to isolate exceptional paths that cannot be scheduled through an expedition.
const Ward = preload("res://scripts/dungeon_ward_omen_seal.gd")
var checks := 0
var failures := 0
var casts := []
var discharges := []
var cancelled := []
var signals_seen := []

func _initialize() -> void:
	_run.call_deferred()

func _expect(test: bool, text: String) -> void:
	checks += 1
	if not test:
		failures += 1
		printerr("FAIL ", text)
	else:
		print("PASS ", text)

func _unit(index: int) -> Dictionary:
	return {"merc_id": "test_" + str(index), "name": "용병" + str(index),
		"hp": [60, 42, 100, 100][index], "max_hp": [180, 100, 100, 100][index],
		"front": index<2, "dmg": 10, "interval": 1.0, "ranged": index>=2, "potions": [], "runes": [],
		"skills": [Ward.skill()] if index>=2 else []}

func _foe() -> Dictionary:
	return {"name": "문지기", "hp": 1000, "dmg": 20, "interval": 2.0, "ranged": true,
		"special": {"name": "예고", "windup": 0.7, "all": true, "first": 0.0, "power": 1.0, "cooldown": 9.0}}

func _arena(mages := 1, foes := 1) -> DungeonPanelBattle:
	casts.clear()
	discharges.clear()
	cancelled.clear()
	signals_seen.clear()
	var b := DungeonPanelBattle.new()
	b.setup(range(2+mages).map(_unit), range(foes).map(func(_i):return _foe()), 31)
	b.wards.resolved.connect(func(m: Dictionary, raw: int, reduced: int):
		discharges.append([m.id, m.target.slot, raw, reduced, m.target.hp]))
	b.wards.cancelled.connect(func(id: int): cancelled.append(id))
	b.skill_cast.connect(func(c: Dictionary, s: Dictionary, targets: Array):
		if s.get("id","") == Ward.ID:
			casts.append([c.slot, targets[0].slot])
		signals_seen.append([c.side, c.slot, s.name]))
	for a in b.party:
		a.cd = 5.0
	for e in b.enemies:
		e.cd = 0.01
	return b

func _armed() -> DungeonPanelBattle:
	var b := _arena()
	b.party[2].cd = 0.08
	b.step(0.02)   # 적이 예고한 뒤 다음 아군 처리 틱으로 진행
	b.step(0.08)
	return b

func _order() -> void:
	var b := _arena()
	var mage: Dictionary = b.party[2]
	var boss: Dictionary = b.enemies[0]
	boss.cd = 0.12
	mage.cd = 0.015
	b.step(0.05)
	_expect(boss.hp==990 and casts.is_empty() and mage.skills[0].cd==0.0, "예고 전 일반 공격과 대기 보존")
	b.step(0.08)
	var before: float = boss.cd
	_expect(boss.charge.size()==3 and b.wards.active().is_empty(), "예고가 시작되어도 공격 차례까지 기다림")
	_expect(b.next_skill(2).is_empty() and not b.use_skill(2), "시험 전용 자동 슬롯으로 즉시 시전 우회 금지")
	mage.cd = 0.02
	b.step(0.03)
	_expect(casts==[[2,0]] and b.wards.active().size()==1, "절대 체력 42보다 60/180이 우선")
	_expect(is_equal_approx(mage.cd,1.0) and is_equal_approx(mage.skills[0].cd,14.0), "한 차례 소모, 재사용 14초")
	_expect(is_equal_approx(boss.cd,before-0.03) and boss.hp==990, "특수기 시각과 포기한 평타")
	b.step(0.0)
	_expect(is_equal_approx(mage.skills[0].cd,14.0) and b.wards.active().size()==1, "정지 중 표식과 시계 유지")
	boss.cd = 0.02
	b.step(0.03)
	_expect(b.party.map(func(p):return p.hp)==[47,22,80], "지정 대원에게 13, 나머지는 20")
	_expect(discharges.size()==1 and discharges[0].slice(1)==[0,20,13,47], "체력 기록 직후 감경 신호 한 번")
	_expect(b.wards.active().is_empty() and cancelled.is_empty(), "성공한 표식 소모")
	_expect(signals_seen==[["party",2,"봉문 인장"],["enemy",0,"예고"]], "적 발동 신호와 순서")
	b._hit(boss,b.party[0])
	_expect(b.party[0].hp==27 and discharges.size()==1, "후속 평타에 이월 없음")
	boss.special_left=0.0
	boss.cd=0.01
	b.step(0.02)
	mage.cd=0.01
	b.step(0.02)
	_expect(casts.size()==1 and boss.hp==980 and b.wards.active().is_empty(),"재사용 중 다음 예고는 평타")
	b._release_special(boss)
	_expect(b.party[0].hp==7 and discharges.size()==1,"다음 특수기에는 일반 피해")

func _targeting() -> void:
	var b := _arena()
	b.party[2].cd = 0.01
	b.step(0.1)
	_expect(casts.is_empty() and b.enemies[0].hp==990 and b.enemies[0].charge.size()==3,
		"같은 틱에 적이 예고할 예정이라도 아군 차례에는 아직 평타")
	b = _arena()
	var e: Dictionary = b.enemies[0]
	e.special.all = false
	b.party[2].cd = 0.09
	b.step(0.02)   # 적이 예고한 뒤 다음 아군 처리 틱으로 진행
	b.step(0.08)
	_expect(e.charge.size()==1 and casts.is_empty() and e.hp==990, "단일 예고는 평타")
	b = _arena()
	e = b.enemies[0]
	e.charge = [b.party[0], b.party[0], b.party[1]]
	b.party[1].alive = false
	b.party[1].hp = 0
	b.party[2].cd = 0.02
	e.cd = 0.5
	b.step(0.03)
	_expect(casts.is_empty() and e.hp==990, "같은 대원 중복과 사망자는 인원에서 제외")
	b = _arena()
	e = b.enemies[0]
	b.party[1].hp = 100
	b.party[1].max_hp = 300
	e.charge = [b.party[2], b.party[1], b.party[0]]
	e.cd = 0.5
	b.party[2].cd = 0.05
	b.step(0.06)
	_expect(casts==[[2,0]], "동률은 예고 순서와 무관하게 낮은 슬롯")
	b.party[1].hp = 1
	b._release_special(e)
	_expect(b.party[0].hp==47 and not b.party[1].alive, "표식 뒤에 더 위급한 대원이 생겨도 대상 유지")
	b = _arena()
	b.party[2].hp = 20
	b.party[2].cd = 0.08
	b.step(0.02)   # 적이 예고한 뒤 다음 아군 처리 틱으로 진행
	b.step(0.08)
	_expect(casts==[[2,2]], "시전자 자신도 위협 대상")
	b = _arena()
	b.party[0].hp = 2
	b.enemies[0].charge = [b.party[2],b.party[1]]
	b.enemies[0].cd = 0.9
	b.party[2].cd = 0.01
	b.step(0.02)
	_expect(casts==[[2,1]], "예고 밖의 더 위험한 대원은 제외")
	b = _arena()
	var other := {"id":"test_hit", "name":"보통 기술", "kind":"shot", "element":"water", "power":1.4,
		"cd":0.0,"cooldown":4.0,"targets":1,"stun":0.0,"slow":[],"burn":[]}
	b.party[2].skills.append(other)
	b.party[2].cd = 0.01
	b.step(0.02)
	_expect(b.enemies[0].hp==986 and casts.is_empty() and is_equal_approx(other.cd,4.0), "무효 예고는 다음 준비 기술")
	other.cd = 0.0
	_expect(b.next_skill(2).id=="test_hit" and b.use_skill(2) and b.enemies[0].hp==972,
		"기존 수동 스킬과 버튼의 동작 유지")
	_expect(b.party[2].skills[0].cd==0.0, "대체 행동으로 인장 대기를 소모하지 않음")


func _collisions() -> void:
	var b := _arena(2)
	for i in [2,3]:
		b.party[i].cd = 0.08
	b.step(0.02)   # 적이 예고한 뒤 다음 아군 처리 틱으로 진행
	b.step(0.08)
	_expect(casts==[[2,0]] and b.wards.active().size()==1, "같은 틱 두 시전자는 한 예고를 나눠 쓰지 않음")
	_expect(b.enemies[0].hp==990 and b.party[3].skills[0].cd==0.0, "두 번째 시전자의 평타와 인장 대기 보존")
	b._release_special(b.enemies[0])
	_expect(discharges.size()==1 and b.party[0].hp==47, "같은 예고에 감경 중첩 금지")
	b = _arena(2,2)
	b.step(0.02)
	b.enemies[1].cd = 0.2
	b.party[2].cd = 0.01
	b.step(0.02)
	_expect(b.wards.active()[0].enemy.slot==1, "위협 대상이 같으면 더 빠른 적 예고를 우선")
	b._release_special(b.enemies[0])
	_expect(b.party[0].hp==40 and b.wards.active().size()==1, "다른 적의 같은 이름 특수기는 감경하지 않음")
	b._release_special(b.enemies[1])
	_expect(b.party[0].hp==27 and discharges.size()==1, "연결된 특수기에만 적용")
	b = _arena(2,2)
	b.party[2].cd = 0.09
	b.party[3].cd = 0.09
	b.step(0.02)   # 적이 예고한 뒤 다음 아군 처리 틱으로 진행
	b.step(0.08)
	_expect(casts.size()==2 and b.wards.active().size()==2, "동시 예고 두 개는 서로 다른 행동")
	b.enemies[0].cd = 0.01
	b.enemies[1].cd = 0.01
	b.step(0.02)
	_expect(b.party[0].hp==34 and discharges.size()==2 and discharges[0][0]!=discharges[1][0],
		"같은 틱에 두 예고를 풀어도 각 행동당 한 번")
	b = _armed()
	b.enemies[0].charge.append(b.party[0])
	b._release_special(b.enemies[0])
	_expect(b.party[0].hp==27 and discharges.size()==1, "동일 대원의 중복 피해는 첫 건만 감경")


func _exceptions() -> void:
	for kind in ["dodge", "blind", "absorbed", "rounding", "overkill"]:
		var b := _armed()
		var e: Dictionary = b.enemies[0]
		var p: Dictionary = b.party[0]
		var hp := 60
		match kind:
			"dodge": p.rune_state = {"veil":true}
			"blind": e.rune_state = {"blind":1.0}
			"absorbed": p.rune_state = {"shell":20}
			"rounding":
				e.dmg = 1
				hp = 59
			"overkill":
				p.hp = 4
				hp = 0
		b._release_special(e)
		_expect(p.hp==hp and discharges.is_empty() and cancelled.size()==1 and b.wards.active().is_empty(),
			"%s · 실제 절약 없으면 파열 없음" % kind)
		if p.alive:
			p.rune_state = {}
			e.rune_state = {}
			e.dmg = 20
			b._hit(e,p)
			_expect(p.hp==hp-20, "%s · 다음 직접 타격은 원래 피해" % kind)
	var b := _armed()
	var e: Dictionary = b.enemies[0]
	var p: Dictionary = b.party[0]
	p.armor = 0.75
	p.rune_state = {"shell":5}
	b._release_special(e)
	_expect(p.hp==53 and not p.rune_state.has("shell") and discharges[0].slice(2)==[10,7,53],
		"방어·보호막을 적용한 10 피해를 7로 반올림")
	b = _armed()
	e = b.enemies[0]
	p = b.party[0]
	b._damage(e,p,3,"화상")
	b._damage(e,p,4,"룬")
	b._hit(e,p)
	_expect(p.hp==33 and b.wards.active().size()==1, "같은 적의 화상·룬·평타 제외")
	b._release_special(e)
	_expect(p.hp==20 and discharges.size()==1, "부가 피해 후 특수기 감경")
	b = _armed()
	b.party[0].potions = ["healing_potion"]
	b._release_special(b.enemies[0])
	_expect(b.party[0].hp==77 and b.potions_used==1 and discharges[0][-1]==47,
		"포션 직전의 체력 변화에 신호를 보내고 포션은 원래대로 사용")

func _removal() -> void:
	for reason in ["lost","dead","cleared","replaced","new_def","different_targets","finished"]:
		var b := _armed()
		var e: Dictionary = b.enemies[0]
		var p: Dictionary = b.party[0]
		match reason:
			"lost":
				p.hp = 0
				p.alive = false
			"dead":
				e.hp = 0
				e.alive = false
			"cleared": e.charge.clear()
			"replaced": e.charge = e.charge.duplicate()
			"new_def": e.special = e.special.duplicate()
			"different_targets": e.charge.remove_at(0)
			"finished": b.elapsed = DungeonPanelBattle.MAX_TIME
		b.step(0.01)
		_expect(cancelled.size()==1 and discharges.is_empty() and b.wards.active().is_empty(), "%s · 정리" % reason)
		if not b.is_over():
			e.charge = [b.party[1],b.party[2]]
			b._release_special(e)
			_expect(b.party[1].hp==22 and b.party[2].hp==80 and discharges.is_empty(), "%s · 다음 행동 보호 금지" % reason)
	var b := _arena(2)
	b.party[2].cd = 0.08
	b.step(0.02)   # 적이 예고한 뒤 다음 아군 처리 틱으로 진행
	b.step(0.08)
	b.party[0].alive = false
	b.party[0].hp = 0
	b.party[3].cd = 0.01
	b.step(0.02)
	_expect(casts.size()==1 and b.party[3].skills[0].cd==0.0, "표적이 쓰러져도 같은 예고를 다시 덮지 않음")
	b.enemies[0].charge = [b.party[1], b.party[2]]
	b.party[3].cd = 0.01
	b.step(0.02)
	_expect(casts.size()==2 and casts[1]==[3,1], "새 예고는 다시 선택 가능")
	b.setup([_unit(0),_unit(1),_unit(2)],[_foe()],49)
	_expect(b.wards.active().is_empty() and cancelled.size()==2, "전투 재설정 시 폐기")
	b = _armed()
	for q in [b.party[1],b.party[2]]:
		q.hp = 0
		q.alive = false
	b._release_special(b.enemies[0])
	_expect(b.party[0].hp==47, "시전 뒤 다른 대원은 쓰러져도 이미 보호한 대상은 유지")


func _status() -> void:
	var b := _armed()
	var e: Dictionary = b.enemies[0]
	e.special.merge({"stun":0.3, "slow":[0.5,1.2], "burn":[0.2,2.0], "drain":0.5})
	e.hp = 700
	var waits := b.party.map(func(p):return p.cd)
	b._release_special(e)
	for u in b.party:
		_expect(is_equal_approx(u.cd,waits[u.slot]+0.3) and is_equal_approx(u.slow,0.5)
			and is_equal_approx(u.slow_left,1.2) and u.burn_dps==4, "기절·둔화·화상 보존 %d" % u.slot)
	_expect(e.hp==727, "흡혈은 기존 규칙대로 실제 잃은 체력에 비례")
	_expect(is_equal_approx(e.special_left,9.0) and e.charge.is_empty(), "적 재사용·예고 해제 유지")
	b = _armed()
	e = b.enemies[0]
	e.cd = 1.65
	var remaining: float = b.party[2].skills[0].cd
	b.step(1.0)
	_expect(is_equal_approx(b.party[2].skills[0].cd,remaining-1.0)
		and b.wards.active().size()==1, "적의 준비가 길어지면 예고가 끝날 때까지 유지")
	b.step(0.68)
	_expect(b.wards.active().is_empty() and discharges.size()==1, "지연된 예고도 한 번 소모")


func _run() -> void:
	_order()
	_targeting()
	_collisions()
	_exceptions()
	_removal()
	_status()
	print("RESULT ward_omen_seal %d/%d" % [checks-failures,checks])
	quit(1 if failures else 0)
