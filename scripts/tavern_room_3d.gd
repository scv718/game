extends Node3D

## 주점 전용 SubViewport가 소유하는 실내. 현판과 가구, 소품을 정적인 메시 하나로 묶고
## 방마다 조명과 재질을 따로 만들어 다른 뷰포트의 카메라와 시간에 영향을 주지 않는다.
const HALL: ArrayMesh = preload("res://assets/production/tavern_room/alehouse.res")
const SURFACES := {
	"solid": preload("res://shaders/tavern_room_finish.gdshader"),
	"flame": preload("res://shaders/tavern_room_fire.gdshader"),
	"sparks": preload("res://shaders/tavern_room_sparks.gdshader"),
	"mist": preload("res://shaders/tavern_room_mist.gdshader"),
	"dust": preload("res://shaders/tavern_room_dust.gdshader"),
	"aura": preload("res://shaders/tavern_room_aura.gdshader"),
	"contact": preload("res://shaders/tavern_room_shade.gdshader"),
}

## 의뢰판 나무틀 앞면. 방의 기본 카메라 기준 왼쪽 위부터 시계 방향으로 정렬한다.
const BOARD_CORNERS := [
	Vector3(3.192364, 2.310, -3.527897),
	Vector3(5.391224, 2.310, -2.383147),
	Vector3(5.391224, 0.594, -2.383147),
	Vector3(3.192364, 0.594, -3.527897),
]

const STATIONS := {
	&"Keeper": Vector3(0.379, 0, -2.618),
	&"Guest0": Vector3(-1.978, 0, -0.165),
	&"Guest1": Vector3(1.837, 0, -0.039),
	&"Guest2": Vector3(-3.337, 0, 2.153),
	&"Guest3": Vector3(-0.941, 0, 2.806),
	&"Guest4": Vector3(1.636, 0, 3.272),
}

## 다른 시설의 방은 이 스크립트를 확장하고 _init에서 아래 값만 바꾼다(market_room_3d.gd).
var hall := HALL
var stations := STATIONS
var board := BOARD_CORNERS
var board_reach := 4.85   # 작업대를 볼 때 카메라 거리
var view := Vector3(-2.47415, 5.82, 11.63996)
var view_angle := Vector3(-24.55, -12.0, 0.0)
var view_fov := 29.9

var _clock: Node
var _hearth: OmniLight3D
var _sun: DirectionalLight3D
var _sky: Environment
var _finish: ShaderMaterial
var _contacts: ShaderMaterial
var _places: Array[Marker3D] = []
var _occupied := 0
var _window: OmniLight3D
var _fill: OmniLight3D
var _elapsed := 0.0


func _ready() -> void:
	var camera := Camera3D.new()
	camera.name = &"Camera"
	camera.position = view
	camera.rotation_degrees = view_angle
	camera.fov = view_fov
	camera.near = 0.15
	camera.far = 40.0
	_sky = _environment()
	camera.environment = _sky
	add_child(camera)
	camera.current = true

	for key in stations:
		var marker := Marker3D.new()
		marker.name = key
		marker.position = stations[key]
		var toward := camera.position - marker.position
		marker.rotation.y = atan2(toward.x, toward.z)
		add_child(marker)
		if key != &"Keeper":
			_places.append(marker)
	_furnish()
	_lighting()
	_clock = get_node_or_null("/root/GameTime")
	if _clock and _clock.has_signal(&"phase_changed"):
		_clock.connect(&"phase_changed", _set_hour)
	_set_hour()


func _environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("241722")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 5.4
	env.ssao_enabled = true
	env.ssao_radius = 0.72
	env.ssao_intensity = 2.61
	env.ssao_power = 1.41
	env.ssao_detail = 1.0
	env.ssao_light_affect = 0.6
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_strength = 0.92
	env.glow_bloom = 0.01
	env.glow_hdr_threshold = 1.06
	return env


