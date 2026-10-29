extends Gate3D

var passage_size := Vector2(6.0, 1.0)
var door_height := 3.5


func get_footprint_size() -> Vector2:
	return passage_size / WorldCoords3D.PX_TO_UNIT


func _apply_footprint() -> void:
	super._apply_footprint()
	var visual := get_node_or_null("Visual/BodyMesh") as MeshInstance3D
	if visual != null and visual.mesh is BoxMesh:
		(visual.mesh as BoxMesh).size = Vector3(passage_size.x, door_height, passage_size.y)
		visual.position.y = door_height * 0.5


func _apply_state_visual() -> void:
	super._apply_state_visual()
	var visual := get_node_or_null("Visual/BodyMesh") as MeshInstance3D
	if visual != null:
		visual.visible = not is_open()
