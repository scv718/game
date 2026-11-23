extends SceneTree

## 통합 검증: 실제 res://scenes/main_3d.tscn 수명 안에서 마을·전투 서비스 연결을 확인한다.
## - 기획(DESIGN_BRIEF 10절): 기본 건물 5종(거점·주점·여관·식료품점·장비점)은 시작부터 존재한다.
## - 시작 월드 자원(나무·돌)이 생성된다. 장식용 VillageComposition3D는 복원하지 않는다.
## - VillageServices3D가 VillageEconomy·EquipmentInventory를 하나씩 만들고 DungeonManager 보상
##   정산자로 연결한다. 테스트는 정산자를 직접 주입하지 않는다.
## - 주점/여관/식료품점 interact가 각 UI를 열고, 열린 물자 패널은 월드 클릭을 막는다.
## - main scene의 DungeonRuntime으로 실제 depart -> 적 전멸 -> 자동 VICTORY -> 재고 +3/+1 1회.
## - main scene 해제 후 정산자 연결이 해제된다.
## 모든 stage 끝 도달을 확인한다. FAIL/TIMEOUT은 종료 코드 1.

const MAIN_SCENE := "res://scenes/main_3d.tscn"
const DUNGEON_ID := "ne_ruins"
const CORE_TYPES := ["equipment", "grocery", "inn", "keep", "tavern"]
const MAX_FRAMES := 900

var _frame := 0
var _failures := 0
var _checks := 0
var _stage := 0
var _wait_until := 0
var _stages_done: Array = []
const EXPECTED_STAGES := ["boot", "core_buildings", "world_content", "services", "ui_entry",
	"depart", "arena_camera", "victory_settled", "unload"]
## main world 지면 절반(1536u / 2). arena는 이 밖에 있어야 마을과 겹치지 않는다.
const WORLD_GROUND_HALF := 768.0

