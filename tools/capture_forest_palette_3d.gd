extends SceneTree

const DEFAULT_OUTPUT := "res://test_results/forest_palette_review.png"
const PIVOT := Vector3(120.0, 0.0, -450.0)
const ORTHO_SIZE := 250.0

var _camera: Camera3D
var _frames := 0
var _output := DEFAULT_OUTPUT


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="):
			_output = arg.trim_prefix("--output=")
	_start.call_deferred()


func _start() -> void:
	root.size = Vector2i(1600, 900)
	var main := (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
	root.add_child(main)
	if get_first_node_in_group("natural_world_3d") == null:
		push_error("Natural world failed to initialize")
		quit(1)
		return
	var controller := main.get_node("CameraController3D") as Node3D
	_camera = controller.get_camera()
	controller.set_process(false)
	controller.set_physics_process(false)
	controller.set_process_unhandled_input(false)
	controller.position = PIVOT
	_camera.size = ORTHO_SIZE
	_camera.position = _camera.basis * Vector3(0.0, 0.0, ORTHO_SIZE * 1.2)


func _process(_delta: float) -> bool:
	if _camera == null:
		return false
	_frames += 1
	if _frames < 180:
		return false
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		push_error("Forest palette capture returned no image")
		quit(1)
		return true
	var absolute := ProjectSettings.globalize_path(_output)
	DirAccess.make_dir_recursive_absolute(absolute.get_base_dir())
	var error := image.save_png(absolute)
	if error != OK:
		push_error("Forest palette screenshot failed: %s" % error_string(error))
		quit(1)
		return true
	print("FOREST_PALETTE_CAPTURE=PASS path=", absolute, " size=", image.get_size())
	quit()
	return true
