extends SceneTree

const InventoryScript := preload("res://scripts/equipment_inventory.gd")
const EXPECTED_CHECKS := 30

var _checks := 0
var _failures := 0
var _inventory: Node
var _capture_changes := false
var _nested_result: Dictionary = {}
var _observed: Array = []
var _first_id := ""
var _second_id := ""
var _third_id := ""


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("PASS: " + label)
	else:
		_failures += 1
		print("FAIL: " + label)


func _run() -> void:
	_inventory = InventoryScript.new()
	root.add_child(_inventory)
	_inventory.item_changed.connect(_on_item_changed)
	var options := {"quality": 2, "bonuses": {"attack": 3.5}, "tags": ["test"]}
	var created: Dictionary = _inventory.create_item("loot:1", "test_sword", options)
	_first_id = created.item_id
	_check(created.ok and created.applied and not _first_id.is_empty(), "individual item receives a unique instance identity")
	var first: Dictionary = _inventory.get_item(_first_id)
	_check(first.definition_id == "test_sword" and first.bound_to.is_empty(), "new item stores its definition and starts unbound")
	options.bonuses.attack = 999.0
	_check(_inventory.get_item(_first_id).options.bonuses.attack == 3.5, "original nested option data cannot mutate the inventory")
	first.options.tags.append("injected")
	first.bound_to["mercenary_id"] = "injected"
	_check(_inventory.get_item(_first_id).options.tags == ["test"] and _inventory.get_item(_first_id).bound_to.is_empty(), "item queries return deep copies")
	var replay: Dictionary = _inventory.create_item("loot:1", "test_sword", {"quality": 2, "bonuses": {"attack": 3.5}, "tags": ["test"]})
	_check(replay.ok and not replay.applied and replay.item_id == _first_id and _inventory.get_items().size() == 1, "repeated loot request returns the same real item")
	replay = _inventory.create_item("loot:1", "test_sword", {"quality": 3})
	_check(not replay.ok and replay.code == "request_conflict" and _inventory.get_items().size() == 1, "changed loot payload cannot duplicate or replace an item")
	created = _inventory.create_item("loot:2", "test_sword", {})
	_second_id = created.item_id
	_check(created.ok and _first_id != _second_id and _inventory.get_items().size() == 2, "two swords of one definition remain distinct instances")
	created = _inventory.create_item("loot:3", "test_sword", {})
	_third_id = created.item_id
	var result: Dictionary = _inventory.bind_item(_first_id, "merc:A", "slot:primary")
	_check(result.ok and result.applied and _inventory.get_equipped_item_ids("merc:A").get("slot:primary") == _first_id, "binding creates the sole authoritative slot reference")
	result = _inventory.bind_item(_first_id, "merc:A", "slot:primary")
	_check(result.ok and not result.applied and result.code == "already_committed", "repeated binding is idempotent")
	result = _inventory.bind_item(_first_id, "merc:B", "slot:primary")
	_check(not result.ok and result.code == "item_bound" and _inventory.get_equipped_item_ids("merc:B").is_empty(), "one real item cannot belong to two mercenaries")
	result = _inventory.bind_item(_first_id, "merc:A", "slot:secondary")
	_check(not result.ok and _inventory.get_equipped_item_ids("merc:A").size() == 1, "one real item cannot occupy two slots")
	_inventory.bind_item(_third_id, "merc:B", "slot:primary")
	result = _inventory.bind_item(_third_id, "merc:A", "slot:primary")
	_check(not result.ok and _inventory.get_equipped_item_ids("merc:A")["slot:primary"] == _first_id, "failed replacement preserves the existing binding")
	_capture_changes = true
	result = _inventory.bind_item(_second_id, "merc:A", "slot:primary")
	_capture_changes = false
	_check(result.ok and result.previous_item_id == _first_id, "successful replacement identifies the previous real item")
	_check(_inventory.get_item(_first_id).bound_to.is_empty() and _inventory.get_equipped_item_ids("merc:A")["slot:primary"] == _second_id, "replacement unbinds the old item without deleting it")
	_check(_observed.size() == 2 and _observed.all(func(value: bool) -> bool: return value), "both replacement notifications observe final consistent bindings")
	_check(_nested_result.get("code") == "busy", "change observers cannot reenter an inventory mutation")
	_check(_inventory.get_items().size() == 3, "replacement does not mint or destroy equipment")
	var slot_copy: Dictionary = _inventory.get_equipped_item_ids("merc:A")
	slot_copy["slot:primary"] = "fake"
	_check(_inventory.get_equipped_item_ids("merc:A")["slot:primary"] == _second_id, "slot projection edits cannot rewrite ownership")
	result = _inventory.unbind_item(_second_id, "merc:B", "slot:primary")
	_check(not result.ok and result.code == "request_conflict" and not _inventory.get_item(_second_id).bound_to.is_empty(), "a different mercenary cannot release another binding")
	result = _inventory.unbind_item(_second_id, "merc:A", "slot:secondary")
	_check(not result.ok and not _inventory.get_item(_second_id).bound_to.is_empty(), "a different slot cannot release the item")
	result = _inventory.unbind_item(_second_id, "merc:A", "slot:primary")
	_check(result.ok and result.applied and _inventory.get_equipped_item_ids("merc:A").is_empty(), "unbinding restores the real item to unbound inventory")
	result = _inventory.unbind_item(_second_id, "merc:A", "slot:primary")
	_check(result.ok and not result.applied, "repeated unbinding has no second effect")
	var list_copy: Array = _inventory.get_items()
	list_copy[0].definition_id = "injected"
	_check(_inventory.get_item(_first_id).definition_id == "test_sword", "inventory listing also returns deep copies")
	result = _inventory.bind_item("missing", "merc:A", "slot:primary")
	_check(not result.ok and result.code == "not_found" and _inventory.get_item("missing").is_empty(), "unknown item identity fails without creating an item")
	result = _inventory.bind_item(_second_id, " ", "slot:primary")
	_check(not result.ok and result.code == "invalid_request", "blank mercenary identity is rejected")
	result = _inventory.create_item("", "test_sword", {})
	_check(not result.ok and result.code == "invalid_request", "item creation requires a replay identity")
	result = _inventory.create_item("loot:empty_definition", " ", {})
	_check(not result.ok, "blank definition identity is rejected")
	result = _inventory.create_item("loot:node", "test_sword", {"actor": _inventory})
	_check(not result.ok and _inventory.get_items().size() == 3, "actor references are rejected from inventory options")
	result = _inventory.create_item("loot:nonfinite", "test_sword", {"attack": INF})
	_check(not result.ok and result.code == "invalid_request", "nonfinite option values are rejected")
	var nested := {}
	for index in range(18):
		nested = {"nested": nested}
	result = _inventory.create_item("loot:too_deep", "test_sword", nested)
	_check(not result.ok and _inventory.get_items().size() == 3, "invalid deeply nested data does not create partial items")
	_inventory.free()
	print("EQUIPMENT_INVENTORY_ASSERTIONS=%d/%d" % [_checks, EXPECTED_CHECKS])
	var passed := _failures == 0 and _checks == EXPECTED_CHECKS
	print("EQUIPMENT_INVENTORY_RESULT=" + ("PASS" if passed else "FAIL"))
	quit(0 if passed else 1)


func _on_item_changed(_instance_id: String) -> void:
	if not _capture_changes:
		return
	_observed.append(_inventory.get_item(_first_id).bound_to.is_empty() and _inventory.get_equipped_item_ids("merc:A").get("slot:primary") == _second_id)
	_nested_result = _inventory.bind_item(_first_id, "merc:C", "slot:primary")
