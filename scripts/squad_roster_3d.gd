extends Node
class_name SquadRoster3D

## 부대(2026-11-05, 2026-11-17 개편). 기획(DESIGN_BRIEF 6장): 정예 용병(최대 5) / 부대장 / 일반 병사(부대 단위 운용).
## 2026-11-17 사용자 결정: 정예 용병은 5명(개별 지휘)이고, 5명을 넘는 용병은 부대에 부대장으로 넣는다.
##   "용병 고용은 할수록 늘어나는데 티어 낮은 용병이 버려지지 않게" 하려는 것. 부대장을 따로 고용하지 않는다.
## - 일반병은 훈련장에서 길러 낸 민병이다. 훈련장 상한(SquadCapacity)에서 감시탑 병사를 뺀 만큼 자동으로 모인다(2026-12-12, 민가와 무관).
## - 일반병은 부대장 없이도 SQUAD_SIZE명씩 부대로 묶여 밤에 부대의 방어 구역으로 출전한다.
## - 부대장이 아닌 용병 중 등급·레벨 순 상위 ELITE_SLOTS명이 정예다. 나머지(대기)는 부대장 없는 부대에 자동으로 들어간다.
##   부대 창에서 어떤 용병이든 부대장으로 바꿔 넣을 수 있다(정예를 넣으면 대기 중 가장 높은 용병이 정예 자리로 올라간다).
##   부대장도 없고 정예 자리도 없는 용병은 대기하며 밤에 출전하지 않는다(훈련장을 올려 부대를 늘리면 들어간다).
## - 부대장 효과는 용병 등급별(GRADE_BONUS)로 병사 체력·공격을 올리고, 주점 레벨마다 더 커진다. 부대장은 자기 스킬로 싸우고 부대 방향을 따른다.
## - 부대장이 죽으면 부대는 남고 부대장 자리만 빈다(용병 죽음은 원래대로 영구). 다음 소집 때 대기 용병이 들어온다.
## - 일반병 죽음도 영구이며 사망 기록부에 남는다. 다음 아침 훈련장 상한까지 다시 모인다.
## - 장비점 레벨은 일반병 공격력, 잡화점 레벨은 일반병 체력, 주점 레벨은 부대장 효과를 올린다.

const MERCENARY_SCENE := "res://scenes/mercenary_3d.tscn"
const SQUAD_SIZE := 6
const SOLDIER_LOOK := "polearm_lancer"
## 2026-11-16 사용자 선택: 일반병 전용 그림(창병 후보 1번, 궁병 후보 12번, D:/game-art/mercs_ai/pixellab/militia_*).
## 일반병 3명 중 1명이 궁병(원거리, MercClass.ARCHER)이다. 모델과 시트가 모두 없으면 예전 그림으로 돌아간다.
const MILITIA_SPEAR_LOOK := "militia_spear"
const MILITIA_ARCHER_LOOK := "militia_archer"
const ARCHER_EVERY := 3
const ARCHER_HP_MULT := 0.75
const SOLDIER_STATS := {"max_hp": 80, "attack_damage": 8}
const ELITE_SLOTS := 5
## 부대장 등급별 효과 [병사 체력 +비율, 병사 공격 +값](주점 Lv.1). 주점 레벨이 오를 때마다 LEADER_BONUS_STEP을 더한다.
const GRADE_BONUS := {"common": [0.10, 1], "rare": [0.15, 2], "unique": [0.20, 3], "epic": [0.25, 4], "legendary": [0.30, 5]}
const LEADER_BONUS_STEP := {"hp_mult": 0.1, "attack": 1}
const SQUAD_NAMES := ["1부대", "2부대", "3부대", "4부대", "5부대", "6부대", "7부대", "8부대", "9부대", "10부대"]
const MUSTER_POLL := 0.5

signal squads_changed

## [{id, name, zone, soldiers, elite_id}]  elite_id = 부대장 용병 id, ""이면 부대장 없음.
var squads: Array = []
var _actors := {}
var _serial := 0
var _soldier_serial := 0
var _muster_key := -999999
var _muster_left := 0.0


static func soldier_look(archer: bool) -> String:
	var look := MILITIA_ARCHER_LOOK if archer else MILITIA_SPEAR_LOOK
	if VillageBody3D.has_model(look) or ResourceLoader.exists(MercSprite3D.sheet_path(look)):
		return look
	return "crossbow_ranger" if archer else SOLDIER_LOOK


