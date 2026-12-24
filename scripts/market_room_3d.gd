extends "res://scripts/tavern_room_3d.gd"

## 시장 야외 노점(2026-12-23). 주점 방과 같은 구조에 메시·카메라·햇빛만 다르다.
## 메시 원본: D:/game-art/market-room-20261223/src/market.py (build.sh install)
const SQUARE: ArrayMesh = preload("res://assets/production/market_room/market_square.res")

var _lamps: Array[OmniLight3D] = []


func _init() -> void:
	hall = SQUARE
	stations = {&"Keeper": Vector3(0.05, 0.1, -2.2)}   # 점원은 발판 위에 선다
	board = []
	view = Vector3(-1.75, 4.55, 9.6)
	view_angle = Vector3(-17.5, -10.0, 0.0)
	view_fov = 30.0


func _lighting() -> void:
	_finish.set_shader_parameter(&"open_air", true)
	_sun = DirectionalLight3D.new()
	_sun.name = &"Skylight"
	_sun.rotation_degrees = Vector3(-46, -38, 0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 30.0
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 0.6
	add_child(_sun)
	_hearth = _glow(&"LanternLeft", Vector3(-1.95, 2.0, -0.6), Color("ffae55"), 1.0, 3.6)
	_lamps = [
		_hearth,
		_glow(&"LanternRight", Vector3(1.95, 2.0, -0.6), Color("ffae55"), 1.0, 3.6),
		_glow(&"StreetLeft", Vector3(-2.9, 2.4, -2.2), Color("ffb867"), 1.0, 5.0),
		_glow(&"StreetRight", Vector3(2.95, 2.4, -2.1), Color("ffb867"), 1.0, 5.0),
	]
	_fill = _glow(&"StallFill", Vector3(0.0, 1.9, 0.35), Color("ffe3c4"), 1.0, 4.2)


func _set_hour(_phase := 0, _day := 0) -> void:
	var night: bool = _clock != null and _clock.get_phase_name() == "NIGHT"
	_finish.set_shader_parameter(&"night", 1.0 if night else 0.0)
	_sky.background_color = Color("141c38") if night else Color("a9d3ea")
	_sky.ambient_light_color = Color("6478b8") if night else Color("b9c8e6")
	_sky.ambient_light_energy = 0.55 if night else 0.62
	_sun.light_color = Color("8fb0ff") if night else Color("ffe2b4")
	_sun.light_energy = 0.38 if night else 1.45
	_fill.light_energy = 1.9 if night else 1.3
	for lamp in _lamps:
		lamp.light_energy = 3.2 if night else 0.7


func _process(delta: float) -> void:
	var glow := _hearth.light_energy
	super(delta)
	_hearth.light_energy = glow   # 등불은 벽난로처럼 일렁이지 않는다
