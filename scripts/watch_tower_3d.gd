extends Node3D
class_name WatchTower3D

## 감시탑 주둔 (2026-11-05, 사용자 결정).
## - 감시탑 하나에 한 명만 오른다(2026-11-05 사용자 결정): 일반병 1명 또는 원거리 정예(궁수·마법사) 1명.
##   정예를 올리면 있던 일반병은 내려온다. 일반병은 정예가 있는 탑에 오를 수 없다.
## - 일반병은 훈련장 상한(SquadCapacity)을 부대와 나눠 쓴다. 남는 자리가 없으면 부대에서 한 명을 데려온다.
##   매일 아침 부대 소집은 감시탑 인원을 뺀 나머지로 채운다(SquadRoster3D.muster).
## - 밤에 탑 위에서 사거리 TOWER_RANGE 안의 적을 쏜다. 정예는 등급별 스킬 1개를 쿨타임마다 자동으로 쓴다.
## - 배치 변경은 낮에만. 탑에 오른 정예는 그 밤 땅으로 출전하지 않는다(MercenaryRoster3D가 건너뜀).
## - 2026-11-25 사용자 "감시탑도 부서져야": 탑은 적의 공성 대상이다(SiegeTarget3D, 체력 TOWER_HP 250).
##   체력에 따라 파손 모델(watchtower_100/70/30/0)로 바뀌고, 무너지면 쏘지 않는다. 탑 위 인원은 죽지 않고
##   배치도 그대로 남는다(낮에 수리하면 다시 쏜다). 수리는 다른 건물과 같은 규칙(SiegeTarget3D.repair).

const TRAITS := preload("res://scripts/merc_traits_3d.gd")
const MAX_SOLDIERS := 1
const MAX_ELITES := 1
const SOLDIER_INTERVAL := 1.6
const SOLDIER_LOOK := "crossbow_ranger"
## 망대 바닥 높이(유닛). Blender 감시탑 v2의 DECK_TOP(5.2)과 같다.
## 게임에 놓는 모델 배율(민가 1.5배보다 약간 작게). 발판 5.4 x 1.3 = 7.0.
const MODEL_SCALE := 1.3
const TOP_Y := 5.2 * MODEL_SCALE
const FIGURE_SCALE := 0.7
const BUILDING_DAMAGE = preload("res://scripts/building_damage_visual_3d.gd")

signal garrison_changed

var soldiers := 0
var elite_id := ""
var _soldier_cd := 0.0
var _elite_cd := 0.0
## 스킬별 남은 쿨타임(ElementSkills3D.try_cast)
var _skill_cds := {}
var _figures: Node3D
var _elite_sprite: AnimatedSprite3D
var _soldier_sprites: Array = []
var _soldier_model: MilitiaDisplay3D
var _last_victim: Node3D
var last_skill := ""


func _ready() -> void:
	name = "WatchTower"
	add_to_group("watch_towers_3d")
	_add_interact_area()
	# 탑이 돌아가 있어도 인원은 늘 카메라 쪽(월드 +Z)에 서도록 월드 기준으로 둔다.
	_figures = Node3D.new()
	_figures.name = "Garrison"
	_figures.top_level = true
	_figures.scale = Vector3.ONE * FIGURE_SCALE
	add_child(_figures)
	_place_figures()
	_rebuild_figures()
	_setup_damage_visual.call_deferred()


## 파손 모델: 탑 모델(holder 아래 watchtower_100.glb)은 town_fill이 이 노드 다음에 붙이므로 한 박자 늦게 찾는다.
func _setup_damage_visual() -> void:
	if not is_inside_tree() or get_node_or_null("DamagePresentation") != null:
		return
	var presentation := BUILDING_DAMAGE.attach(self, "watchtower")
	presentation.scale = Vector3.ONE * MODEL_SCALE
	presentation._original = _tower_model()
	presentation.set_integrity(float(SiegeTarget3D.current_hp(self)) / maxf(SiegeTarget3D.max_hp(self), 1))


func _tower_model() -> Node3D:
	var holder := get_parent()
	if holder == null:
		return null
	for child in holder.get_children():
		if child is Node3D and child != self and not (child is CollisionShape3D) and str(child.scene_file_path).contains("watchtower"):
			return child
	return null


