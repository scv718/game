extends SubViewportContainer

const Art := preload("res://scripts/herbal_art.gd")

var _viewport: SubViewport
var _pedestal: Node3D
var _item: Node3D
var _selected := ""


func _ready() -> void:
	name = "HerbalModelPreview"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	stretch_shrink = 1
	custom_minimum_size = Vector2(0, 72)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(256, 96)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_pedestal = Node3D.new()
	_viewport.add_child(_pedestal)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.size = 2.5
	_viewport.add_child(camera)
	camera.position = Vector3(2.4, 1.65, 3.6)
	camera.look_at(Vector3.ZERO)
	camera.make_current()
	var light := DirectionalLight3D.new()
	light.light_energy = 1.85
	light.rotation_degrees = Vector3(-37, -28, 0)
	_viewport.add_child(light)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("c7d6e9")
	fill.light_energy = 0.65
	fill.rotation_degrees = Vector3(28, 144, 0)
	_viewport.add_child(fill)
	visibility_changed.connect(_render)
	resized.connect(_render)
	hide()


func set_item(id: String) -> void:
	if id == _selected:
		return
	_selected = id
	if is_instance_valid(_item):
		_pedestal.remove_child(_item)
		_item.queue_free()
		_item = null
	var model := Art.model_for(id) if not id.is_empty() else null
	if model == null:
		hide()
		return
	_item = model.instantiate() as Node3D
	_pedestal.scale = Vector3.ONE
	_pedestal.position = Vector3.ZERO
	_pedestal.add_child(_item)
	var bound := AABB()
	var has_mesh := false
	for mesh in _item.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		bound = bound.merge(box) if has_mesh else box
		has_mesh = true
	if has_mesh:
		var factor := 1.6 / maxf(0.001, bound.get_longest_axis_size())
		_pedestal.scale = Vector3.ONE * factor
		_pedestal.position = -bound.get_center() * factor
	show()
	_render()


func _render() -> void:
	if is_instance_valid(_viewport) and is_visible_in_tree():
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
