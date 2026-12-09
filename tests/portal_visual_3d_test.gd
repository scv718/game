extends SceneTree

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var main := (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	await process_frame
	var portal := main.get_node_or_null("World3D/WorldContent3D/DistantPortal") as Node3D
	_check(portal != null, "the west portal exists in the main scene")
	if portal != null:
		var core := portal.get_node_or_null("AbyssCore") as MeshInstance3D
		_check(core != null and core.mesh is QuadMesh and core.is_visible_in_tree(), "the west rift is a visible quad")
		if core != null:
			var material := core.material_override as ShaderMaterial
			_check(material != null and material.shader == load("res://shaders/west_sky_rift.gdshader"), "the west rift uses its sky-rift shader")
			_check(is_equal_approx(core.global_position.x, WorldCoords3D.WEST_GATE_THRESHOLD_X), "the west rift is placed on the west threshold")
		_check(not portal is CollisionObject3D and portal.find_children("*", "CollisionObject3D", true, false).is_empty(), "the portal adds no collision geometry")
	print("PORTAL_VISUAL_3D_RESULT=%s" % ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		print("FAIL: " + message)