## 부대 안 i번째(0부터) 일반병이 궁병인지. 3명 중 셋째 자리.
static func is_archer_slot(i: int) -> bool:
	return i % ARCHER_EVERY == ARCHER_EVERY - 1


func _ready() -> void:
	name = "SquadRoster3D"
	add_to_group("squad_roster_3d")
	# 2026-11-29 성벽 수비대: 부대와 따로 밤마다 성벽 위에 궁수가 선다.
	garrison = WallGarrison3D.new()
	add_child(garrison)
	_time().phase_changed.connect(_on_phase_changed)
	_elite_roster().mercenaries_changed.connect(_on_mercenaries_changed)
	_connect_commands.call_deferred()


## 용병을 고용하거나 잃으면 정예 자리·부대장 자리를 다시 맞춘다(낮에만, 밤 편성은 그대로).
func _on_mercenaries_changed(_a = null, _b = null) -> void:
	if is_inside_tree() and _time().get_phase() == _time().Phase.DAY and _actors.is_empty():
		muster()


func _connect_commands() -> void:
	var ui := get_tree().get_first_node_in_group("tactical_command_ui_3d")
	if ui != null and ui.has_signal("command_issued") and not ui.command_issued.is_connected(_on_command):
		ui.command_issued.connect(_on_command)


static func _core_level(tree: SceneTree, core_type: String) -> int:
	for b in tree.get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == core_type:
			return int(b.get_meta("upgrade_level", 1)) if core_type != "inn" else b.get_level()
	return 1


var garrison: WallGarrison3D = null


func get_squad(squad_id: String) -> Dictionary:
	for s in squads:
		if s.id == squad_id:
			return s
	return {}


func is_commandable(squad_id: String) -> bool:
	var squad := get_squad(squad_id)
	return not squad.is_empty()


static func commandable_actor(tree: SceneTree, actor: Node) -> bool:
	# 2026-11-29 성벽 수비대 궁수는 선택·지휘하지 않는다(자리를 지킨다).
	if actor != null and actor.is_in_group(WallGarrison3D.GROUP):
		return false
	if actor == null or not actor.has_meta("squad_id"):
		return true
	var roster := tree.get_first_node_in_group("squad_roster_3d")
	return roster == null or roster.is_commandable(String(actor.get_meta("squad_id")))


## 상단 전체 공격: 모든 부대 병사도 따른다(부대장 유무와 상관없이).
func soldier_actors() -> Array:
	return get_tree().get_nodes_in_group("squad_actors_3d").filter(func(a): return is_instance_valid(a) and a.alive)


func squad_of_elite(merc_id: String) -> Dictionary:
	for s in squads:
		if s.elite_id == merc_id:
			return s
	return {}


func set_zone(squad_id: String, zone: int) -> void:
	set_post(squad_id, "", zone)


## 2026-11-19 진지(DefensePosts3D): 방향 + 지키는 지점. post가 ""이면 방향의 집결 지점(예전 방식).
func set_post(squad_id: String, post: String, zone := -1) -> void:
	var squad := get_squad(squad_id)
	if squad.is_empty():
		return
	squad.erase("auto_post")
	if DefensePosts3D.POSTS.has(post):
		zone = DefensePosts3D.zone_of(post)
		squad["post"] = post
	else:
		squad.erase("post")
	squad.zone = zone
	_arrange(squad, false)
	var elite := _elite_data(squad.elite_id)
	if elite != null:
		elite.set_defense_zone(zone)
		if squad.has("post"):
			elite.set_meta("post", post)
		else:
			elite.remove_meta("post")
	squads_changed.emit()


# ── 정예 5명 / 부대장 / 대기 ─────────────────────────────────

const GRADE_ORDER := ["common", "rare", "unique", "epic", "legendary"]


static func _rank(m: MercenaryData) -> int:
	return GRADE_ORDER.find(str(m.get_meta("grade", "common"))) * 1000 + m.level


func _leader_ids() -> Dictionary:
	var out := {}
	for s in squads:
		if s.elite_id != "":
			out[s.elite_id] = s.id
	return out


