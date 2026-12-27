extends SceneTree
## 실제 던전 무대의 수명과 음향 경로. 예고 중 패널을 닫아도 원정 전투는 진행된다.

const Ward = preload("res://scripts/dungeon_ward_omen_seal.gd")
const LOOKS := ["m3_knight","polearm_lancer","moon_selene"]
var checks := 0
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, title: String) -> void:
	checks += 1
	if not ok:
		errors += 1
	print(("PASS " if ok else "FAIL ") + title)

func _battle(trial: bool) -> DungeonPanelBattle:
	var b := DungeonPanelBattle.new()
	var party := []
	for i in LOOKS.size():
		var id := "omen_test_" + str(i)
		MercSprite3D.assign_look(id, LOOKS[i])
		party.append({"merc_id":id,"name":id,"hp":48 if i==0 else 100,"max_hp":100,
			"dmg":10,"interval":1.0,"ranged":i==2,"front":i!=2,"potions":[],
			"skills":[Ward.skill()] if trial and i==2 else []})
	b.setup(party,[{"name":"기수","hp":540,"dmg":20,"interval":1.4,"kind":"warden","ranged":true,
		"special":{"name":"심판","first":0.0,"windup":0.65,"cooldown":4.5,"power":1.0,"all":true}}],14)
	b.enemies[0].cd=0.01
	for u in b.party:
		u.cd=0.2 if u.slot==2 else 2.0
	return b

func _open(b: DungeonPanelBattle) -> SubViewportContainer:
	var panel: SubViewportContainer=load("res://scripts/dungeon_battle_stage.gd").new()
	root.add_child(panel)
	panel.size=Vector2(1008,282)
	panel.setup(b,"ne_ruins","",true)
	return panel

func _sounds() -> Array:
	return root.get_node("AudioManager")._one_shots.filter(func(p):
		return is_instance_valid(p) and p.stream.resource_name=="ward_omen_break")

func _run() -> void:
	var ordinary := _battle(false)
	var panel := _open(ordinary)
	await process_frame
	_expect(not panel._arena.has_node("WardOmenSeal"),"일반 전투에서는 전용 노드 미생성")
	var standard: Node3D=panel._actors.party[2].model.weapon_hand
	_expect(standard.get_child(0).visible and not standard.has_node("ForkedStaff"),"일반 리그 장비 보존")
	panel.queue_free()
	await process_frame
	var b := _battle(true)
	panel = _open(b)
	await process_frame
	var fx: Node3D=panel._arena.get_node("WardOmenSeal")
	var kit: Dictionary=fx._kit[2]
	_expect(kit.has("plate") and kit.plate.get_parent() is BoneAttachment3D,"실제 허리 본의 패찰")
	var grip: Node3D=kit.model.weapon_hand
	_expect(grip.has_node("ForkedStaff") and not grip.get_child(0).visible,"시전자 한 명의 세 갈래 지팡이")
	_expect(kit.spark.get_parent().global_position.distance_to(grip.global_position)<0.001,"손과 손잡이 일치")
	b.step(0.02)
	await process_frame
	_expect(panel._actors.enemy[0].omen.discs.size()==3,"기존 예고 세 개 유지")
	_expect(kit.preparing and b.wards.active().is_empty(),"마법사 차례 전에 자세만 준비")
	b.step(0.19)
	await process_frame
	var serial: int=b.wards.active()[0].id
	var holder: Node3D=fx._live[serial].root
	var victim: Node3D=panel._actors.party[0].actor
	_expect(holder.get_parent()==victim and fx._live.size()==1,"한 명의 실제 몸 옆에 고정")
	_expect(kit.spark.visible and panel._actors.enemy[0].omen.discs.size()==3,"지팡이 표식과 적의 다중 예고 동시 유지")
	_expect(_sounds().is_empty() and panel._actors.party[0].hurt==null,"설치에는 파열음·아군 피격 없음")
	var initial: Vector3=holder.global_position
	victim.position.x+=3.0
	_expect(holder.global_position.is_equal_approx(initial+Vector3.RIGHT*3.0),"돌진 중 대원을 추적")
	var age: float=fx._live[serial].age
	b.step(0.0)
	await process_frame
	_expect(is_equal_approx(fx._live[serial].age,age),"전투 시간이 멈추면 인장도 정지")
	panel.queue_free()
	await process_frame
	_expect(not is_instance_valid(holder) and not is_instance_valid(fx),"닫은 패널의 표시와 연결 정리")
	_expect(b.wards.active().size()==1,"계속 진행 중인 원정의 판정은 유지")
	panel = _open(b)
	await process_frame
	fx=panel._arena.get_node("WardOmenSeal")
	_expect(fx._live.size()==1 and fx._live.has(serial) and _sounds().is_empty(),"다시 열면 인장만 복원")
	b.enemies[0].cd = 0.01
	b.step(0.02)
	var part: Dictionary = fx._live[serial]
	_expect(b.party[0].hp==35 and part.broken and part.flash.visible,"피해 프레임에 두 조각으로 전환")
	_expect(_sounds().size()==1 and _sounds()[0].bus==&"SFX","같은 프레임에 SFX 한 번")
	await process_frame
	b.step(0.02)
	await process_frame
	holder=part.root
	initial=holder.global_position
	panel._actors.party[0].actor.position.x+=3.0
	_expect(holder.global_position.is_equal_approx(initial),"파편은 복귀하는 대원을 따라가지 않음")
	b.step(0.25)
	await process_frame
	await process_frame
	_expect(fx._live.is_empty() and not is_instance_valid(holder),"짧은 잔상 정리")
	panel.queue_free()
	await process_frame
	for reason in ["dodge","absorb","aborted","hidden","removed"]:
		b = _battle(true)
		panel = _open(b)
		b.step(0.02)
		b.step(0.19)
		await process_frame
		match reason:
			"dodge": b.party[0].rune_state={"veil":true}
			"absorb": b.party[0].rune_state={"shell":20}
			"aborted": b.enemies[0].charge.clear()
			"hidden": panel.hide()
			"removed":
				panel.queue_free()
				await process_frame
		var count:=_sounds().size()
		b.enemies[0].cd=0.01
		if reason=="aborted":
			b.enemies[0].cd=0.5
		b.step(0.02)
		_expect(_sounds().size()==count and b.wards.active().is_empty(),reason+" · 재생·중복 없이 종료")
		if is_instance_valid(panel):
			panel.queue_free()
			await process_frame
	var released: WeakRef=weakref(b)
	b=null
	await process_frame
	_expect(released.get_ref()==null,"마지막 전투 참조 해제")
	print("RESULT ward_omen_stage %d/%d" % [checks-errors,checks])
	quit(0 if errors==0 else 1)
