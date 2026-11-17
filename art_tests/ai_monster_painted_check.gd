extends SceneTree

## 질감 모델로 칠한 AI 몬스터 20종을 실제 적 액터(enemy_3d)에 입혀 서쪽 성문 밖 들판에
## 키 순서로 세 줄(작은 것 앞, 큰 것 뒤)로 세우고 게임 카메라로 낮/밤 촬영한다. 검수용, 커밋하지 않음.

const OUT := "D:/game-art/monsters_ai/xl/game_check/"
## 모드(-- 뒤 인자): raw = 도트 처리 + AI 질감, nopixel = 도트 처리 끔, px = 도트 처리 + 도트풍 질감
var MODE := (OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "raw") as String
var DIR := "res://assets/production/ai_monsters/painted_%s/" % MODE.replace("px1", "px") if MODE.begins_with("px") else "res://assets/production/ai_monsters/painted/"
const ORIGIN := Vector3(-85, 0, 4)
# [줄 z, [[id, 가로폭]...]]
const ROWS := [
	[4.0, [["plague_rat", 1.42], ["bone_crawler", 1.30], ["flayed_hound", 0.54], ["rift_imp", 1.40], ["carrion_crow", 1.98],
		["husk", 0.82], ["ghoul", 1.62], ["hollow_cultist", 1.68], ["rot_zombie", 1.38], ["blood_witch", 1.51]]],
	[-1.5, [["bog_horror", 2.52], ["death_knight", 1.31], ["wraith", 1.18], ["fallen_captain", 1.50], ["lich_king", 2.50],
		["flesh_abomination", 3.81], ["rift_ogre", 4.67], ["bone_golem", 4.01]]],
	[-10.0, [["abyss_maw", 9.58], ["rift_sovereign", 9.24]]],
]
const GAP := 0.7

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
			if MODE == "nopixel":
				for pv in get_nodes_in_group("pixel_view_3d"):
					pv.set_enabled(false)
			_next(60)
		1:
			var world: Node3D = _main.get_node("World3D")
			for row in ROWS:
				var total := 0.0
				for u in row[1]:
					total += u[1] + GAP
				var x := -total / 2.0
				for u in row[1]:
					x += (u[1] + GAP) / 2.0
					_place(world, u[0], ORIGIN + Vector3(x, 0, row[0]))
					x += (u[1] + GAP) / 2.0
			for i in 2:
				var m := (load("res://scenes/mercenary_3d.tscn") as PackedScene).instantiate() as Node3D
				world.add_child(m)
				m.global_position = ORIGIN + Vector3(-11.5 + i * 1.2, 0, 4)
				m.process_mode = Node.PROCESS_MODE_DISABLED
			cam.focus_area(ORIGIN + Vector3(0, 0, -2), Vector2(32, 22))
			_next(150)
		2:
			_shot("painted_day_wide")
			cam.focus_area(ORIGIN + Vector3(-5, 0, 3), Vector2(13, 7))
			_next(120)
		3:
			_shot("painted_day_front_left")
			cam.focus_area(ORIGIN + Vector3(5, 0, 2), Vector2(14, 8))
			_next(120)
		4:
			_shot("painted_day_front_right")
			cam.focus_area(ORIGIN + Vector3(0, 0, -5), Vector2(26, 16))
			_next(120)
		5:
			_shot("painted_day_back")
			var gt := root.get_node("GameTime")
			gt.advance(gt.get_phase_duration() - gt.get_phase_elapsed() + 0.5)
			_next(200)
		6:
			cam.focus_area(ORIGIN + Vector3(0, 0, -2), Vector2(32, 22))
			_next(150)
		7:
			_shot("painted_night_wide")
			_next(1)
		_:
			quit(0)
			return true
	return false


func _place(world: Node3D, id: String, pos: Vector3) -> void:
	var e := (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate() as Node3D
	world.add_child(e)
	e.global_position = pos
	e.process_mode = Node.PROCESS_MODE_DISABLED
	var visual := e.get_node("Visual") as Node3D
	var old := visual.get_node_or_null(ActorModel3D.PIVOT_NAME)
	if old != null:
		old.free()
	ActorModel3D.attach(visual, e.get_node("Visual/BodyVisual"), DIR + id + ".glb")
	visual.rotation.y = PI
	if MODE.begins_with("px"):
		_nearest(visual)


func _next(frames: int) -> void:
	_step += 1
	_wait = _f + frames


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OUT + MODE + "_" + name + ".png")
	print("SHOT ", name)


func _nearest(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var mat := mi.get_surface_override_material(s) as StandardMaterial3D
			if mat != null:
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for c in node.get_children():
		_nearest(c)
