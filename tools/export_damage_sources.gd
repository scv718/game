extends SceneTree

const OUTPUT := "D:/game-art/building_damage_20261104/source"

func _initialize() -> void:
	call_deferred("_export")

func _export() -> void:
	DirAccess.make_dir_recursive_absolute(OUTPUT)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	for building in get_nodes_in_group("core_buildings_3d"):
		_write(building.get_node("Visual"), building.get_core_type())
	for role in ["lumberyard", "quarry", "farm"]:
		var building: Node = load("res://scenes/%s_3d.tscn" % role).instantiate()
		main.get_node("World3D").add_child(building)
		_write(building.get_node("Visual"), role)
	print("DAMAGE_SOURCE_EXPORT=COMPLETE")
	quit()

func _write(visual: Node3D, role: String) -> void:
	var copy := visual.duplicate()
	_prune_hidden(copy)
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var result := document.append_from_scene(copy, state)
	if result == OK:
		result = document.write_to_filesystem(state, OUTPUT + "/" + role + ".glb")
	print("DAMAGE_SOURCE_%s=%s" % [role, result])
	copy.free()

func _prune_hidden(node: Node) -> void:
	for child in node.get_children():
		if child is Node3D and not child.visible:
			child.free()
		else:
			_prune_hidden(child)