## 부대장이 아닌 살아 있는 용병을 정예 우선순위로: 감시탑 위 정예 먼저, 그다음 등급·레벨 높은 순(같으면 고용 순).
func _pool() -> Array:
	var leaders := _leader_ids()
	var on_tower := WatchTower3D.garrisoned_ids(get_tree())
	var pool: Array = []
	for m in _elite_roster().get_alive():
		if not leaders.has(m.id):
			pool.append(m)
	var index := {}
	for i in pool.size():
		index[pool[i].id] = i
	pool.sort_custom(func(a, b):
		var ta := on_tower.has(a.id)
		var tb := on_tower.has(b.id)
		if ta != tb:
			return ta
		if _rank(a) != _rank(b):
			return _rank(a) > _rank(b)
		return index[a.id] < index[b.id])
	return pool


## 정예(개별 지휘, 최대 ELITE_SLOTS명).
func elite_list() -> Array:
	return _pool().slice(0, ELITE_SLOTS)


## 정예 자리도 부대장 자리도 없는 용병(밤에 출전하지 않는다).
func bench_list() -> Array:
	return _pool().slice(ELITE_SLOTS)


## "elite" / "leader" / "bench" / "" (없는 용병)
func role_of(merc_id: String) -> String:
	if _leader_ids().has(merc_id):
		return "leader"
	var pool := _pool()
	for i in pool.size():
		if pool[i].id == merc_id:
			return "elite" if i < ELITE_SLOTS else "bench"
	return ""


## 밤에 출전하는 용병인지(대기 용병은 빠진다). 부대 편성이 없으면 모두 출전.
static func deploys(tree: SceneTree, merc_id: String) -> bool:
	var roster := tree.get_first_node_in_group("squad_roster_3d")
	return roster == null or roster.role_of(merc_id) != "bench"


## 부대장으로 넣을 수 있는 용병: 감시탑에 오르지 않았고 다른 부대를 맡지 않은 용병(대기 → 정예 순).
func available_elites() -> Array:
	var on_tower := WatchTower3D.garrisoned_ids(get_tree())
	var pool := _pool()
	var out: Array = pool.slice(ELITE_SLOTS) + pool.slice(0, ELITE_SLOTS)
	return out.filter(func(m): return not on_tower.has(m.id))


## 넣을 수 없으면 이유, 넣을 수 있으면 "".
func assign_block_reason(squad_id: String, merc_id: String) -> String:
	if _time().get_phase() != _time().Phase.DAY:
		return "낮에만 바꿀 수 있습니다"
	# 2026-12-11: 아침에 남은 적과 싸우는 동안은 출전한 부대를 바꾸지 않는다(다 물리친 뒤 재편성).
	if not _actors.is_empty():
		return "남은 적을 물리친 뒤 바꿀 수 있습니다"
	if get_squad(squad_id).is_empty():
		return "부대가 없습니다"
	var m := _elite_data(merc_id)
	if m == null or not m.alive:
		return "용병이 없습니다"
	if WatchTower3D.garrisoned_ids(get_tree()).has(merc_id):
		return "감시탑에 올라가 있습니다"
	var other := squad_of_elite(merc_id)
	if not other.is_empty() and other.id != squad_id:
		return "이미 %s를 맡고 있습니다" % other.name
	return ""


## 용병을 부대장으로 넣는다. 그 부대에 있던 부대장은 정예·대기 쪽으로 돌아간다. 부대장은 부대 방향을 따른다.
func assign_elite(squad_id: String, merc_id: String) -> bool:
	if assign_block_reason(squad_id, merc_id) != "":
		return false
	var squad := get_squad(squad_id)
	squad.elite_id = merc_id
	_elite_data(merc_id).set_defense_zone(squad.zone)
	_fill_leaders(squad_id)
	squads_changed.emit()
	return true


## 부대장을 내린다. 대기 용병이 있으면 다른 용병이 그 자리에 들어간다(내린 용병은 제외).
func clear_elite(squad_id: String) -> void:
	var squad := get_squad(squad_id)
	if squad.is_empty() or squad.elite_id == "":
		return
	var old: String = squad.elite_id
	squad.elite_id = ""
	_fill_leaders("", old)
	squads_changed.emit()


## 대기 용병(정예 5명 밖)을 부대장 없는 부대에 등급 높은 순으로 넣는다.
func _fill_leaders(skip_squad := "", skip_merc := "") -> void:
	var on_tower := WatchTower3D.garrisoned_ids(get_tree())
	var bench := bench_list().filter(func(m): return m.id != skip_merc and not on_tower.has(m.id))
	for s in squads:
		if bench.is_empty():
			return
		if s.elite_id != "" or s.id == skip_squad:
			continue
		var m: MercenaryData = bench.pop_front()
		s.elite_id = m.id
		m.set_defense_zone(s.zone)