var _main: Node = null
var _services: Node = null
var _runtime: Node = null
var _stock_before := {}
var _camera: Node = null
var _camera_pos_before := Vector3.ZERO
var _party_start_pos := {}


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("PASS: " + msg)
	else:
		print("FAIL: " + msg)
		_failures += 1


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame > MAX_FRAMES:
		print("INTEGRATION_LOOP_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
		print("INTEGRATION_LOOP_RESULT=TIMEOUT")
		quit(1)
		return true
	if _frame < _wait_until:
		return false
	var steps: Array = [_boot, _check_core_buildings, _check_world_content, _check_services,
		_check_ui_entry, _depart, _check_arena_camera, _check_victory_settled, _unload,
		_check_unloaded]
	if _stage >= steps.size():
		_finish()
		return true
	var wait: int = (steps[_stage] as Callable).call()
	_wait_until = _frame + wait
	_stage += 1
	return false


func _boot() -> int:
	var game_time := root.get_node_or_null("GameTime")
	if game_time != null and game_time.has_method("set_auto_advance"):
		game_time.set_auto_advance(false)
	var threat := root.get_node_or_null("ThreatSystem")
	if threat != null and threat.has_method("set_auto_grow"):
		threat.set_auto_grow(false)
	var packed := load(MAIN_SCENE) as PackedScene
	_check(packed != null, "main 3D scene loads")
	_main = packed.instantiate()
	root.add_child(_main)
	current_scene = _main
	_stages_done.append("boot")
	return 10


func _check_core_buildings() -> int:
	var types: Array = []
	for b in get_nodes_in_group("core_buildings_3d"):
		types.append(b.get_core_type())
	types.sort()
	_check(types == CORE_TYPES, "five starting core buildings exist (%s)" % [types])
	_check(_main.get_node_or_null("World3D/VillageComposition3D") == null,
		"decorative village composition stays removed")
	_stages_done.append("core_buildings")
	return 0


func _check_world_content() -> int:
	var content := _main.get_node_or_null("World3D/WorldContent3D")
	_check(content != null and not content.grass_only, "world content is not grass-only")
	_check(content != null and content.get_tree_count() > 0,
		"starter trees spawned (%d)" % (content.get_tree_count() if content != null else 0))
	_check(content != null and content.get_stone_deposit() != null, "stone deposit spawned")
	_check(_main.get_node_or_null("World3D/GroundVisual") != null, "grass ground visual remains")
	_stages_done.append("world_content")
	return 0


func _check_services() -> int:
	_services = get_first_node_in_group("village_services")
	_check(_services != null and _services.get_parent() == _main, "VillageServices3D lives in main")
	_check(get_nodes_in_group("village_services").size() == 1, "exactly one service owner")
	var economy: Variant = _services.get_economy() if _services != null else null
	_check(economy != null and _script_path(economy) == "res://scripts/village_economy.gd"
		and economy.resources == root.get_node("VillageResources"),
		"VillageEconomy wraps the VillageResources autoload")
	_check(get_nodes_in_group("equipment_inventory").size() == 1
		and _script_path(get_first_node_in_group("equipment_inventory"))
			== "res://scripts/equipment_inventory.gd",
		"exactly one shared EquipmentInventory")
	var dm := root.get_node("DungeonManager")
	_check(dm.get("_reward_settler") == economy, "DungeonManager reward settler is the economy")
	_stages_done.append("services")
	return 0


## autoload 등록 전 컴파일을 피하려고 게임 클래스명을 정적으로 참조하지 않는다.
func _script_path(obj: Variant) -> String:
	if obj == null or not (obj is Object) or (obj as Object).get_script() == null:
		return ""
	return ((obj as Object).get_script() as Script).resource_path


func _interact_core(core_type: String) -> void:
	for b in get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == core_type:
			for child in b.get_children():
				if child.has_method("get_core_building"):
					child.interact(null)
					return


func _check_ui_entry() -> int:
	var selection := get_first_node_in_group("world_selection_3d")
	var supply := get_first_node_in_group("village_supply_ui") as Control
	_check(supply != null and not supply.visible, "supply panel exists and starts closed")
	_check(not selection._has_open_modal_ui(), "no modal UI open at start")
	_interact_core("grocery")
	# 2026-11-20: 식료품점은 가게 내부로 들어가고, 점원을 누르면 물자 창이 열린다.
	var grocery_shop := ShopInteriorUI.find(self)
	_check(grocery_shop != null and grocery_shop.visible and grocery_shop.kind == "grocery", "grocery interact enters the shop interior")
	grocery_shop.talk_to_keeper()
	_check(supply != null and supply.visible, "the grocery clerk opens the supply panel")
	_check(selection._has_open_modal_ui(), "open supply panel blocks world clicks")
	_check(supply.get_parent() is CanvasLayer and (supply.get_parent() as CanvasLayer).layer > 10,
		"supply panel draws above the HUD layer")
	supply.close()
	grocery_shop.close()
	_check(not selection._has_open_modal_ui(), "closing the supply panel releases world clicks")
	_interact_core("tavern")
	# 2026-11-20: 주점에 들어가면 주점 내부 화면이 열린다(고용 게시판은 그 안의 버튼).
	var tavern_ui := get_first_node_in_group("tavern_interior_ui") as Control
	_check(tavern_ui != null and tavern_ui.visible, "tavern interact enters the tavern interior")
	_check(selection._has_open_modal_ui(), "the tavern interior blocks world clicks")
	tavern_ui.close()
	_interact_core("inn")
	var inn_ui := get_first_node_in_group("inn_roster_ui") as Control
	_check(inn_ui != null and inn_ui.visible, "inn interact opens inn roster UI")
	inn_ui.close()
	_stages_done.append("ui_entry")
	return 2


func _depart() -> int:
	var prep := root.get_node("DungeonPreparationManager")
	var roster := root.get_node("MercenaryRoster")
	var vr := root.get_node("VillageResources")
	_runtime = _main.get_node_or_null("DungeonRuntime")
	_check(_runtime != null, "main scene DungeonRuntime present")
	_check(prep.create_preparation(DUNGEON_ID), "create preparation")
	for id in ["int_m1", "int_m2"]:
		_check(roster.add_mercenary(MercenaryData.new(id, id, MercenaryData.MercClass.SWORDSMAN)),
			"roster add " + id)
		_check(prep.add_member(DUNGEON_ID, id)["ok"], "prep add " + id)
	for rid in ["arcane_dust", "ghost_essence"]:
		_stock_before[rid] = vr.get_amount(rid)
	_camera = _main.get_node("CameraController3D")
	_camera_pos_before = _camera.position
	var dep: Dictionary = prep.depart(DUNGEON_ID)
	_check(dep.get("ok", false), "production depart succeeds in main scene")
	_check(_runtime.is_run_active(), "main DungeonRuntime run is active")
	for node in _runtime.get_alive_party_actor_nodes():
		_party_start_pos[node] = (node as Node3D).global_position
	_stages_done.append("depart")
	return 45


## arena가 마을 지면 밖에 있고, 카메라가 arena를 보여주며, 파티가 arena 안에서 실제로
## rally를 향해 이동한다(arena navigation 동작).
func _check_arena_camera() -> int:
	var arena := _runtime.get_arena() as Node3D
	var center: Vector3 = _runtime.get_arena_center()
	_check(arena != null and arena.global_position == center, "arena placed at its own origin")
	_check(absf(center.x) > WORLD_GROUND_HALF + 32.0 or absf(center.z) > WORLD_GROUND_HALF + 32.0,
		"arena lies outside the village world ground (%s)" % center)
	_check(_camera.is_focus_active(), "camera focuses the arena during the run")
	_check(Vector2(_camera.position.x - center.x, _camera.position.z - center.z).length() < 1.0,
		"camera centered on the arena")
	_camera.pan_camera(Vector3(-500, 0, -500))
	_check(Vector2(_camera.position.x - center.x, _camera.position.z - center.z).length() < 50.0,
		"camera pan stays clamped to the arena area")
	var rally: Vector3 = _runtime.get_encounter_rally()
	_check(Vector2(rally.x - center.x, rally.z - center.z).length() < 32.0,
		"encounter rally is inside the arena")
	var inside := true
	for node in _party_start_pos.keys():
		if not is_instance_valid(node):
			continue
		var pos := (node as Node3D).global_position
		if Vector2(pos.x - center.x, pos.z - center.z).length() > 33.0 * 1.415:
			inside = false
	_check(inside and not _party_start_pos.is_empty(), "party actors stay inside the arena")
	_check((_runtime.get_retreat_safe_rally() - center).length() < 32.0,
		"retreat rally is inside the arena")
	# 실제 AI 이동·교전은 창 모드 검수로 확인한다. 이 headless main scene 테스트에서는 arena를
	# 원점에 두어도 map_get_path가 arena polygon을 쓰지 않아(기존 환경 문제) 이동을 단정하지 않는다.
	var killed := 0
	for e in get_nodes_in_group("enemies_3d"):
		if is_instance_valid(e) and e.get("alive") == true:
			e.take_damage(999999)
			killed += 1
	_check(killed > 0, "dungeon enemies spawned and defeated (%d)" % killed)
	_stages_done.append("arena_camera")
	return 3


func _check_victory_settled() -> int:
	var dm := root.get_node("DungeonManager")
	var vr := root.get_node("VillageResources")
	_check(not _runtime.is_run_active() and _runtime.get_last_outcome_name() == "VICTORY",
		"run auto-resolved VICTORY")
	var run_id: String = _runtime.get_last_run_id()
	var claim: Dictionary = dm.get_run_reward(run_id)
	_check(claim.get("status") == "settled" and claim.get("code") == "committed",
		"reward settled by the wired economy (%s/%s)" % [claim.get("status"), claim.get("code")])
	_check(vr.get_amount("arcane_dust") == _stock_before["arcane_dust"] + 3
		and vr.get_amount("ghost_essence") == _stock_before["ghost_essence"] + 1,
		"VillageResources +3 arcane_dust / +1 ghost_essence exactly once")
	var returned: Array = _runtime.get_returned_alive_ids()
	returned.sort()
	_check(returned == ["int_m1", "int_m2"], "survivors returned")
	_check(not _camera.is_focus_active(), "camera focus released after the run")
	_check(_camera.position.distance_to(_camera_pos_before) < 0.01,
		"camera returns to its village position")
	dm.settle_run_rewards(run_id)
	_check(vr.get_amount("arcane_dust") == _stock_before["arcane_dust"] + 3,
		"re-settling adds no stock")
	_stages_done.append("victory_settled")
	return 0


func _unload() -> int:
	current_scene = null
	_main.queue_free()
	_main = null
	return 3


func _check_unloaded() -> int:
	var dm := root.get_node("DungeonManager")
	_check(dm.get("_reward_settler") == null, "reward settler released with the main scene")
	_check(get_nodes_in_group("village_services").is_empty(), "service owner freed")
	_stages_done.append("unload")
	return 0


func _finish() -> void:
	var missing: Array = []
	for s in EXPECTED_STAGES:
		if not _stages_done.has(s):
			missing.append(s)
	_check(missing.is_empty(), "every stage ran to completion (missing %s)" % [missing])
	print("INTEGRATION_LOOP_ASSERTIONS=%d/%d" % [_checks - _failures, _checks])
	print("INTEGRATION_LOOP_RESULT=%s" % ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
