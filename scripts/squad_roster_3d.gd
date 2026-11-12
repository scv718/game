extends Node
class_name SquadRoster3D

## 부대(2026-11-05). 기획(DESIGN_BRIEF 6장): 정예 용병(최대 5) / 부대장(일반 병사 통솔) / 일반 병사(부대 단위 운용).
## 프로토타입 규칙(조정 가능, 결정 기록에 남김):
## - 부대장은 낮에 골드 30으로 고용한다. 최대 수 = 1 + 주점 레벨(주점 업그레이드).
## - 부대 하나는 일반병 최대 SQUAD_SIZE명. 전체 일반병은 민가 상한(SquadCapacity)을 넘지 않는다.
## - 일반병은 민가에서 나오는 민병이다. 매일 아침 상한까지 자동으로 모인다(비용·버튼 없음).
## - 밤에 부대장과 일반병이 부대의 방어 구역으로 출전한다(MercenaryActor3D 재사용: 적의 공격 대상·사망 기록 동일).
## - 죽음은 영구다. 일반병·부대장 모두 사망 기록부에 남고 한 번 망령으로 돌아온다(기획 5장). 부대장이 죽으면 부대가 해산된다.
## - 장비점 레벨은 일반병 공격력, 잡화점 레벨은 일반병 체력을 올린다(핵심 건물 업그레이드).

const MERCENARY_SCENE := "res://scenes/mercenary_3d.tscn"
const SQUAD_SIZE := 6
const LEADER_COST := {"gold": 30}
const LEADER_NAMES := ["베른", "마르타", "카이", "리셀", "토르발", "에다", "브람", "실라"]
const LEADER_LOOKS := ["iron_vanguard", "fortress_guardian", "mountain_warder", "rustcloak_swordsman"]
const SOLDIER_LOOK := "polearm_lancer"
const LEADER_STATS := {"max_hp": 150, "attack_damage": 12}
const SOLDIER_STATS := {"max_hp": 80, "attack_damage": 8}

signal squads_changed

## [{id, name, zone, soldiers, leader: MercenaryData, look}]
var squads: Array = []
var _actors := {}
var _serial := 0
var _soldier_serial := 0


func _ready() -> void:
	name = "SquadRoster3D"
	add_to_group("squad_roster_3d")
	_time().phase_changed.connect(_on_phase_changed)
	_connect_commands.call_deferred()


func _connect_commands() -> void:
	var ui := get_tree().get_first_node_in_group("tactical_command_ui_3d")
	if ui != null and ui.has_signal("command_issued") and not ui.command_issued.is_connected(_on_command):
		ui.command_issued.connect(_on_command)


# ── 고용 ─────────────────────────────────────────────────────

static func _core_level(tree: SceneTree, core_type: String) -> int:
	for b in tree.get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == core_type:
			return int(b.get_meta("upgrade_level", 1)) if core_type != "inn" else b.get_level()
	return 1


func max_leaders() -> int:
	return 1 + _core_level(get_tree(), "tavern")


## 고용할 수 없으면 이유, 할 수 있으면 "".
func hire_block_reason() -> String:
	if _time().get_phase() != _time().Phase.DAY:
		return "낮에만 고용"
	if squads.size() >= max_leaders():
		return "부대장 최대 %d명 (주점 업그레이드로 늘어남)" % max_leaders()
	if _res().get_amount("gold") < int(LEADER_COST["gold"]):
		return "골드 %d 필요" % int(LEADER_COST["gold"])
	return ""


func hire_leader() -> Dictionary:
	if hire_block_reason() != "":
		return {}
	_res().spend("gold", int(LEADER_COST["gold"]))
	_serial += 1
	var squad_name: String = LEADER_NAMES[(_serial - 1) % LEADER_NAMES.size()]
	var leader := MercenaryData.new("squad_leader_d%d_%d" % [_time().get_day_number(), _serial], "부대장 " + squad_name)
	leader.max_hp = LEADER_STATS["max_hp"]
	leader.attack_damage = LEADER_STATS["attack_damage"]
	var squad := {"id": "squad_%d" % _serial, "name": squad_name + " 부대", "zone": MercenaryData.DefenseZone.WEST,
		"soldiers": 0, "leader": leader, "look": LEADER_LOOKS[(_serial - 1) % LEADER_LOOKS.size()]}
	squads.append(squad)
	muster()
	squads_changed.emit()
	return squad


func get_squad(squad_id: String) -> Dictionary:
	for s in squads:
		if s.id == squad_id:
			return s
	return {}


func set_zone(squad_id: String, zone: int) -> void:
	var squad := get_squad(squad_id)
	if squad.is_empty():
		return
	squad.zone = zone
	var roster := get_tree().get_first_node_in_group("mercenary_roster_3d")
	var rally: Vector3 = roster.get_rally_point_for_zone(zone) if roster != null else Vector3.ZERO
	for actor in _actors.get(squad_id, []):
		if is_instance_valid(actor) and actor.has_method("set_defense_zone"):
			actor.set_defense_zone(zone, rally)
	squads_changed.emit()


# ── 병력 ─────────────────────────────────────────────────────

