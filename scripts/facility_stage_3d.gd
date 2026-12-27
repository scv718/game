extends "res://scripts/tavern_stage_3d.gd"

## 목록과 같이 여는 시설의 배경. 해당 창이 열려 있는 동안만 메시와 인물을 올린다.
## 배치 원본은 D:/game-art/laden-square-20261227/src의 <시설>_hall.py.
const Indoor := preload("res://scripts/indoor_room_3d.gd")

class Hall extends Indoor:
	func _init() -> void:
		super()
		stations = {}
		board = []
		day_air = Color("bac6d8")
		night_air = Color("7b8bbc")
		view = Vector3(0.0, 3.24, 7.66)
		view_angle = Vector3(-14.8, 0, 0)
		view_fov = 33.0

class Ward extends Hall:
	func _init() -> void:
		super()
		hall = load("res://assets/production/village_rooms/infirmary_hall.res")
		glows = [
			[&"Bedside", Vector3(-0.45, 1.19, -1.53), Color("ffac55"), 0.88, 1.36, 2.45],
			[&"Lamp", Vector3(-2.24, 2.3, -1.34), Color("ffcf90"), 1.4, 2.4, 4.6],
			[&"Herbalist", Vector3(1.46, 2.37, -1.18), Color("ffcf90"), 1.35, 2.55, 4.4],
			[&"Glass", Vector3(-1.43, 2.05, -3.59), Color("fff1d3"), 1.67, 0.35, 4.2],
			[&"Dispensary", Vector3(3.73, 2.24, -1.02), Color("ffc078"), 1.18, 2.04, 3.8]
		]

class Baths extends Hall:
	func _init() -> void:
		super()
		hall = load("res://assets/production/village_rooms/bath_hall.res")
		view = Vector3(-0.05, 3.6, 7.81)
		view_angle = Vector3(-16.7, 0, 0)
		view_fov = 34.0
		glows = [
			[&"Lamp", Vector3(-2.21, 2.37, -1.46), Color("ffba6b"), 1.63, 2.5, 4.5],
			[&"Pool", Vector3(-0.37, 1.14, 0.31), Color("82e3de"), 0.78, 1.12, 3.22],
			[&"Attendant", Vector3(1.97, 2.35, -1.35), Color("ffcf90"), 1.54, 2.49, 4.3],
			[&"Cedar", Vector3(0.1, 2.21, -3.28), Color("ffb76d"), 1.47, 2.15, 4.1]
		]

	func _ready() -> void:
		super()
		var rim := CylinderMesh.new()
		rim.top_radius = 1.244
		rim.bottom_radius = rim.top_radius
		rim.height = 0.009
		rim.radial_segments = 48
		var water := ShaderMaterial.new()
		water.shader = preload("res://shaders/bath_water_3d.gdshader")
		rim.material = water
		var surface := MeshInstance3D.new()
		surface.mesh = rim
		surface.position = Vector3(-0.312, 0.823, 0.325)
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(surface)

class Lodging extends Hall:
	func _init() -> void:
		super()
		hall = load("res://assets/production/village_rooms/inn_hall.res")
		view = Vector3(0, 3.26, 8.89)
		view_angle = Vector3(-18.9, 0, 0)
		view_fov = 33.0
		glows = [
			[&"WallLamp", Vector3(-2.4, 2.26, -2.3), Color("ffa260"), 1.45, 2.48, 4.4],
			[&"Stair", Vector3(2.5, 2.24, -2.37), Color("ffc689"), 1.32, 2.55, 4.3],
			[&"Hall", Vector3(0, 3.33, -0.86), Color("ffd38c"), 1.56, 2.34, 5.7],
			[&"Door", Vector3(-0.62, 2.28, 3.81), Color("ffde9d"), 1.25, 2.34, 5.3]
		]