## 부대장 효과(부대장이 없거나 죽었거나 길 잇는 일행을 따라갔으면 효과 없음). 등급별 기본값 + 주점 레벨.
func leader_bonus(squad: Dictionary) -> Dictionary:
	var elite := _elite_data(String(squad.get("elite_id", "")))
	if elite == null or not elite.alive or get_tree().get_nodes_in_group("world_roads").any(func(roads): return roads.away_ids().has(elite.id)):
		return {"hp_mult": 1.0, "attack": 0}
	var base: Array = GRADE_BONUS.get(str(elite.get_meta("grade", "common")), GRADE_BONUS["common"])
	var steps := _core_level(get_tree(), "tavern") - 1
	return {"hp_mult": 1.0 + float(base[0]) + LEADER_BONUS_STEP["hp_mult"] * steps,
		"attack": int(base[1]) + LEADER_BONUS_STEP["attack"] * steps}


func leader_name(squad: Dictionary) -> String:
	var elite := _elite_data(String(squad.get("elite_id", "")))
	return elite.display_name if elite != null and elite.alive else ""


# ── 병력 ─────────────────────────────────────────────────────

func total_soldiers() -> int:
	var n := 0
	for s in squads:
		n += int(s.soldiers)
	return n


## 지금 모일 수 있는 일반병 수 = 훈련장 상한(SquadCapacity.soldier_cap) - 감시탑 병사.
## 일반병은 남는 자리를 쓰므로 감시탑 배치를 막지 않는다. 2026-12-12: 민가 수와 무관.
func available_soldiers() -> int:
	return maxi(0, SquadCapacity.soldier_cap(get_tree()) - WatchTower3D.total_soldiers(get_tree()))


## 부대당 인원(훈련장 레벨).
func squad_size() -> int:
	return TrainingGround3D.squad_size(get_tree())


## 소집: 일반병을 SQUAD_SIZE명씩 부대로 나눈다. 정예 부대장이 있는 부대부터 채운다.
## 부대 수는 인원에 맞춰 늘고 준다(부대장 없는 빈 부대는 사라지고, 부대장 있는 부대는 병사가 없어도 남는다).
func muster() -> void:
	_drop_dead_elites()
	var available := available_soldiers()
	var size := squad_size()
	var led := squads.filter(func(s): return s.elite_id != "")
	# 최대 부대 수를 넘는 부대장 부대는 부대장을 내린다(부대 수 상한 우선).
	while led.size() > TrainingGround3D.MAX_SQUADS:
		var extra: Dictionary = led.pop_back()
		extra.elite_id = ""
	var free := squads.filter(func(s): return s.elite_id == "")
	for s in led:
		s.soldiers = mini(size, available)
		available -= int(s.soldiers)
	var needed := mini(ceili(float(available) / size), TrainingGround3D.MAX_SQUADS - led.size())
	while free.size() < needed:
		_serial += 1
		var squad := {"id": "squad_%d" % _serial, "name": "", "zone": MercenaryData.DefenseZone.WEST, "soldiers": 0, "elite_id": "", "auto_post": true}
		squads.append(squad)
		free.append(squad)
	for k in free.size():
		var s: Dictionary = free[k]
		s.soldiers = mini(size, available) if k < needed else 0
		available -= int(s.soldiers)
	squads = squads.filter(func(s): return int(s.soldiers) > 0 or s.elite_id != "")
	_fill_leaders()
	for i in squads.size():
		squads[i].name = SQUAD_NAMES[i] if i < SQUAD_NAMES.size() else "%d부대" % (i + 1)
		if squads[i].get("auto_post", false):
			squads[i]["post"] = default_post(i, squads.size())
	_muster_key = _available_key()
	squads_changed.emit()


## 2027-01-02: 플레이어가 자리를 정하지 않은 부대의 진지. 다섯 부대면 1~3번 정문, 4·5번 작은 문.
## 그보다 적으면 1번 정문, 2번 작은 문 순서로 번갈아 선다.
static func default_post(i: int, count: int) -> String:
	var small := i >= 3 if count >= 5 else i % 2 == 1
	return "small_gate" if small else "west_gate"


## 죽었거나 떠난 정예는 부대장 자리에서 내린다(부대는 남는다).
func _drop_dead_elites() -> void:
	for s in squads:
		if s.elite_id == "":
			continue
		var elite := _elite_data(s.elite_id)
		if elite == null or not elite.alive:
			s.elite_id = ""


