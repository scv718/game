extends SceneTree

## 건물·성벽을 BUILDING_SCALE배로 키운 겉모습을 48px 스프라이트와 함께 찍는다. 충돌·길찾기는 그대로라 겉모습 검수용이다. 커밋하지 않음.

const OUT := "D:/game-art/scale_test/"
const BUILDINGS := ["Keep", "Tavern", "Inn", "Grocery", "EquipmentShop"]
const VIEWS := [["gate", Vector3(-105, 0, 6)], ["town", Vector3(0, 0, -7.5)]]
const PIXEL := 0.125

var _s := 1.0
var _main: Node
var _f := 0
var _wait := 0
var _i := 0
var _shoot := false
var _n := 0


func _initialize() -> void:
	_s = float(OS.get_environment("BUILDING_SCALE")) if OS.has_environment("BUILDING_SCALE") else 1.0
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)


func _process(_d: float) -> bool:
	_f += 1
	if _f < _wait:
		return false
	if _main == null:
		root.get_node("GameTime").set_auto_advance(false)
		root.get_node("ThreatSystem").set_auto_grow(false)
		_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
		root.add_child(_main)
		current_scene = _main
		_wait = _f + 30
		return false
	if _f < 40:
		return false
	if _i == 0 and not _shoot:
		_setup()
	if _i >= VIEWS.size():
		quit(0)
		return true
	if _shoot:
		root.get_viewport().get_texture().get_image().save_png(OUT + "s%.1f_%s.png" % [_s, VIEWS[_i][0]])
		_shoot = false
		_i += 1
		return false
	if _i < VIEWS.size():
		_main.get_node("CameraController3D").focus_area(VIEWS[_i][1], Vector2(16, 10))
		_shoot = true
		_wait = _f + 90
	return false


func _setup() -> void:
	var world: Node3D = _main.get_node("World3D")
	for n in BUILDINGS:
		var v := world.get_node_or_null(n + "/Visual") as Node3D
		if v != null:
			v.scale = Vector3.ONE * _s
	for path in ["WorldContent3D/TownWall3D", "WorldContent3D/TownFill3D"]:
		for c in world.get_node(path).get_children():
			if c is Node3D:
				(c as Node3D).scale *= _s
	for v in VIEWS:
		for i in 6:
			_sprite(world, (v[1] as Vector3) + Vector3(-8 + i * 3.4, 0, 6))


func _sprite(world: Node3D, pos: Vector3) -> void:
	var s := Sprite3D.new()
	s.texture = load("res://art_tests/pixellab/p25b/south.png")
	s.pixel_size = PIXEL
	# FIXED_Y는 내려다보는 카메라에서 세로가 눌린다. 비교용으로 왼쪽 3명만 FIXED_Y, 나머지는 카메라를 정면으로 본다.
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y if _n < 3 or (_n >= 6 and _n < 9) else BaseMaterial3D.BILLBOARD_ENABLED
	_n += 1
	s.centered = false
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = false
	world.add_child(s)
	s.offset = Vector2(-s.texture.get_width() / 2.0, 0)
	s.global_position = pos
