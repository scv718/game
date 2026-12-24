extends "res://scripts/tavern_room_3d.gd"

## 가게 실내의 공통 조명(2026-12-23). 방마다 _init에서 메시·자리·등불 목록만 적는다(smithy_room_3d.gd 등).

## 등불: [이름, 자리, 색, 낮 밝기, 밤 밝기, 거리]. 첫 줄은 화덕처럼 일렁인다.
var glows := []
var day_air := Color("b4b8d8")
var night_air := Color("7484bc")
var _lamps: Array[OmniLight3D] = []
var _hour := 3


func _init() -> void:
	view = Vector3(-2.0, 4.75, 10.6)
	view_angle = Vector3(-19.5, -11.0, 0.0)
	view_fov = 31.0


func _lighting() -> void:
	_finish.set_shader_parameter(&"open_air", true)   # 주점 벽·창에 맞춘 음영을 끈다
	_sun = DirectionalLight3D.new()
	_sun.name = &"Skylight"
	_sun.rotation_degrees = Vector3(-48, -30, 0)
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 24.0
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 0.6
	add_child(_sun)
	for lamp: Array in glows:
		_lamps.append(_glow(lamp[0], lamp[1], lamp[2], lamp[3], lamp[5]))
	_hearth = _lamps[0]
	_fill = _glow(&"FaceFill", Vector3(0.8, 3.3, 4.2), Color("ffe6d0"), 2.2, 7.5)


func _set_hour(_phase := 0, _day := 0) -> void:
	var night: bool = _clock != null and _clock.get_phase_name() == "NIGHT"
	_hour = 4 if night else 3
	_finish.set_shader_parameter(&"night", 1.0 if night else 0.0)
	_sky.ambient_light_color = night_air if night else day_air
	_sky.ambient_light_energy = 0.42 if night else 0.56
	_sun.light_color = Color("a8caff") if night else Color("ffe4c2")
	_sun.light_energy = 0.26 if night else 0.78
	for i in _lamps.size():
		_lamps[i].light_energy = glows[i][_hour]


func _process(delta: float) -> void:
	super(delta)
	_hearth.light_energy *= glows[0][_hour] / 3.06