func _available_key() -> int:
	return available_soldiers()


## 낮에 민가를 짓거나 일꾼·감시탑이 자리를 쓰면 곧바로 다시 소집한다(아침까지 기다리지 않는다).
## 2026-11-18 부대 전술: 밤에 부대장이 있는 부대마다 쿨타임이 돌면 전술을 쓴다.
const TACTIC_POLL := 0.5
var _tactic_poll := 0.0
var _tactic_cd := {}
## 마지막으로 쓴 전술(부대 id → 전술 id). 테스트·HUD 확인용.
var last_tactic := {}


func _tick_tactics(delta: float) -> void:
	for id in _tactic_cd.keys():
		_tactic_cd[id] = float(_tactic_cd[id]) - delta
	_tactic_poll -= delta
	if _tactic_poll > 0.0:
		return
	_tactic_poll = TACTIC_POLL
	for s in squads:
		if float(_tactic_cd.get(s.id, 0.0)) > 0.0:
			continue
		var actors := get_actors(s.id)
		var leaders := actors.filter(func(a): return a.get_meta("squad_leader", false))
		if leaders.is_empty():
			continue
		var leader: Node3D = leaders.front()
		var used := SquadTactics3D.tick(leader, actors.filter(func(a): return a != leader))
		if used != "":
			last_tactic[s.id] = used
			_tactic_cd[s.id] = float(SquadTactics3D.tactic_for(leader.merc_data).cooldown)


func _process(delta: float) -> void:
	if not _actors.is_empty():
		_tick_tactics(delta)
	_muster_left -= delta
	if _muster_left > 0.0:
		return
	_muster_left = MUSTER_POLL
	if _time().get_phase() == _time().Phase.DAY and _actors.is_empty() and _available_key() != _muster_key:
		muster()


## 아침 세금: 밤을 버틴(무너지지 않은) 민가 1채당 골드 TAX_PER_HOUSE. 골드를 얻는 기본 수단이다.
const TAX_PER_HOUSE := 5

func collect_tax() -> int:
	var gold := SquadCapacity.house_count(get_tree()) * TAX_PER_HOUSE
	if gold > 0:
		_res().add("gold", gold)
	return gold


## 일반병 기본 능력치(잡화점·장비점). 부대장 보너스는 soldier_stats_for에서 더한다.
func soldier_stats() -> Dictionary:
	return {
		"max_hp": SOLDIER_STATS["max_hp"] + 15 * (_core_level(get_tree(), "grocery") - 1),
		"attack_damage": SOLDIER_STATS["attack_damage"] + 2 * (_core_level(get_tree(), "equipment") - 1),
	}


func soldier_stats_for(squad: Dictionary) -> Dictionary:
	var base := soldier_stats()
	var bonus := leader_bonus(squad)
	return {"max_hp": int(round(base.max_hp * float(bonus.hp_mult))), "attack_damage": int(base.attack_damage) + int(bonus.attack)}


# ── 밤 출전 ──────────────────────────────────────────────────

func _on_phase_changed(phase: int, _day: int) -> void:
	if phase == _time().Phase.NIGHT:
		spawn_night()
	else:
		collect_tax()
		# 2026-11-24: 아침에 맵에 적이 남아 있으면 부대는 그대로 싸우고, 마지막 적이 죽으면 그때 해산·재편성.
		var spawner := get_tree().get_first_node_in_group("first_encounter_spawner_3d")
		if spawner != null and spawner.has_method("has_lingering") and spawner.has_lingering():
			if not spawner.lingering_cleared.is_connected(_end_of_battle):
				spawner.lingering_cleared.connect(_end_of_battle, CONNECT_ONE_SHOT)
		else:
			_end_of_battle()


func _end_of_battle() -> void:
	if _time().get_phase() == _time().Phase.NIGHT:
		return
	_despawn()
	muster()


