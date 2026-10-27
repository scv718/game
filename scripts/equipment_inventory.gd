extends Node
class_name EquipmentInventory

signal item_changed(instance_id: String)

var _items: Dictionary = {}
var _creation_requests: Dictionary = {}
var _next_item_id := 0
var _busy := false


func create_item(request_id: String, definition_id: String, options: Dictionary = {}) -> Dictionary:
	if _busy:
		return _result(false, "busy", "", request_id)
	if not _valid_id(request_id) or not _valid_id(definition_id) or not _valid_data(options):
		return _result(false, "invalid_request", "", request_id)
	var signature := {"definition_id": definition_id, "options": options.duplicate(true)}
	if _creation_requests.has(request_id):
		var existing: Dictionary = _creation_requests[request_id]
		if existing.signature != signature:
			return _result(false, "request_conflict", "", request_id)
		return _result(true, "already_committed", existing.item_id, request_id)
	_next_item_id += 1
	var item_id := "equipment:%d:%d" % [get_instance_id(), _next_item_id]
	_items[item_id] = {"instance_id": item_id, "definition_id": definition_id, "options": options.duplicate(true), "bound_to": {}}
	_creation_requests[request_id] = {"signature": signature, "item_id": item_id}
	_busy = true
	item_changed.emit(item_id)
	_busy = false
	return _result(true, "committed", item_id, request_id)


func get_item(instance_id: String) -> Dictionary:
	return _items.get(instance_id, {}).duplicate(true)


func get_items() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in _items.values():
		result.append(item.duplicate(true))
	return result


func get_equipped_item_ids(mercenary_id: String) -> Dictionary:
	var result := {}
	for item in _items.values():
		var binding: Dictionary = item.bound_to
		if binding.get("mercenary_id") == mercenary_id:
			result[binding.slot] = item.instance_id
	return result


func bind_item(instance_id: String, mercenary_id: String, slot: String) -> Dictionary:
	if _busy:
		return _result(false, "busy", instance_id)
	if not _valid_id(instance_id) or not _valid_id(mercenary_id) or not _valid_id(slot):
		return _result(false, "invalid_request", instance_id)
	if not _items.has(instance_id):
		return _result(false, "not_found", instance_id)
	var binding := {"mercenary_id": mercenary_id, "slot": slot}
	var current: Dictionary = _items[instance_id].bound_to
	if current == binding:
		return _result(true, "already_committed", instance_id)
	if not current.is_empty():
		return _result(false, "item_bound", instance_id)
	var previous_id := String(get_equipped_item_ids(mercenary_id).get(slot, ""))
	if not previous_id.is_empty():
		_items[previous_id].bound_to = {}
	_items[instance_id].bound_to = binding
	_busy = true
	if not previous_id.is_empty():
		item_changed.emit(previous_id)
	item_changed.emit(instance_id)
	_busy = false
	var result := _result(true, "committed", instance_id)
	result["previous_item_id"] = previous_id
	return result


func unbind_item(instance_id: String, mercenary_id: String, slot: String) -> Dictionary:
	if _busy:
		return _result(false, "busy", instance_id)
	if not _valid_id(instance_id) or not _valid_id(mercenary_id) or not _valid_id(slot):
		return _result(false, "invalid_request", instance_id)
	if not _items.has(instance_id):
		return _result(false, "not_found", instance_id)
	var binding: Dictionary = _items[instance_id].bound_to
	if binding.is_empty():
		return _result(true, "already_committed", instance_id)
	if binding != {"mercenary_id": mercenary_id, "slot": slot}:
		return _result(false, "request_conflict", instance_id)
	_items[instance_id].bound_to = {}
	_busy = true
	item_changed.emit(instance_id)
	_busy = false
	return _result(true, "committed", instance_id)


func _valid_id(value: String) -> bool:
	return not value.strip_edges().is_empty()


func _valid_data(value: Variant, depth: int = 0) -> bool:
	if depth > 16:
		return false
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_STRING:
			return true
		TYPE_FLOAT:
			return not is_nan(value) and not is_inf(value)
		TYPE_ARRAY:
			for child in value:
				if not _valid_data(child, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			for key in value:
				if typeof(key) != TYPE_STRING or not _valid_data(value[key], depth + 1):
					return false
			return true
	return false


func _result(ok: bool, code: String, item_id: String, request_id: String = "") -> Dictionary:
	return {"ok": ok, "code": code, "applied": ok and code == "committed", "item_id": item_id, "request_id": request_id}