## SiegeTarget3D가 부르는 파손 외형(체력 비율).
func set_visual_integrity(ratio: float) -> void:
	var presentation := get_node_or_null("DamagePresentation")
	if presentation != null:
		presentation.set_integrity(ratio)
	if _figures != null:
		_figures.visible = ratio > 0.0


## 공성 외곽은 탑 몸체(holder) 기준. 이 노드 자체엔 탑 위 인원 스프라이트만 있다.
func siege_bounds() -> AABB:
	var holder := get_parent() as Node3D
	return SiegeTarget3D.bounds(holder) if holder != null else AABB(global_position - Vector3(3.5, 0, 3.5), Vector3(7, 8, 7))


func _add_interact_area() -> void:
	var area := Interactable3D.new()
	area.name = "Interact"
	area.prompt = "감시탑"
	area.collision_layer = CollisionLayers3D.INTERACTABLE
	area.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(7.0, 12.0, 7.0)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0, 6.0, 0)
	area.add_child(cs)
	add_child(area)


# ── 조회 ─────────────────────────────────────────────────────

## 새벽 잔적 전투 중에도 지상에서 싸우는 정예는 탑·원정에 중복 배치하지 않는다.
static func on_field(tree: SceneTree, merc_id: String) -> bool:
	var live := tree.get_first_node_in_group("mercenary_roster_3d")
	if live == null or not live.has_method("get_actor"):
		return false
	var actor: Node = live.get_actor(merc_id)
	return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() and actor.alive


