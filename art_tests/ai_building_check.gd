extends SceneTree

## 건물 AI 시험: 기존 병영(hero_barracks) 2채 옆에 AI 병영을 세운다. 위쪽 = 도트풍 질감, 아래쪽 = AI 질감 그대로.
## 낮/밤 촬영. 검수용, 커밋하지 않음.

const OUT := "D:/game-art/buildings_ai/game_check/"
const DIR := "res://assets/production/ai_buildings/"
const NORTH := Vector3(-80.5, 0, -22.4)
const SOUTH := Vector3(-80.5, 0, 25.2)

var _main: Node
var _f := 0
var _step := 0
var _wait := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	_f += 1
	if _f < _wait:
		return false
	var cam: Node = _main.get_node("CameraController3D") if _main != null else null
	match _step:
		0:
			root.get_node("GameTime").set_auto_advance(false)
			root.get_node("ThreatSystem").set_auto_grow(false)
			_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
			root.add_child(_main)
			current_scene = _main
			_next(60)
		1:
			var world: Node3D = _main.get_node("World3D")
			_place(world, "barracks_px", NORTH, true)
			_place(world, "barracks_raw", SOUTH, false)
			for p in [NORTH, SOUTH]:
				for i in 2:
					var m := (load("res://scenes/mercenary_3d.tscn") as PackedScene).instantiate() as Node3D
					world.add_child(m)
					m.global_position = p + Vector3(-6.5 + i * 1.2, 0, 5.5)
					m.process_mode = Node.PROCESS_MODE_DISABLED
			cam.focus_area(NORTH + Vector3(-6.5, 0, 0), Vector2(26, 15))
			_next(150)
		2:
			_shot("north_px")
			cam.focus_area(SOUTH + Vector3(-6.5, 0, 0), Vector2(26, 15))
			_next(150)
		3:
			_shot("south_raw")
			var gt := root.get_node("GameTime")
			gt.advance(gt.get_phase_duration() - gt.get_phase_elapsed() + 0.5)
			_next(200)
		4:
			cam.focus_area(NORTH + Vector3(-6.5, 0, 0), Vector2(26, 15))
			_next(150)
		5:
			_shot("north_px_night")
			_next(1)
		_:
			quit(0)
			return true
	return false


func _place(world: Node3D, id: String, pos: Vector3, nearest: bool) -> void:
	var b := (load(DIR + id + ".glb") as PackedScene).instantiate() as Node3D
	world.add_child(b)
	b.global_position = pos
	b.rotation.y = 0.0
	_mat(b, nearest)


func _mat(node: Node, nearest: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var mat := (mi.mesh.surface_get_material(s) as StandardMaterial3D).duplicate() as StandardMaterial3D
			mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			mat.roughness = 1.0
			if nearest:
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			mi.set_surface_override_material(s, mat)
	for c in node.get_children():
		_mat(c, nearest)


func _next(frames: int) -> void:
	_step += 1
	_wait = _f + frames


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("SHOT ", name)
