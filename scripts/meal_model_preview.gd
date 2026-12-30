extends SubViewportContainer

var _viewport: SubViewport
var _camera: Camera3D
var _model: Node3D
var _id := ""


func _ready() -> void:
	name = "MealModelPreview"
	hide()
	custom_minimum_size = Vector2(124, 102)
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.79, 0.76, 0.73)
	environment.environment.ambient_light_energy = 0.7
	_viewport.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, -48, 0)
	_viewport.add_child(light)
	_camera = Camera3D.new()
	_camera.fov = 32.0
	_viewport.add_child(_camera)
	_camera.make_current()


func show_meal(id: String) -> void:
	if id == _id:
		return
	_id = id
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	hide()
	if is_instance_valid(_model):
		_viewport.remove_child(_model)
		_model.queue_free()
		_model = null
	var path := "res://food_assets/models/" + id + ".glb"
	if DisplayServer.get_name() == "headless" or not FileAccess.file_exists(path):
		return
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(path, state) != OK:
		return
	_model = document.generate_scene(state) as Node3D
	if _model == null:
		return
	_viewport.add_child(_model)
	var bounds := AABB()
	for mesh in _model.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = mesh.global_transform * mesh.get_aabb()
		bounds = box if not bounds.has_volume() else bounds.merge(box)
	if not bounds.has_volume():
		return
	var center := bounds.get_center()
	var distance := maxf(bounds.size.length(), 0.15) * 1.6
	_camera.look_at_from_position(center + Vector3(0.72, 0.75, 1.0).normalized() * distance, center)
	show()
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
