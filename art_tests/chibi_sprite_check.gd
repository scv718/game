extends SceneTree

## 치비 도트 용병 스프라이트(32·40px) 시험: 서쪽 들판에 세우고 앞줄은 통통 뛰며 걷게 한다. 옆에 AI 3D 용병·기존 용병·구울을 세워 비교한다.
## 스프라이트 1 텍셀 = 기본 줌(2)의 저해상도 1px(1/8 unit). 검수용, 커밋하지 않음.

const ORIGIN := Vector3(-85, 0, 4)
const IDS := ["militia_spearman", "hunter_archer", "herbalist"]
const FRAMES := 150

var _main: Node
var _f := 0
var _walkers := []


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)


func _process(d: float) -> bool:
	_f += 1
	if _f == 1:
		root.get_node("GameTime").set_auto_advance(false)
		root.get_node("ThreatSystem").set_auto_grow(false)
		_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
		root.add_child(_main)
		current_scene = _main
	elif _f == 2:
		var world: Node3D = _main.get_node("World3D")
		var x := -10.0
		for id in IDS:
			_sprite(world, "res://art_tests/chibi/%s_40.png" % id, ORIGIN + Vector3(x, 0, -6.0), false)
			_sprite(world, "res://art_tests/chibi/%s_32.png" % id, ORIGIN + Vector3(x, 0, 0.0), false)
			_sprite(world, "res://art_tests/chibi/%s_40.png" % id, ORIGIN + Vector3(x - 6.0, 0, 6.0), true)
			x += 6.0
		_model(world, "res://assets/production/ai_mercs/rigged_px/hunter_archer.glb", ORIGIN + Vector3(x, 0, -6.0))
		_model(world, ActorModel3D.MERC, ORIGIN + Vector3(x + 2.5, 0, -6.0))
		_model(world, "res://assets/production/ai_monsters/rigged_px/ghoul.glb", ORIGIN + Vector3(x + 5.0, 0, -6.0))
		var cam := _main.get_node("CameraController3D")
		cam.focus_area(ORIGIN + Vector3(0, 0, 0), Vector2(16, 10))
		cam._zoom_target = 2.0   # 기본 낮 줌: 스프라이트 1텍셀 = 저해상도 1px
	else:
		var t := _f / 24.0
		for w in _walkers:
			var s := w[0] as Sprite3D
			s.global_position.x += 1.6 * d
			s.global_position.y = absf(sin(t * TAU * 2.0 + w[1])) * 0.25
	if _f >= FRAMES:
		quit(0)
		return true
	return false


func _sprite(world: Node3D, path: String, pos: Vector3, walk: bool) -> void:
	var s := Sprite3D.new()
	s.texture = load(path)
	s.pixel_size = 0.125
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = false
	s.centered = false
	s.offset = Vector2(-s.texture.get_width() / 2.0, 0)
	world.add_child(s)
	s.global_position = pos
	if walk:
		_walkers.append([s, pos.x])


func _model(world: Node3D, path: String, pos: Vector3) -> void:
	var e := (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate() as Node3D
	world.add_child(e)
	e.global_position = pos
	e.process_mode = Node.PROCESS_MODE_DISABLED
	var visual := e.get_node("Visual") as Node3D
	var old := visual.get_node_or_null(ActorModel3D.PIVOT_NAME)
	if old != null:
		old.free()
	ActorModel3D.attach(visual, e.get_node("Visual/BodyVisual"), path)