func total_soldiers() -> int:
	var n := 0
	for s in squads:
		n += int(s.soldiers)
	return n


## 아침 소집: 민가 상한까지 일반병을 부대에 나눠 채운다(비용 없음). 감시탑에 오른 일반병은 먼저 뺀다.
func muster() -> void:
	var available := SquadCapacity.soldier_cap(get_tree()) - WatchTower3D.total_soldiers(get_tree())
	for s in squads:
		s.soldiers = mini(SQUAD_SIZE, available)
		available -= int(s.soldiers)
	squads_changed.emit()


## 아침 세금: 밤을 버틴(무너지지 않은) 민가 1채당 골드 TAX_PER_HOUSE. 골드를 얻는 기본 수단이다.
const TAX_PER_HOUSE := 5

func collect_tax() -> int:
	var gold := SquadCapacity.house_count(get_tree()) * TAX_PER_HOUSE
	if gold > 0:
		_res().add("gold", gold)
	return gold


func soldier_stats() -> Dictionary:
	return {
		"max_hp": SOLDIER_STATS["max_hp"] + 15 * (_core_level(get_tree(), "grocery") - 1),
		"attack_damage": SOLDIER_STATS["attack_damage"] + 2 * (_core_level(get_tree(), "equipment") - 1),
	}


# ── 밤 출전 ──────────────────────────────────────────────────

func _on_phase_changed(phase: int, _day: int) -> void:
	if phase == _time().Phase.NIGHT:
		spawn_night()
	else:
		_despawn()
		collect_tax()
		muster()


func spawn_night() -> int:
	var world := get_tree().get_first_node_in_group("world3d")
	var roster := get_tree().get_first_node_in_group("mercenary_roster_3d")
	if world == null or roster == null:
		return 0
	var scene: PackedScene = load(MERCENARY_SCENE)
	var spawned := 0
	for s in squads:
		if _actors.has(s.id):
			continue
		var rally: Vector3 = roster.get_rally_point_for_zone(s.zone, world)
		var list: Array = []
		var leader: MercenaryData = s.leader
		leader.set_defense_zone(s.zone)
		list.append(_spawn(scene, world, leader, s.look, rally, s.id, true))
		var stats := soldier_stats()
		for i in int(s.soldiers):
			_soldier_serial += 1
			var soldier := MercenaryData.new("squad_soldier_d%d_%d" % [_time().get_day_number(), _soldier_serial], "%s 병사" % s.name)
			soldier.max_hp = stats.max_hp
			soldier.attack_damage = stats.attack_damage
			soldier.set_defense_zone(s.zone)
			var a := TAU * i / maxf(1.0, float(s.soldiers))
			list.append(_spawn(scene, world, soldier, SOLDIER_LOOK, rally + Vector3(cos(a), 0, sin(a)) * 2.4, s.id, false))
		_actors[s.id] = list
		spawned += list.size()
	return spawned


func _spawn(scene: PackedScene, world: Node, data: MercenaryData, look: String, pos: Vector3, squad_id: String, is_leader: bool) -> Node:
	var actor := scene.instantiate() as MercenaryActor3D
	actor.merc_data = data
	actor.model_look = look
	actor.position = pos
	actor.defense_point = pos
	actor.add_to_group("squad_actors_3d")
	actor.set_meta("squad_id", squad_id)
	actor.set_meta("squad_leader", is_leader)
	world.add_child(actor)
	actor.died.connect(_on_actor_died.bind(squad_id, is_leader))
	return actor


func _on_actor_died(actor: Node, squad_id: String, is_leader: bool) -> void:
	var squad := get_squad(squad_id)
	if squad.is_empty():
		return
	(_actors.get(squad_id, []) as Array).erase(actor)
	if is_leader:
		# 부대장 영구 사망: 부대 해산. 남은 병사는 이 밤은 싸우고 아침에 민가로 돌아간다.
		squads.erase(squad)
	else:
		squad.soldiers = maxi(0, int(squad.soldiers) - 1)
	squads_changed.emit()


func _despawn() -> void:
	for id in _actors:
		for actor in _actors[id]:
			if is_instance_valid(actor):
				actor.queue_free()
	_actors.clear()


func get_actors(squad_id: String) -> Array:
	return (_actors.get(squad_id, []) as Array).filter(func(a): return is_instance_valid(a))


# ── 명령 ─────────────────────────────────────────────────────

func _on_command(command: int, _arg: Variant) -> void:
	var roster := get_tree().get_first_node_in_group("mercenary_roster_3d")
	for id in _actors:
		if command == TacticalCommandUI.Command.RETREAT and roster != null:
			roster.retreat_actors(get_actors(id))
			continue
		for actor in get_actors(id):
			if command == TacticalCommandUI.Command.REGROUP:
				actor.regroup()


func command_squad(squad_id: String, retreating: bool) -> void:
	var roster := get_tree().get_first_node_in_group("mercenary_roster_3d")
	if retreating and roster != null:
		roster.retreat_actors(get_actors(squad_id))
		return
	for actor in get_actors(squad_id):
		actor.regroup()


func _time() -> Node:
	return get_node("/root/GameTime")


func _res() -> Node:
	return get_node("/root/VillageResources")