static func towers(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group("watch_towers_3d").filter(func(t): return is_instance_valid(t) and t.is_inside_tree())


static func total_soldiers(tree: SceneTree) -> int:
	var n := 0
	for t in towers(tree):
		n += int(t.soldiers)
	return n


## 탑에 오른 정예 id → 탑.
static func garrisoned_ids(tree: SceneTree) -> Dictionary:
	var out := {}
	for t in towers(tree):
		if t.elite_id != "":
			out[t.elite_id] = t
	return out


func _time() -> Node:
	return get_node("/root/GameTime")


func _is_day() -> bool:
	return _time().get_phase() == _time().Phase.DAY


func _squads() -> Node:
	return get_tree().get_first_node_in_group("squad_roster_3d")


func _roster() -> Node:
	return get_node("/root/MercenaryRoster")


## 창·작전판에 보이는 이름(MageTower3D가 바꾼다).
func title() -> String:
	return "감시탑"


func get_elite() -> MercenaryData:
	return _roster().get_mercenary(elite_id) if elite_id != "" else null


## 훈련장 상한 중 감시탑에 안 쓴 자리(2026-11-17: 부대 일반병은 남는 자리를 쓰므로 탑에 올리면 부대에서 한 명 빠진다).
func spare_soldiers() -> int:
	return SquadCapacity.soldier_cap(get_tree()) - total_soldiers(get_tree())


# ── 일반병 ───────────────────────────────────────────────────

func soldier_block_reason() -> String:
	if not _is_day():
		return "낮에만 바꿀 수 있습니다"
	if elite_id != "":
		return "정예가 올라가 있습니다"
	if soldiers >= MAX_SOLDIERS:
		return "탑 하나에 한 명만 오릅니다"
	if spare_soldiers() <= 0:
		return "일반병 상한 %d명 · 훈련장을 올리세요" % SquadCapacity.soldier_cap(get_tree())
	return ""


func add_soldier() -> bool:
	if soldier_block_reason() != "":
		return false
	soldiers += 1
	_changed()
	return true


func remove_soldier() -> bool:
	if not _is_day() or soldiers <= 0:
		return false
	soldiers -= 1
	_changed()
	return true


# ── 원거리 정예 ──────────────────────────────────────────────

## 이 탑에 올릴 수 있는 정예(살아 있는 궁수·마법사, 다른 탑·원정에 없는).
func eligible_elites() -> Array:
	var taken := garrisoned_ids(get_tree())
	var away := {}
	var prep := get_node_or_null("/root/DungeonPreparationManager")
	if prep != null:
		away = prep.get_unavailable_member_ids()
	return _roster().get_alive().filter(func(m): return m.is_shooter() and not away.has(m.id) and not TRAITS.in_cure(m) \
		and (not taken.has(m.id) or taken[m.id] == self) and not on_field(get_tree(), m.id))


func station_block_reason(merc_id: String) -> String:
	if not _is_day():
		return "낮에만 바꿀 수 있습니다"
	var merc: MercenaryData = _roster().get_mercenary(merc_id)
	if merc == null or not merc.alive:
		return "없는 용병입니다"
	if not merc.is_shooter():
		return "궁수·마법사만 오를 수 있습니다"
	if on_field(get_tree(), merc_id):
		return "지상에서 교전 중입니다. 전투가 끝나면 배치할 수 있습니다."
	if TRAITS.in_cure(merc):
		return "치료받는 중입니다"
	if not merc in eligible_elites():
		return "다른 탑이나 원정에 나가 있습니다"
	return ""


func station_elite(merc_id: String) -> bool:
	if station_block_reason(merc_id) != "":
		return false
	elite_id = merc_id
	# 한 명만 오른다: 있던 일반병은 내려와 부대 자리로 돌아간다.
	soldiers = 0
	_skill_cds = {}
	_changed()
	return true


func unstation_elite() -> bool:
	if not _is_day() or elite_id == "":
		return false
	elite_id = ""
	_changed()
	return true


func _changed() -> void:
	remove_meta("rune_state")
	_rebuild_figures()
	garrison_changed.emit()


# ── 전투 ─────────────────────────────────────────────────────

func top_position() -> Vector3:
	return global_position + Vector3(0, TOP_Y + 0.8, 0)


func is_active() -> bool:
	var holder := get_parent()
	return holder != null and not SiegeTarget3D.is_destroyed(holder) and not SiegeTarget3D.is_destroyed(self)


func _place_figures() -> void:
	if _figures != null and is_inside_tree():
		_figures.global_position = global_position + Vector3(0, TOP_Y - 0.4, 0)


func _physics_process(delta: float) -> void:
	_place_figures()
	Runes3D.Combat.tick(self, delta)
	if _soldier_model != null and _figures.visible:
		# 마지막 표적은 다음 발의 준비 자세에만 사용한다. 실제 표적은 발사 틱에 선택한다.
		if _is_day() or not is_instance_valid(_last_victim) or not _last_victim.is_inside_tree() or _last_victim.get("alive") == false:
			_last_victim = null
		_soldier_model.advance(0.0, delta, _soldier_cd, SOLDIER_INTERVAL, _last_victim, RangedSkills3D.TOWER_ARCHER_RANGE)
	if _is_day() or not is_active():
		_soldier_cd = 0.0
		_elite_cd = 0.0
		return
	_soldier_cd = maxf(0.0, _soldier_cd - delta)
	_elite_cd = maxf(0.0, _elite_cd - delta)
	ElementSkills3D.tick(_skill_cds, delta)
	if soldiers > 0 and _soldier_cd <= 0.0:
		if fire_soldiers() > 0:
			_soldier_cd = SOLDIER_INTERVAL
	var elite := get_elite()
	if elite == null or not elite.alive:
		return
	var cast := ElementSkills3D.try_cast(elite, _skill_cds, top_position(), elite.attack_damage, RangedSkills3D.TOWER_RANGE, _world_parent(), null, null, self)
	if cast != "":
		last_skill = cast
		_play_attack(_elite_sprite)
	if _elite_cd <= 0.0 and fire_elite() > 0:
		_elite_cd = Runes3D.Combat.next_wait(self, maxf(0.3, elite.attack_interval * TRAITS.wait(TRAITS.set_of(elite))))


func _world_parent() -> Node:
	var world := get_tree().get_first_node_in_group("world3d")
	return world if world != null else get_parent()


## 일반병이 한 발씩 쏜다(가까운 적부터 나눠서). 쏜 수를 돌려준다.
func fire_soldiers() -> int:
	var targets := RangedSkills3D.enemies_in_range(get_tree(), top_position(), RangedSkills3D.TOWER_ARCHER_RANGE)
	if targets.is_empty():
		return 0
	var squads := _squads()
	var dmg: int = squads.soldier_stats().attack_damage if squads != null else SquadRoster3D.SOLDIER_STATS["attack_damage"]
	for i in soldiers:
		var e: Node3D = targets[i % targets.size()]
		if _soldier_model != null:
			_last_victim = e
			var flight := RangedSkills3D.flight_time(top_position(), e.global_position + Vector3.UP, false)
			_soldier_model.strike(e, SOLDIER_INTERVAL)
			_soldier_model.release_arrow(_world_parent(), MilitiaDisplay3D.Contact.body(e), flight, e)
		else:
			RangedSkills3D.shot(top_position(), e.global_position + Vector3.UP, _world_parent(), RangedSkills3D.SHOT_COLORS[MercenaryData.MercClass.ARCHER])
		if e.has_method("take_damage"):
			e.take_damage(dmg)
		if i < _soldier_sprites.size():
			_play_attack(_soldier_sprites[i], e)
	return soldiers


func fire_elite() -> int:
	var elite := get_elite()
	if elite == null:
		return 0
	var reach := RangedSkills3D.TOWER_ARCHER_RANGE if elite.merc_class == MercenaryData.MercClass.ARCHER else RangedSkills3D.TOWER_RANGE
	var targets := RangedSkills3D.enemies_in_range(get_tree(), top_position(), reach)
	if targets.is_empty():
		return 0
	var e: Node3D = targets[0]
	RangedSkills3D.shot(top_position(), e.global_position + Vector3.UP, _world_parent(), RangedSkills3D.SHOT_COLORS.get(elite.merc_class, Color.WHITE))
	if e.has_method("take_damage"):
		Runes3D.Combat.direct(Runes3D.Combat.action(self, false), e, elite.attack_damage)
	_play_attack(_elite_sprite, e)
	return 1


func _play_attack(sprite: AnimatedSprite3D, target: Node3D = null) -> void:
	if sprite == null:
		return
	var facing := Vector3(0, 0, 1)
	if target != null and is_instance_valid(target):
		facing = target.global_position - global_position
	MercSprite3D.play_attack(sprite, facing)


# ── 탑 위 모습 ───────────────────────────────────────────────

func _rebuild_figures() -> void:
	if _figures == null:
		return
	for child in _figures.get_children():
		child.queue_free()
	_soldier_sprites.clear()
	_soldier_model = null
	_last_victim = null
	_elite_sprite = null
	# 망대(6.8 x 6.8) 위 카메라 쪽(+Z) 앞줄 가운데에 한 명이 선다.
	# 좌표는 FIGURE_SCALE로 줄어들기 전 값이다(월드 = 값 x 0.7).
	if elite_id != "":
		_elite_sprite = _figure(MercSprite3D.look_for(elite_id), Vector3(0, 0, 3.9))
	elif soldiers > 0:
		_soldier_sprites.append(_figure(SquadRoster3D.soldier_look(true), Vector3(0, 0, 3.9)))


func _figure(look: String, offset: Vector3) -> AnimatedSprite3D:
	var visual := Node3D.new()
	visual.position = offset
	_figures.add_child(visual)
	if elite_id == "" and look == MilitiaDisplay3D.ARCHER:
		_soldier_model = MilitiaDisplay3D.attach(visual, null, look)
		if _soldier_model != null:
			# 망대 바닥에서 처마까지 약 3.1이다. 카메라 쪽 두 기둥 사이에 선다.
			visual.position = Vector3(2.69, 0.4, 0.0) / FIGURE_SCALE
			_soldier_model.station(Vector3.RIGHT, 0.324, 0.0)
			return null
	var placeholder := MeshInstance3D.new()
	visual.add_child(placeholder)
	var sprite := MercSprite3D.attach(visual, placeholder, look)
	if sprite != null:
		MercSprite3D.update(sprite, Vector3(0, 0, 1), 0.0)
	return sprite


# ── 저장 ─────────────────────────────────────────────────────

func to_snapshot() -> Dictionary:
	return {"soldiers": soldiers, "elite_id": elite_id}


func from_snapshot(data: Dictionary) -> void:
	elite_id = str(data.get("elite_id", ""))
	soldiers = 0 if elite_id != "" else clampi(int(data.get("soldiers", 0)), 0, MAX_SOLDIERS)
	_changed()