class Chapel extends Hall:
	func _init() -> void:
		super()
		hall = load("res://assets/production/village_rooms/memorial_hall.res")
		view = Vector3(0, 3.23, 8.38)
		view_angle = Vector3(-12.1, 0, 0)
		view_fov = 35.0
		day_air = Color("a5b0d3")
		night_air = Color("606891")
		glows = [
			[&"Votive", Vector3(-1.47, 1.34, -1.32), Color("ffab54"), 1.78, 2.56, 3.1],
			[&"Vigil", Vector3(1.47, 1.34, -1.32), Color("ffac5c"), 1.78, 2.56, 3.1],
			[&"Chancel", Vector3(0, 2.69, -3.39), Color("79c7ff"), 2.3, 1.91, 4.5],
			[&"Tiles", Vector3(0, 2.8, 1.55), Color("9ba1df"), 0.64, 0.51, 5.0]
		]

class Survey extends Hall:
	func _init() -> void:
		super()
		hall = load("res://assets/production/village_rooms/expedition_hall.res")
		view = Vector3(-1.32, 3.53, 7.73)
		view_angle = Vector3(-16.1, -9.6, 0)
		view_fov = 33.5
		glows = [
			[&"MapLamp", Vector3(-1.49, 1.53, 0.6), Color("ffae57"), 1.04, 1.63, 3.4],
			[&"Wall", Vector3(-2.22, 2.33, -2.86), Color("ffcc85"), 1.29, 2.01, 4.8],
			[&"Guide", Vector3(1.31, 2.53, -0.54), Color("ffd38b"), 1.56, 2.51, 4.4],
			[&"Map", Vector3(0.03, 2.69, -3.03), Color("fff1ca"), 1.04, 1.83, 3.5],
		]

var _place_id := &""
var _base_eye := Transform3D.IDENTITY


func _ready() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


## usable은 오른쪽 창을 제외한 폭이다. 좁은 화면에서도 창에 주인공이 가리지 않게 한다.
func present(place_id: StringName, usable: float) -> void:
	if room == null or _place_id != place_id:
		dismiss()
		match place_id:
			&"infirmary": scene = Ward
			&"bath": scene = Baths
			&"inn": scene = Lodging
			&"memorial": scene = Chapel
			&"expedition": scene = Survey
			_: return
		_place_id = place_id
		show()
		enter()
		room.name = &"FacilityHall"
		_base_eye = _home
		match place_id:
			&"infirmary": _attendant("resident_granny", Vector3(0.785, 0.034, -0.824), -0.142)
			&"bath": _attendant("resident_housewife", Vector3(1.15, 0.017, -1.49), -0.32)
			&"expedition": _attendant("resident_porter", Vector3(0.79, 0.03, -1.52), -0.53)
	arrange(usable)


func arrange(usable: float) -> void:
	if camera == null or size.y < 2.0:
		return
	var height := maxf(size.y, size.x / 2.1)
	var eye := _base_eye
	var depth := -(_base_eye.affine_inverse() * Vector3.UP).z
	var tangent := tan(deg_to_rad(room.view_fov * 0.5))
	# 4:3에서 치료소 양옆이 조금씩 잘려도 침상과 약제사가 들어가는 너비를 둔다.
	if _place_id != &"inn":
		tangent = maxf(tangent, minf(0.438, 1.83 * height / (maxf(usable, 1.0) * depth)))
	camera.fov = rad_to_deg(atan(tangent)) * 2.0
	eye.origin += eye.basis.x * ((size.x - usable) * tangent * depth / height)
	look_from(eye)


## 명단에서 잡은 발 위치를 3D 카메라의 화면 좌표로 되돌린다.
func screen_to_world(point: Vector2) -> Vector2:
	return (point - _surface.position) * Vector2(world.size) / _surface.size


func _attendant(look: String, feet: Vector3, yaw: float) -> void:
	var stand := Node3D.new()
	room.add_child(stand)
	stand.position = feet
	stand.rotation.y = yaw
	var person := Guest.new()
	stand.add_child(person)
	person.setup(look, -1, false)


func dismiss() -> void:
	if room != null:
		leave()
	_place_id = &""
	hide()
