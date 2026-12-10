extends SceneTree

## 2026-12-11 룬 재료: 농장(룬꽃) → 보유 → 제단 재료 칸·합성 소비, 시장 판매가 마을 규모에 따라 열림, 저장·불러오기.
## 던전 보스의 마력 결정은 tests/dungeon_rune_test.gd에서 본다.

const SLOT := "test_rune_materials"
const ItemIcons := preload("res://scripts/item_icons.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _boot() -> Node:
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(30)
	var service: Node = get_first_node_in_group("save_game_3d")
	while service == null or not service.is_ready():
		await _frames(2)
		service = get_first_node_in_group("save_game_3d")
	return main


func _shelf_has(supply: Node, node_name: String) -> bool:
	return supply._shelf.get_node_or_null(node_name) != null


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var main_a := await _boot()

	for id in Runes3D.MATERIALS:
		_check(ItemIcons.texture_for(id) != null, "%s has an item icon" % Runes3D.name_of(id))

	# ── 농장: 룬꽃 심기 → 수확 → 보유 ──
	# 기본 마을엔 농장이 없어 실제 건설 배치(길찾기 다시 굽기 포함)로 짓는다.
	var placement: Node = main_a.get_node("BuildingPlacement3D")
	placement._set_building_type("farm")
	var site := Vector3.INF
	for x in range(-100, 100, 12):
		for z in range(-100, 100, 12):
			var candidate: Vector3 = placement._snap_cell_center(Vector3(x, 0, z))
			if site == Vector3.INF and placement._is_valid_position(candidate):
				site = candidate
	res.add("wood", 50)
	var farms_before := get_nodes_in_group("farms_3d").size()
	placement._try_place_at(site)
	await _frames(5)
	var farm: Node = get_nodes_in_group("farms_3d").back() if get_nodes_in_group("farms_3d").size() > farms_before else null
	_check(farm != null, "a farm is built through the real placement (%s)" % site)
	_check(farm.plant_crop("runebloom"), "a farm can plant rune blooms")
	await _frames(2)
	var crop: Node = farm.get_crops()[0] if not farm.get_crops().is_empty() else null
	_check(crop != null and crop.raw_resource_id == "runebloom", "rune bloom plots yield the rune material")
	# 실제 농부를 배치해 걸어가 수확하고 창고(VillageResources)에 넣을 때까지 기다린다.
	var farmer := WorkerData.new("rune_bloom_farmer", "룬꽃 농부", WorkerData.Job.FARMER)
	var workers := root.get_node("WorkerRoster")
	_check(workers.add_worker(farmer) and workers.assign_worker(farmer, farm), "a real farmer is assigned to the rune bloom farm")
	var before: int = res.get_amount("runebloom")
	var picked := false
	Engine.time_scale = 4.0
	for i in 6000:
		await physics_frame
		if not picked and get_nodes_in_group("farmers_3d").any(func(f): return is_instance_valid(f) and int(f.get("carried_amount")) > 0):
			picked = true
		if res.get_amount("runebloom") > before:
			break
	Engine.time_scale = 1.0
	_check(picked, "the farmer walks to a grown rune bloom and carries it")
	_check(res.get_amount("runebloom") > before, "the farmer deposits rune blooms into village stock (%d → %d)" % [before, res.get_amount("runebloom")])
	workers.unassign(farmer)

	# ── 시장: 마을 규모에 따라 판매 품목이 바뀐다 ──
	res.add("gold", 1000)
	var supply: Node = get_first_node_in_group("village_supply_ui")
	_check(TownScale3D.tier(self) == 0, "the test village starts as a hamlet (houses %d)" % SquadCapacity.house_count(self))
	supply.open_section("trade")
	supply._set_category("룬 재료")
	await _frames(2)
	_check(_shelf_has(supply, "Product_runebloom"), "the market sells rune blooms in a hamlet")
	_check(_shelf_has(supply, "Locked_mana_crystal") and not _shelf_has(supply, "Product_mana_crystal"), "mana crystals are shown locked in a hamlet")
	var gold: int = res.get_amount("gold")
	supply._on_trade("mana_crystal", "buy")
	_check(res.get_amount("mana_crystal") == 0 and res.get_amount("gold") == gold, "a locked material cannot be bought")
	res.add("mana_crystal", 1)  # 던전에서 얻은 결정이라 치고: 잠긴 동안은 팔기도 막힌다(현재 동작, 미결)
	supply._on_trade("mana_crystal", "sell")
	_check(res.get_amount("mana_crystal") == 1 and res.get_amount("gold") == gold, "a locked material cannot be sold either (current behavior)")
	res.spend("mana_crystal", 1)
	var fillers: Array = []
	while TownScale3D.tier(self) < 1:
		var h := Node3D.new()
		h.add_to_group("houses_3d")
		main_a.add_child(h)
		fillers.append(h)
	supply.open_section("trade")
	supply._set_category("룬 재료")
	await _frames(2)
	_check(_shelf_has(supply, "Product_mana_crystal") and not _shelf_has(supply, "Locked_mana_crystal"), "a bigger village unlocks mana crystals at the market")
	supply._on_trade("mana_crystal", "buy")
	await _frames(2)
	_check(res.get_amount("mana_crystal") == 1 and res.get_amount("gold") == gold - int(Runes3D.MATERIALS.mana_crystal.buy), "mana crystals can be bought once unlocked")
	var blooms: int = res.get_amount("runebloom")
	supply._on_trade("runebloom", "buy")
	await _frames(2)
	_check(res.get_amount("runebloom") == blooms + 1, "rune blooms can be bought (%d)" % res.get_amount("runebloom"))
	res.spend("runebloom", res.get_amount("runebloom"))
	res.add("runebloom", 2)  # 제단 검사용으로 정확히 2개
	for h in fillers:
		h.queue_free()
	supply.visible = false

	# ── 룬 제단: 재료 칸과 합성 소비 ──
	Runes3D.find_smith(self).set_meta(Runes3D.META_LEVEL, 2)
	res.add("rune_known_steam", 1)
	res.add("rune_fire", 1)
	res.add("rune_water", 1)
	var shop: Node = load("res://scripts/shop_interior_ui.gd").open_in(self, "svc_runesmith")  # 클래스 이름으로 부르면 오토로드 전에 카메라 스크립트까지 컴파일된다
	shop.use_station()
	await _frames(2)
	var mats: Node = shop.find_child("Mats_steam", true, false)
	var bloom_chip: Node = mats.get_node_or_null("Mat_runebloom") if mats != null else null
	_check(mats != null and mats.get_node_or_null("Mat_rune_fire") != null and mats.get_node_or_null("Mat_rune_water") != null and bloom_chip != null,
			"the fusion row shows its rune and material ingredients")
	_check(bloom_chip != null and bloom_chip.get_child(0) is TextureRect and (bloom_chip.get_child(1) as Label).text == "룬꽃 ×2 (보유 2)" and (bloom_chip.get_child(1) as Label).tooltip_text == "룬꽃: 필요 2 · 보유 2",
			"ingredient chips show the icon, needed amount and owned amount (%s)" % ((bloom_chip.get_child(1) as Label).text if bloom_chip else ""))
	var fuse: Button = shop.find_child("Fuse_steam", true, false)
	_check(fuse != null and not fuse.disabled, "steam can be fused with the materials in stock")
	fuse.pressed.emit()
	await _frames(2)
	_check(int(Runes3D.stock(self).get("steam", 0)) == 1 and res.get_amount("runebloom") == 0, "fusing spends the rune blooms")
	_check(Runes3D.fuse_block(self, "steam").begins_with("불의 룬") or Runes3D.fuse_block(self, "steam").contains("룬꽃"), "without materials fusing is blocked (%s)" % Runes3D.fuse_block(self, "steam"))
	res.add("rune_fire", 1)
	res.add("rune_water", 1)
	_check(Runes3D.fuse_block(self, "steam") == "룬꽃 부족", "the block names the missing rune material (%s)" % Runes3D.fuse_block(self, "steam"))
	shop.close()

	# ── 저장·불러오기 ──
	res.add("runebloom", 3)
	var saved_blooms: int = res.get_amount("runebloom")
	var service: Node = get_first_node_in_group("save_game_3d")
	_check(service.save_slot(SLOT), "saving with rune materials works")
	res.spend("runebloom", res.get_amount("runebloom"))
	res.spend("mana_crystal", res.get_amount("mana_crystal"))
	main_a.queue_free()
	await _frames(2)
	await _boot()
	service = get_first_node_in_group("save_game_3d")
	_check(service.load_slot_now(SLOT), "the slot loads into a fresh world")
	await _frames(10)
	farm = get_first_node_in_group("farms_3d")
	_check(res.get_amount("runebloom") == saved_blooms and res.get_amount("mana_crystal") == 1, "rune materials survive save/load (%d, %d)" % [res.get_amount("runebloom"), res.get_amount("mana_crystal")])
	_check(farm != null and farm.crop_definition.id == "runebloom", "the farm keeps growing rune blooms after loading")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(load("res://scripts/save_game_3d.gd").slot_path(SLOT)))
	print("RUNE_MATERIALS checks=%d failures=%d" % [checks, failures])
	print("RUNE_MATERIALS_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(1 if failures > 0 else 0)