func _lighting() -> void:
	_sun = DirectionalLight3D.new()
	_sun.name = &"Skylight"
	_sun.rotation_degrees = Vector3(-42, -28, 0)
	_sun.light_angular_distance = 3.3
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 23.0
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 0.49
	add_child(_sun)
	_hearth = _glow(&"Hearth", Vector3(-4.496, 0.875, -1.83), Color("ff963e"), 3.1, 4.7)
	_glow(&"BarLamp", Vector3(0.41, 2.6, -1.1), Color("ffd294"), 1.94, 4.8)
	_fill = _glow(&"FaceFill", Vector3(-0.44, 3.32, 4.36), Color("ffe6d0"), 2.67, 6.7)
	_glow(&"LeftPendant", Vector3(-1.948, 2.31, -1.49), Color("ffbb61"), 2.26, 3.4)
	_glow(&"RightPendant", Vector3(2.027, 2.31, -1.49), Color("ffbc6a"), 1.88, 3.4)
	_glow(&"MessLamp", Vector3(-4.69, 1.8, 2.92), Color("ffbb69"), 1.53, 3.42)
	_glow(&"ChartLamp", Vector3(3.8, 1.92, 3.38), Color("ffc478"), 1.21, 3.5)
	_glow(&"Rim", Vector3(0.18, 2.86, 0.72), Color("a7d5ff"), 1.61, 4.8)
	_window = _glow(&"Window", Vector3(4.28, 2.42, 0.25), Color("72c4ff"), 3.1, 5.2)


func _glow(label: StringName, at: Vector3, tint: Color, energy: float, radius: float) -> OmniLight3D:
	var glow := OmniLight3D.new()
	glow.name = label
	glow.position = at
	glow.light_color = tint
	glow.light_energy = energy
	glow.omni_range = radius
	glow.omni_attenuation = 1.45
	glow.light_specular = 0.25
	add_child(glow)
	return glow


func _set_hour(_phase := 0, _day := 0) -> void:
	var night := false
	if _clock and _clock.has_method(&"get_phase_name"):
		night = _clock.call(&"get_phase_name") == "NIGHT"
	_finish.set_shader_parameter(&"night", 1.0 if night else 0.0)
	_window.light_color = Color("7298ff") if night else Color("9edcff")
	_window.light_energy = 2.44 if night else 2.88
	_sky.ambient_light_color = Color("7e90c4") if night else Color("aab3de")
	_sky.ambient_light_energy = 0.394 if night else 0.46
	_sun.light_color = Color("a8caff") if night else Color("ffe0ba")
	_sun.light_energy = 0.42 if night else 0.68
	_fill.light_energy = 3.12 if night else 2.67


func _process(delta: float) -> void:
	# 첫 비트는 고정 가구용이다. 고용 또는 카메라 이동으로 가려진 손님의 그림자는 뺀다.
	var mask := 0
	for i in _places.size():
		var marker := _places[i]
		if marker.get_child_count() > 0:
			var person := marker.get_child(-1) as Node3D
			if person and person.visible:
				mask |= 1 << (i + 1)
	if mask != _occupied:
		_occupied = mask
		_contacts.set_shader_parameter(&"occupied", mask)
	_elapsed = fmod(_elapsed + delta, 20.0 * PI)
	_hearth.light_energy = (
		3.06 + 0.24 * sin(7.4 * _elapsed) + 0.19 * cos(12.3 * _elapsed) + 0.18 * sin(3.6 * _elapsed)
	)


func _furnish() -> void:
	var body := MeshInstance3D.new()
	body.name = &"GuildHall"
	body.mesh = hall
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for i in hall.get_surface_count():
		var mat := ShaderMaterial.new()
		var key := hall.surface_get_name(i)
		mat.shader = SURFACES[key]
		if key == "solid":
			_finish = mat
		elif key == "contact":
			_contacts = mat
		body.set_surface_override_material(i, mat)
	add_child(body)