func spawn_night() -> int:
	var world := get_tree().get_first_node_in_group("world3d")
	var roster := get_tree().get_first_node_in_group("mercenary_roster_3d")
	if world == null or roster == null:
		return 0
	var scene: PackedScene = load(MERCENARY_SCENE)
	var spawned := 0
	var fresh: Array = []
	for s in squads:
		if _actors.has(s.id):
			continue
		var elite := _elite_data(s.elite_id)
		if elite != null:
			elite.set_defense_zone(s.zone)
		var rally: Vector3 = DefensePosts3D.rally(get_tree(), int(s.zone), str(s.get("post", "")))
		var list: Array = []
		var stats := soldier_stats_for(s)
		for i in int(s.soldiers):
			_soldier_serial += 1
			var archer := is_archer_slot(i)
			var soldier := MercenaryData.new("squad_soldier_d%d_%d" % [_time().get_day_number(), _soldier_serial],
				"%s %s" % [s.name, "궁병" if archer else "창병"], MercenaryData.MercClass.ARCHER if archer else MercenaryData.MercClass.SWORDSMAN)
			soldier.max_hp = int(round(stats.max_hp * (ARCHER_HP_MULT if archer else 1.0)))
			soldier.attack_damage = stats.attack_damage
			soldier.set_defense_zone(s.zone)
			list.append(_spawn(scene, world, soldier, soldier_look(archer), rally, s.id))
		_actors[s.id] = list
		_arrange(s, true)
		fresh.append(s.id)
		spawned += list.size()
	_link_elites.call_deferred(fresh)
	if garrison != null:
		garrison.spawn()
	return spawned


## 정예 부대장 Actor(MercenaryRoster3D가 만든 것)를 부대에 묶는다: 부대 선택·명령이 정예까지 함께 간다.
## fresh = 이번에 막 출전한 부대: 부대장을 넣어 대열을 다시 짠다(아침까지 싸우던 부대는 옮기지 않는다).
func _link_elites(fresh: Array = []) -> void:
	var roster := get_tree().get_first_node_in_group("mercenary_roster_3d")
	if roster == null:
		return
	for s in squads:
		if s.elite_id == "":
			continue
		var actor: Node = roster.get_actor(s.elite_id)
		if actor == null or not is_instance_valid(actor):
			continue
		actor.set_meta("squad_id", s.id)
		actor.set_meta("squad_leader", true)
		var list: Array = _actors.get(s.id, [])
		if not list.has(actor):
			list.push_front(actor)
		_actors[s.id] = list
		if not actor.died.is_connected(_on_elite_died):
			actor.died.connect(_on_elite_died.bind(s.id))
		if s.id in fresh:
			_arrange(s, true)
	refresh_squad_runes()


## 2026-11-18 룬: 부대장의 룬이 부대원에게 절반 세기로 퍼진다(옅은 오오라). 부대장이 죽거나 룬을 바꾸면 다시 맞춘다.
func refresh_squad_runes() -> void:
	for s in squads:
		var leader_runes := Runes3D.active(get_tree(), _elite_data(s.elite_id))
		for a in get_actors(s.id):
			if a.get_meta("squad_leader", false):
				if a.has_method("refresh_runes"):
					a.refresh_runes()
			elif a.is_in_group("squad_actors_3d") and a.has_method("apply_squad_runes"):
				a.apply_squad_runes(leader_runes)


# ── 대열 ─────────────────────────────────────────────────────
## 2026-12-20: 같은 진지의 부대와 정예가 모두 같은 점으로 모여 한 덩어리로 보였다.
## 진지마다 정예 줄을 맨 앞에, 부대 블록을 둘씩 나란히 세운다(블록 안은 창병 앞, 궁병 뒤).
const FILE_GAP := 3.2    # 옆 사람 간격
const RANK_GAP := 4.6    # 앞뒤 줄 간격(위에서 비스듬히 봐서 옆보다 넓어야 겹쳐 보이지 않는다)
const RANK_GAP_FULL := 3.2  # 세 줄이 넘는 큰 부대는 진지를 벗어나지 않게 좁힌다
const FILES := 3         # 부대 블록의 가로 인원
const BLOCK_SIDE := 5.2  # 나란한 두 부대의 중심이 가운데에서 떨어진 거리
const BLOCK_GAP := 3.0   # 앞뒤 부대 사이 빈 간격(사람 간격에 더한다)

## 진지에서 맡은 자리 번호 {부대·용병 id: [진지, 번호]}. 부대와 정예는 진지 이름을 나눠 따로 센다.
var _spots := {}


## id가 place에서 쓸 가장 앞의 빈 번호. 이미 그곳에 자리가 있으면 그대로 쓴다.
func claim_spot(id: String, place: String) -> int:
	if _spots.has(id) and _spots[id][0] == place:
		return _spots[id][1]
	_spots.erase(id)
	var used := _spots.values().filter(func(v): return v[0] == place).map(func(v): return v[1])
	var k := 0
	while k in used:
		k += 1
	_spots[id] = [place, k]
	return k


