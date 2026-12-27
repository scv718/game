extends "res://scripts/tavern_stage_3d.gd"

## 대륙의 교역 광장. 마을 실내에서 쓰던 독립 카메라와 상인 선택을 같이 쓴다.
## 메시 원본은 D:/game-art/laden-square-20261227/src/<도시>_square.py.
class Square extends Room:
	var lanterns: Array[OmniLight3D] = []
	var lantern_points: Array[Vector3] = []
	var people: Array = []
	var seller := Vector3.ZERO
	var sky_color := Color("69b6e2")
	var firmament := ShaderMaterial.new()
	var mist := Color("accfe4")

	func _init() -> void:
		board = []
		stations = {&"Keeper": Vector3.ZERO}

	func _lighting() -> void:
		_finish.set_shader_parameter(&"open_air", true)
		_sun = DirectionalLight3D.new()
		_sun.name = &"Sun"
		_sun.rotation_degrees = Vector3(-44, -36, 0)
		_sun.shadow_enabled = true
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		_sun.directional_shadow_max_distance = 28.0
		_sun.shadow_bias = 0.026
		_sun.shadow_normal_bias = 0.5
		add_child(_sun)
		for pt in lantern_points:
			lanterns.append(_glow("Lantern%d" % lanterns.size(), pt, Color("ffae55"), 1.0, 3.85))
		_hearth = lanterns[0]
		_fill = _glow(&"CounterLight", seller + Vector3(-0.35, 1.73, 1.26), Color("ffe6c8"), 1.0, 3.65)
		firmament.shader = preload("res://shaders/trade_sky.gdshader")
		firmament.set_shader_parameter(&"sky_color", sky_color)
		var horizon := Sky.new()
		horizon.radiance_size = Sky.RADIANCE_SIZE_32
		horizon.sky_material = firmament
		_sky.sky = horizon
		_sky.background_mode = Environment.BG_SKY
		_sky.fog_enabled = true
		_sky.fog_mode = Environment.FOG_MODE_DEPTH
		_sky.fog_depth_begin = 12.5
		_sky.fog_depth_end = 68.0
		_sky.fog_depth_curve = 0.87
		_sky.fog_sky_affect = 0.0

	func _set_hour(_phase := 0, _day := 0) -> void:
		var dark: bool = _clock != null and _clock.get_phase_name() == "NIGHT"
		_finish.set_shader_parameter(&"night", 1.0 if dark else 0.0)
		firmament.set_shader_parameter(&"night", dark)
		_sky.ambient_light_color = Color("727fc2") if dark else Color("c3d5ee")
		_sky.ambient_light_energy = 0.68 if dark else 0.75
		_sky.fog_light_color = Color("203156") if dark else mist
		_sky.fog_density = 0.87 if dark else 0.73
		_sun.light_color = Color("91abff") if dark else Color("ffe2b6")
		_sun.light_energy = 0.52 if dark else 1.45
		_fill.light_energy = 2.4 if dark else 1.56
		for lamp in lanterns:
			lamp.light_energy = 3.25 if dark else 0.42

	func _process(delta: float) -> void:
		var energy := _hearth.light_energy
		super(delta)
		_hearth.light_energy = energy


class Laden extends Square:
	var _goat := MeshInstance3D.new()
	var _goat_time := 0.0

	func _init() -> void:
		super()
		hall = load("res://assets/production/trade_squares/laden_square.res")
		seller = Vector3(-1.427, 0.123, -0.702)
		stations[&"Keeper"] = seller - Vector3.UP * 0.12
		view = Vector3(-3.28, 2.76, 10.68)
		view_angle = Vector3(-4.8, -16.4, 0)
		view_fov = 33.5
		lantern_points = [
			Vector3(-2.953, 2.19, 0.064), Vector3(0.1, 2.19, 0.064),
			Vector3(-5.334, 2.5, -0.574), Vector3(3.64, 2.49, -8.19),
			Vector3(3.37, 2.1, 1.18),
			Vector3(6.95, 2.5, -6.94)
		]
		people = [
			["resident_farmer", Vector3(1.603, 0.024, -0.58), -0.35],
			["resident_redhair", Vector3(4.61, 0.02, -4.3), -0.56],
			["resident_elder", Vector3(4.175, 0.019, 0.039), -1.08],
			["resident_housewife", Vector3(-4.035, 0.008, 1.296), 0.866],
			["resident_granny", Vector3(7.095, 0.328, -12.19), 0.18]
		]

	func _ready() -> void:
		super()
		# 몸은 좌판 메시의 일부이고 머리만 목 관절을 중심으로 돌린다.
		var base := Vector3(2.449, 0.023, 1.142)
		var neck := Vector3(0.0, 1.204, 0.705).rotated(Vector3.UP, -1.045)
		_goat.mesh = load("res://assets/production/trade_squares/laden_goat.res")
		_goat.name = "PackGoat"
		_goat.material_override = _finish
		_goat.position = base + neck * 1.026
		_goat.scale = Vector3.ONE * 1.026
		_goat.rotation = Vector3(0.093, -0.729, -0.096)
		add_child(_goat)

	func _process(delta: float) -> void:
		super(delta)
		_goat_time += delta
		var nod := pow(maxf(sin(_goat_time * 1.13 - 1.6), 0.0), 4.0)
		var glance := sin(_goat_time * 0.71) * 0.124 + sin(_goat_time * 1.51) * 0.04
		_goat.rotation = Vector3(0.093 + nod * 0.235, -0.729 + glance, -0.096 + glance * 0.45)


