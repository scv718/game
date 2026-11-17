extends SceneTree

## PixelLab 8방향 스프라이트를 실제 게임 카메라에 세워 본다. 앞줄은 서 있고, 뒷줄은 원을 그리며 걸어 방향이 바뀌는지 본다(걷기 프레임 없음). 검수용, 커밋하지 않음.

const ROOT := "res://art_tests/pixellab/"
const IDS := ["twin", "spear2", "t48"]
const DIRS := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
const ORIGIN := Vector3(-85, 0, 4)
const FRAMES := 170
const PIXEL := 0.125

var _main: Node
var _f := 0
var _walkers := []
var _tex := {}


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
		for id in IDS:
			for dir in DIRS:
				_tex[id + dir] = load(ROOT + id + "/" + dir + ".png")
		# 왼쪽: 64px 2명, 오른쪽: 48px 1명. 아래: 48px 12명을 분대처럼 세워 겹침을 본다.
		_sprite(world, "twin", "south", ORIGIN + Vector3(-9, 0, -4))
		_sprite(world, "spear2", "south", ORIGIN + Vector3(-3, 0, -4))
		_sprite(world, "t48", "south", ORIGIN + Vector3(3, 0, -4))
		for i in 12:
			_sprite(world, "t48", DIRS[i % 8], ORIGIN + Vector3(-9 + (i % 6) * 3.2, 0, 3 + (i / 6) * 3.5))
		var w := _sprite(world, "t48", "south", ORIGIN + Vector3(8, 0, -4))
		_walkers.append([w, "t48", ORIGIN + Vector3(8, 0, -4), 0.0])
		_main.get_node("CameraController3D").focus_area(ORIGIN + Vector3(0, 0, -3), Vector2(16, 10))
	else:
		for w in _walkers:
			w[3] += d * 1.2
			var s := w[0] as Sprite3D
			s.global_position = (w[2] as Vector3) + Vector3(cos(w[3]), 0, sin(w[3])) * 2.0
			# 진행 방향 = 원의 접선. 화면 동쪽 0, 남쪽(+Z) 시계 방향으로 8등분한다.
			var a: float = fposmod(w[3] + PI / 2.0, TAU)
			s.texture = _tex[w[1] + DIRS[int(round(a / (TAU / 8.0))) % 8]]
	if _f >= FRAMES:
		quit(0)
		return true
	return false


func _sprite(world: Node3D, id: String, dir: String, pos: Vector3) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = _tex[id + dir]
	s.pixel_size = PIXEL
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = false
	world.add_child(s)
	s.global_position = pos + Vector3(0, s.texture.get_height() * PIXEL / 2.0, 0)
	return s