static func _rank_gap(people: int) -> float:
	return RANK_GAP if people <= FILES * 2 else RANK_GAP_FULL


## 부대 블록의 깊이(앞뒤 줄 간격 포함). 부대장까지 센다.
func _block_depth() -> float:
	var people := squad_size() + 1
	return ceilf(float(people) / FILES) * _rank_gap(people) + BLOCK_GAP


## k번째 부대 블록의 중심(x = 옆, y = 적 쪽).
func _block_center(k: int) -> Vector2:
	var alone := k == TrainingGround3D.MAX_SQUADS - 1 and k % 2 == 0
	return Vector2(0.0 if alone else (BLOCK_SIDE if k % 2 else -BLOCK_SIDE), (0.5 - float(k / 2)) * _block_depth())


## 블록 안 자리(x = 옆, y = 적 쪽). ranks[i]가 작을수록 앞줄(0 창병, 1 부대장, 2 궁병).
static func formation(ranks: Array) -> Array[Vector2]:
	var order := range(ranks.size())
	order.sort_custom(func(a, b): return ranks[a] < ranks[b] if ranks[a] != ranks[b] else a < b)
	var rows := ceili(float(ranks.size()) / FILES)
	var gap := _rank_gap(ranks.size())
	var out: Array[Vector2] = []
	out.resize(ranks.size())
	for n in order.size():
		var row := n / FILES
		var in_row := mini(FILES, ranks.size() - row * FILES)
		out[order[n]] = Vector2((float(n % FILES) - float(in_row - 1) / 2.0) * FILE_GAP, (float(rows - 1) / 2.0 - row) * gap)
	return out


## 성문 진지에서 문에 붙지 않고 예전 자리에 남는 병사: 셋에 하나(뒤 번호부터).
## 성벽이 한 겹이라 전원이 문에 붙으면 다른 곳으로 새어 든 적을 막을 사람이 없다.
## 부대가 작아도(병사 1~2명) 진지 전체로 셋에 하나가 되게 부대 번호로 나머지를 나눈다.
const RESERVE_EVERY := 3


## 성문을 지키는 자리. n = 병사 번호(-1 부대장). 예비이거나 성문 진지가 아니면 Vector3.INF(부대 블록 자리).
func hold_place(squad_id: String, n: int, soldiers: int, merc_class: int, post: String) -> Vector3:
	var gate := DefensePosts3D.gate_of(get_tree(), post)
	if gate == null:
		return Vector3.INF
	var spare := (soldiers + claim_spot(squad_id, "squad " + post) % RESERVE_EVERY) / RESERVE_EVERY
	if n >= 0 and n >= soldiers - spare:
		return Vector3.INF
	return _hold_spot("%s:%d" % [squad_id, n], merc_class, post, gate)


func _hold_spot(id: String, merc_class: int, post: String, gate: Gate3D) -> Vector3:
	var line := 0
	if merc_class == MercenaryData.MercClass.ARCHER:
		line = 2
	elif RangedSkills3D.RANGE.has(merc_class):
		line = 1
	return DefensePosts3D.hold_spot(get_tree(), gate, DefensePosts3D.zone_of(post), line, claim_spot(id, "hold%d %s" % [line, post]))


## 부대원을 진지 안 제 자리로 보낸다. place_now면 걸어가지 않고 바로 세운다(출전할 때).
func _arrange(squad: Dictionary, place_now: bool) -> void:
	var zone := int(squad.zone)
	var post := str(squad.get("post", ""))
	var rally := DefensePosts3D.rally(get_tree(), zone, post)
	var held := DefensePosts3D.post_of_squad(squad)
	var gate := DefensePosts3D.gate_of(get_tree(), held)
	var center := _block_center(claim_spot(squad.id, "squad " + held))
	var members := get_actors(squad.id)
	var slots := formation(members.map(func(a): return 1 if a.get_meta("squad_leader", false) else (2 if a.merc_data.is_ranged() else 0)))
	var soldiers := members.filter(func(a): return not a.get_meta("squad_leader", false)).size()
	var n := 0
	for i in members.size():
		var number := -1
		if not members[i].get_meta("squad_leader", false):
			number = n
			n += 1
		var spot := hold_place(squad.id, number, soldiers, members[i].merc_data.merc_class, held)
		var spare := spot == Vector3.INF
		if spare:
			spot = DefensePosts3D.spot(get_tree(), rally, zone, center + slots[i])
		if place_now:
			members[i].global_position = spot
			members[i].defense_point = spot
		else:
			members[i].set_defense_zone(zone, spot)
		members[i].hold_at(gate, spare)