class Mirse extends Square:
	const BERTH := Vector3(-9.412, -0.313, -10.82)
	var _lake := ShaderMaterial.new()
	var _launch := MeshInstance3D.new()
	var _boat_time := 0.0

	func _init() -> void:
		super()
		hall = load("res://assets/production/trade_squares/mirse_square.res")
		seller = Vector3(1.878, 0.135, -0.827)
		stations[&"Keeper"] = seller - Vector3.UP * 0.12
		view = Vector3(2.96, 2.76, 9.83)
		view_angle = Vector3(-6.64, 13.12, 0.0)
		view_fov = 36.3
		sky_color = Color("42b1eb")
		mist = Color("b2d9e7")
		lantern_points = [
			Vector3(0.804, 2.137, -0.16), Vector3(2.952, 2.137, -0.16),
			Vector3(-2.188, 1.993, -1.91), Vector3(4.812, 2.069, 0.087),
			Vector3(2.748, 1.916, -5.28), Vector3(2.808, 2.064, -8.28)
		]
		people = [
			["resident_elder", Vector3(-1.176, 0.018, -0.536), 0.88],
			["resident_housewife", Vector3(4.296, 0.018, -0.284), -0.91]
		]
		_lake.shader = preload("res://shaders/mirse_lake.gdshader")

	func _ready() -> void:
		super()
		firmament.set_shader_parameter(&"moon_at", Vector2(-0.311, 0.162))
		_sky.fog_depth_begin = 15.4
		_sky.fog_depth_end = 76.0
		var plane := PlaneMesh.new()
		plane.size = Vector2(110.0, 94.0)
		plane.subdivide_width = 96
		plane.subdivide_depth = 90
		var water := MeshInstance3D.new()
		water.name = &"Lake"
		water.mesh = plane
		water.position = Vector3(-7.0, -0.328, -27.0)
		water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		water.material_override = _lake
		add_child(water)
		_launch.name = &"PearlBoat"
		_launch.mesh = load("res://assets/production/trade_squares/mirse_launch.res")
		_launch.material_override = _finish
		_launch.position = BERTH
		_launch.scale = Vector3.ONE * 1.012
		add_child(_launch)
		_move_boat(0.0)

	func _set_hour(phase := 0, day := 0) -> void:
		super(phase, day)
		_lake.set_shader_parameter(&"night", _clock != null and _clock.get_phase_name() == "NIGHT")

	func _process(delta: float) -> void:
		super(delta)
		_boat_time += delta
		_move_boat(_boat_time)

	func _move_boat(t: float) -> void:
		var swell := sin(t * 1.53)
		_launch.position = BERTH + Vector3(0.062 * sin(t * 0.7), 0.023 * swell, 0.081 * cos(t * 0.54))
		_launch.rotation = Vector3(0.046 * sin(t * 1.53 - 0.6), 0.276 + 0.027 * sin(t * 0.65), 0.021 * cos(t * 1.18))
		_lake.set_shader_parameter(&"launch_position", Vector2(_launch.position.x, _launch.position.z))


const SQUARES := {
	"laden": [Laden, "resident_porter", "모직 상인"],
	"mirse": [Mirse, "resident_redhair", "진주 상인"],
}


func visit(site_id: String) -> void:
	var spec: Array = SQUARES[site_id]
	scene = spec[0]
	host = {"name": spec[2], "look": spec[1], "icon": "coin", "mug": false, "bench": "상단"}
	enter()
	room.name = &"TradeSquare"
	camera.far = 106.0
	for index in room.people.size():
		var entry: Array = room.people[index]
		var pivot := Node3D.new()
		room.add_child(pivot)
		pivot.position = entry[1]
		pivot.rotation.y = entry[2]
		var resident := Guest.new()
		pivot.add_child(resident)
		resident.setup(entry[0], index, false)
