extends Node
class_name MercenaryHireSync3D

## TASK-3D-INT-001-2 주점 고용 → 3D MercenaryRoster 동기화 bridge.
## TavernRecruitmentUI는 차원 중립 UI로서 고용 MercenaryData를 autoload
## MercenaryRoster(2D combat autoload)에 기록한다. 3D Main World에서 실제 NIGHT
## spawn을 수행하는 주체는 MercenaryRoster3D(scene 노드)이므로, 이 노드가 고용
## 데이터를 id 기준으로 3D roster로 이월한다(UI/2D autoload 무수정, INT 소유 wiring).
##
## - 같은 MercenaryData "참조"를 이월한다(copy 아님). 따라서 여관 UI의 방어 구역
##   변경(m.set_defense_zone)과 사망(alive=false) 상태가 양쪽 roster에서 항상
##   일치하고, DeathLedger/despawn 규약도 단일 데이터 소스로 유지된다.
## - 중복 이월은 MercenaryRoster3D.add_mercenary의 id 중복 거부로 멱등하게 차단된다.
## - phase_changed(NIGHT) 시점에는 반드시 이 노드가 먼저 동기화되어야 spawn이
##   고용분을 포함한다. signal dispatch 순서 = connect 순서(트리 선언 순서)이므로
##   main_3d.tscn에서 MercenaryRoster3D보다 먼저 배치한다.
## - INT-001-3(2D runtime cleanup)에서 autoload MercenaryRoster가 제거될 경우
##   이 bridge도 함께 정리 대상이다(소스 부재 시 안전 no-op).

var _source: Node = null
var _target: Node = null


func _ready() -> void:
	ElementSkills3D.warm_up.call_deferred(get_tree())  # 첫 스킬 발동 끊김 방지(그림·셰이더 미리 만들기). 장면을 바로 켜면 뿌리가 바빠 지금은 못 붙인다
	_source = get_node_or_null("/root/MercenaryRoster")
	_target = get_tree().get_first_node_in_group("mercenary_roster_3d")
	if _target == null:
		# scene 자식 간 ready 순서상 target이 늦게 준비되는 경우를 위한 지연 조회.
		_target_ready.call_deferred()
	if _source != null and _source.has_signal("mercenaries_changed") \
			and not _source.mercenaries_changed.is_connected(_sync):
		_source.mercenaries_changed.connect(_sync)
	GameTime.phase_changed.connect(_on_phase_changed)
	# 실제 게임 실행(테스트 SceneTree 스크립트가 아닌 경우)의 새 게임에만 기본 병사를 준다.
	# 저장 불러오기로 다시 띄운 경우에는 저장된 용병·골드를 쓰므로 주지 않는다.
	if get_tree().get_script() == null and not SaveGame3D.has_pending_load():
		# 새 게임마다 여관 후보가 달라지도록 게임 난수를 정한다(저장에 실림).
		MercCandidates.game_seed = randi() % 1000000 + 1
		# 이전 게임(같은 실행에서 타이틀로 돌아온 경우)의 고용 기록을 비운다.
		MercSprite3D.assigned_looks.clear()
		MercCandidates.hired_grades.clear()
		grant_starting_soldiers.call_deferred()
		_grant_starting_workers_when_ready.call_deferred()


## 새 게임 기본 병사: [id, 이름]. 여관 1레벨 용병 한도(4) 안에서 2명을 주고 2자리는 고용용으로 남긴다.
const STARTING_GOLD := 30
const STARTERS := [["starter_1"], ["starter_2"]]

## 1일차이고 고용된 용병이 하나도 없을 때만 기본 병사를 고용 경로(autoload roster)에 넣는다.
## 서쪽(기본 습격 방향) 방어 구역에 배치한다. 반복 호출은 멱등.
func grant_starting_soldiers() -> int:
	if _source == null or not is_instance_valid(_source) or not _source.get_mercenaries().is_empty():
		return 0
	if GameTime.get_day_number() > 1:
		return 0
	var added := 0
	# 2026-11-15: 시작 용병을 창병 고정에서 무작위(직업·외형·이름)로. 등급은 일반.
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var used_looks := {}
	for entry in STARTERS:
		var merc_class: int = MercCandidates._roll_class(rng)
		# 직업에 맞는 외형에서 고른다(주점 후보와 같은 규칙, 검사 = 다른 직업 외형을 뺀 나머지)
		var class_looks: Array = MercCandidates.looks_for_class(merc_class)
		if merc_class == MercenaryData.MercClass.MAGE:
			class_looks = class_looks.filter(func(l): return MercCandidates.look_fits_grade(l, "common"))
		var looks: Array = class_looks.filter(func(l): return not used_looks.has(l))
		if looks.is_empty():
			looks = class_looks
		var look: String = looks[rng.randi() % looks.size()]
		used_looks[look] = true
		var stats: Array = MercCandidates.GRADE_STATS["common"]
		var soldier := MercCandidates.to_mercenary({
			"id": entry[0], "name": MercCandidates.name_of_look(look), "merc_class": merc_class, "look": look,
			"max_hp": MercenaryData.class_hp(merc_class, stats[0], MercCandidates.RANGED_HP), "attack_damage": stats[1]})
		soldier.set_meta("grade", "common")
		soldier.set_defense_zone(MercenaryData.DefenseZone.WEST)
		if _source.add_mercenary(soldier):
			added += 1
	# 새 게임 시작 골드(2026-11-05 밸런스. 부대장 고용은 2026-11-17에 없어졌고 정예·건설에 쓴다).
	if added > 0:
		get_node("/root/VillageResources").add("gold", STARTING_GOLD)
	_sync()
	return added


## 새 게임 기본 일꾼(2026-11-19, 사용자: "채광·벌목꾼은 하나씩 디폴트로"): 채석장에 광부 1, 벌목장에 벌목꾼 1.
## 일꾼이 하나도 없을 때만 준다(불러오기·반복 호출에는 아무것도 안 함). 준 인원 수를 돌려준다.
func grant_starting_workers() -> int:
	var roster := get_node_or_null("/root/WorkerRoster")
	if roster == null or roster.get_count() > 0 or GameTime.get_day_number() > 1:
		return 0
	var sites := preload("res://scripts/medieval_quarry_site_3d.gd")
	var added := 0
	for kind in ["quarry", "lumber"]:
		if sites.grant_starter(sites.find_site(get_tree(), kind)):
			added += 1
	return added


## 채석장·벌목장은 월드가 다 만들어진 뒤에 생기므로 잠깐 기다렸다가 준다.
func _grant_starting_workers_when_ready() -> void:
	var sites := preload("res://scripts/medieval_quarry_site_3d.gd")
	for i in 300:
		if sites.find_site(get_tree(), "quarry") != null and sites.find_site(get_tree(), "lumber") != null:
			break
		await get_tree().process_frame
	grant_starting_workers()


func _target_ready() -> void:
	_target = get_tree().get_first_node_in_group("mercenary_roster_3d")


func _on_phase_changed(phase: int, _day_number: int) -> void:
	if phase == GameTime.Phase.NIGHT:
		_sync()


## source(주점 UI가 기록하는 autoload)의 고용분을 target(3D roster)으로 이월한다.
## source/target 부재(freed) 시 안전 no-op. 반복 호출은 멱등(id 중복 거부).
func _sync() -> void:
	if _source == null or not is_instance_valid(_source):
		return
	if _target == null or not is_instance_valid(_target):
		return
	if not _source.has_method("get_mercenaries") \
			or not _target.has_method("add_mercenary"):
		return
	for m in _source.get_mercenaries():
		_target.add_mercenary(m)