## 따로 지휘하는 정예의 자리: 첫 부대 줄 앞. 근접은 앞줄, 원거리는 뒷줄.
func elite_spot(m: MercenaryData) -> Vector3:
	var zone := int(m.defense_zone)
	var rally := DefensePosts3D.rally(get_tree(), zone, str(m.get_meta("post", "")))
	if role_of(m.id) == "leader":
		return rally
	var post := DefensePosts3D.post_of_merc(m)
	var gate := DefensePosts3D.gate_of(get_tree(), post)
	if gate != null:
		return _hold_spot(m.id, m.merc_class, post, gate)
	var k := claim_spot(m.id, ("elite back " if m.is_ranged() else "elite front ") + DefensePosts3D.post_of_merc(m))
	var side := ceilf(k / 2.0) * (1.0 if k % 2 else -1.0) * FILE_GAP
	var ahead := _block_depth() + (0.0 if m.is_ranged() else RANK_GAP)
	return DefensePosts3D.spot(get_tree(), rally, zone, Vector2(side, ahead))


func _spawn(scene: PackedScene, world: Node, data: MercenaryData, look: String, pos: Vector3, squad_id: String) -> Node:
	var actor := scene.instantiate() as MercenaryActor3D
	actor.merc_data = data
	actor.model_look = look
	actor.position = pos
	actor.defense_point = pos
	actor.add_to_group("squad_actors_3d")
	actor.set_meta("squad_id", squad_id)
	actor.set_meta("squad_leader", false)
	world.add_child(actor)
	actor.died.connect(_on_actor_died.bind(squad_id))
	return actor


func _on_actor_died(actor: Node, squad_id: String) -> void:
	var squad := get_squad(squad_id)
	if squad.is_empty():
		return
	(_actors.get(squad_id, []) as Array).erase(actor)
	squad.soldiers = maxi(0, int(squad.soldiers) - 1)
	squads_changed.emit()


## 정예 부대장 사망: 부대는 남고 부대장 자리만 빈다(보너스는 다음 출전부터 없다).
func _on_elite_died(actor: Node, squad_id: String) -> void:
	var squad := get_squad(squad_id)
	if squad.is_empty():
		return
	(_actors.get(squad_id, []) as Array).erase(actor)
	squad.elite_id = ""
	var cmd := get_tree().get_first_node_in_group("unit_command_3d")
	if cmd != null:
		cmd.alive_selected()
	refresh_squad_runes()
	squads_changed.emit()


func _despawn() -> void:
	if garrison != null:
		garrison.despawn()
	for id in _actors:
		for actor in _actors[id]:
			if is_instance_valid(actor) and actor.is_in_group("squad_actors_3d"):
				actor.queue_free()
			elif is_instance_valid(actor):
				actor.remove_meta("squad_id")
				actor.remove_meta("squad_leader")
	_actors.clear()
	_spots.clear()


func get_actors(squad_id: String) -> Array:
	return (_actors.get(squad_id, []) as Array).filter(func(a): return is_instance_valid(a))


# ── 명령 ─────────────────────────────────────────────────────

func _on_command(command: int, _arg: Variant) -> void:
	var roster := get_tree().get_first_node_in_group("mercenary_roster_3d")
	for id in _actors:
		var soldiers := get_actors(id).filter(func(a): return a.is_in_group("squad_actors_3d"))
		if command == TacticalCommandUI.Command.RETREAT and roster != null:
			roster.retreat_actors(soldiers)
			continue
		for actor in soldiers:
			if command == TacticalCommandUI.Command.REGROUP:
				actor.regroup()


func command_squad(squad_id: String, retreating: bool) -> void:
	if not is_commandable(squad_id):
		return
	var roster := get_tree().get_first_node_in_group("mercenary_roster_3d")
	if retreating and roster != null:
		roster.retreat_actors(get_actors(squad_id))
		return
	for actor in get_actors(squad_id):
		actor.regroup()


func _elite_data(merc_id: String) -> MercenaryData:
	if merc_id == "":
		return null
	return _elite_roster().get_mercenary(merc_id)


func _elite_roster() -> Node:
	return get_node("/root/MercenaryRoster")


func _time() -> Node:
	return get_node("/root/GameTime")


func _res() -> Node:
	return get_node("/root/VillageResources")
