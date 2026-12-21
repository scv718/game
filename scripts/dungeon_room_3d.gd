extends Node3D

## 던전 전투창의 방 하나(주점 TavernRoom3D와 같은 방식): 방 + 방 전용 카메라·조명 + 아군·적 자리.
## 새 메시는 이 방과 같은 좌표(방 단위: 바닥 y=0, 아군 왼쪽 -X, 적 오른쪽 +X, 뒷벽 z≈-4.8)에 맞춰 만든다.
## 방 단위 1 = 월드 UNIT. 캐릭터는 마을 크기 그대로 세우고 방을 UNIT배 키운다
## (MercModel3D는 매 프레임 자기 월드 크기를 다시 정하므로 캐릭터를 줄일 수 없다).

const PLACES := {
	"무너진 회랑": "corridor",
	"이끼 낀 계단": "stairs",
	"부서진 납골실": "ossuary",
	"물이 고인 방": "pool",
	"기울어진 주랑": "colonnades",
	"검게 탄 서고": "library",
	"갈라진 제단": "altar",
	"좁은 배수로": "drain",
	"녹슨 철문": "gate",
	"잊힌 경비실": "guardroom",
}
const ROOMS := {
	"ne_ruins": {
		"mesh": "res://assets/production/dungeon_rooms/ne_ruins.res",
		"background": Color("#16141a"), "ambient": Color("#91a2c0"),
		"torch": Color("#ff8833"),
	},
	"ne_crypt": {
		"mesh": "res://assets/production/dungeon_rooms/ne_crypt.res",
		"background": Color("#0f1418"), "ambient": Color("#6d7296"),
		"torch": Color("#49ffda"),
	},
}

## 자리: 아군 앞줄·뒷줄 x와 줄 간격, 적 자리(최대 4).
## 마을 배율이 바뀌어도 전투창에서 보이는 캐릭터 크기를 유지한다.
const UNIT := WorldCoords3D.ACTOR_SCALE / 0.20
const LIGHT_ATTENUATION := 1.36
const LIGHT_GAIN := pow(UNIT / (0.75 / 0.32), LIGHT_ATTENUATION)
const PARTY_FRONT_X := -3.6
const PARTY_REAR_X := -6.1
const LANE_GAP := 1.65
const ENEMY_SPOTS := [Vector3(3.4, 0, -1.0), Vector3(6.7, 0, -0.3), Vector3(3.9, 0, 1.3), Vector3(7.2, 0, 1.9)]
const FINISHES := {
	"stone": preload("res://shaders/dungeon_room_stone.gdshader"),
	"fire": preload("res://shaders/dungeon_room_fire.gdshader"),
	"motes": preload("res://shaders/dungeon_room_motes.gdshader"),
}

var variant := ""
var kind := "ne_ruins"
var _shell := Node3D.new()   # 방 단위 → 월드(UNIT배)
var _torches: Array[OmniLight3D] = []
var _clock := 0.0
var _flame_energy: Array[float] = []
var _floor: ShaderMaterial
var _contacts := PackedVector2Array()


static func party_spot(front: bool, lane: int, count: int) -> Vector3:
	return Vector3((PARTY_FRONT_X if front else PARTY_REAR_X) - (lane % 2) * 0.6, 0.0, (lane - (count - 1) * 0.5) * LANE_GAP) * UNIT


static func enemy_spot(index: int) -> Vector3:
	return (ENEMY_SPOTS[index % ENEMY_SPOTS.size()] + Vector3(2.4 * (index / ENEMY_SPOTS.size()), 0, 0)) * UNIT


func _ready() -> void:
	var style: Dictionary = ROOMS.get(kind, ROOMS["ne_ruins"])
	_shell.scale = Vector3.ONE * UNIT
	add_child(_shell)
	var camera := Camera3D.new()
	camera.name = &"Camera"
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 18.5 * UNIT
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = style.background
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = style.ambient
	env.ambient_light_energy = 0.37
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.ssao_enabled = true
	env.ssao_radius = 0.55 * UNIT
	env.ssao_intensity = 2.5
	env.ssao_power = 1.48
	env.ssao_light_affect = 0.61
	env.glow_enabled = true
	env.glow_intensity = 0.72
	env.glow_strength = 0.89
	env.glow_hdr_threshold = 1.12
	camera.environment = env
	add_child(camera)
	camera.position = Vector3(0.0, 11.0, 16.0) * UNIT
	camera.far = 80.0 * UNIT
	camera.look_at_from_position(camera.position, Vector3(0.0, 1.1, -0.55) * UNIT)
	camera.current = true
	var path: String = style.mesh
	if not variant.is_empty():
		var candidate := path.get_basename() + "_" + variant + ".res"
		if ResourceLoader.exists(candidate):
			path = candidate
		else:
			variant = ""
	var replacement: Resource = load(path)
	if replacement is PackedScene:
		_shell.add_child(replacement.instantiate())
	elif replacement is Mesh:
		var hall := MeshInstance3D.new()
		hall.mesh = replacement
		if replacement is ArrayMesh:
			_apply_finishes(hall, replacement)
		_shell.add_child(hall)
		_lighting(style.torch)


func _apply_finishes(hall: MeshInstance3D, interior: ArrayMesh) -> void:
	for i in interior.get_surface_count():
		var surface := interior.surface_get_name(i)
		if not FINISHES.has(surface):
			continue
		var mat := ShaderMaterial.new()
		mat.shader = FINISHES[surface]
		if surface == "stone":
			_floor = mat
			mat.set_shader_parameter(&"boss", variant == "boss")
			mat.set_shader_parameter(&"seal_floor", variant in ["", "boss", "altar", "ossuary"])
			mat.set_shader_parameter(&"flooded", variant == "pool")
			mat.set_shader_parameter(&"drain", variant == "drain")
			mat.set_shader_parameter(&"moss", variant == "stairs")
			mat.set_shader_parameter(&"ashes", variant == "library")
			mat.set_shader_parameter(&"rift", variant == "altar")
		mat.set_shader_parameter(&"crypt", kind == "ne_crypt")
		hall.set_surface_override_material(i, mat)


func _light(at: Vector3, tint: Color, energy: float, radius: float) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = at * UNIT
	light.light_color = tint
	light.light_energy = energy * LIGHT_GAIN
	light.omni_range = radius * UNIT
	light.omni_attenuation = LIGHT_ATTENUATION
	light.light_specular = 0.25
	add_child(light)
	return light


func _flame(at: Vector3, tint: Color, energy: float, radius: float) -> void:
	_torches.append(_light(at, tint, energy, radius))
	_flame_energy.append(energy * LIGHT_GAIN)


func _lighting(tint: Color) -> void:
	var crypt := kind == "ne_crypt"
	var key := DirectionalLight3D.new()
	key.light_energy = 0.36 if crypt else 0.44
	key.light_color = Color("bfdcff") if crypt else Color("d7dcf2")
	key.rotation_degrees = Vector3(-56.0, -32.0, 0.0)
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 36.0 * UNIT
	key.shadow_normal_bias = 0.37
	key.light_angular_distance = 2.6
	add_child(key)
	for side in [-1.0, 1.0]:
		_light(Vector3(side * 5.1, 2.95, 2.77), Color("ffe5ce"), 5.2, 6.2)
		if not variant.is_empty():
			_flame(Vector3(side * 8.27, 1.68, -2.23), tint, 7.0 if crypt else 11.0, 5.6)
			_flame(Vector3(side * 2.21, 1.42, -3.05), tint, 6.4, 3.95)
		elif crypt:
			_flame(Vector3(side * 2.18, 1.6, -3.1), tint, 5.4, 3.6)
			_flame(Vector3(side * 7.96, 0.73, -3.22), tint, 3.7, 3.3)
			_light(Vector3(side * 5.05, 1.06, -4.27), Color("74c7e2"), 1.6, 2.1)
		else:
			_flame(Vector3(side * 8.27, 1.68, -2.01), tint, 12.0, 5.7)
			_flame(Vector3(side * 1.25, 0.69, -4.55), tint, 4.8, 2.7)
	if variant in ["pool", "drain"]:
		_light(Vector3(0.4, 1.89, -3.4), Color("75d7ff"), 5.3, 5.1)
	elif variant == "library":
		_flame(Vector3(0, 0.93, -3.36), Color("ff5f1f"), 6.0, 4.1)
	elif variant == "boss":
		_light(Vector3(0, 1.58, -3.1), Color("8ef7ff") if crypt else Color("ffc16b"), 4.6, 4.6)
	elif crypt:
		_light(Vector3(0, 1.23, -2.93), tint, 1.9, 2.6)
		_light(Vector3(0.35, 2.76, -4.66), Color("a3afff"), 4.1, 4.8)
	else:
		_light(Vector3(-0.3, 3.8, -0.8), Color("b8dcff"), 7.8, 6.0)
		_light(Vector3(0.1, 0.7, -7.2), Color("82ceff"), 4.5, 4.6)


func _process(delta: float) -> void:
	if _floor:
		var contacts := PackedVector2Array()
		for child in get_children():
			if child != _shell and child.get_class() == "Node3D" and child.visible:
				var p: Vector3 = child.position / UNIT
				contacts.append(Vector2(p.x, p.z))
				if contacts.size() == 12:
					break
		if _contacts != contacts:
			_contacts = contacts.duplicate()
			_floor.set_shader_parameter(&"contact_count", contacts.size())
			if not contacts.is_empty():
				contacts.resize(12)
				_floor.set_shader_parameter(&"contacts", contacts)
	_clock = fmod(_clock + delta, 20.0 * PI)
	for i in _torches.size():
		var phase := _clock * 7.3 + i * 2.1
		_torches[i].light_energy = _flame_energy[i] * (1.0 + 0.09 * sin(phase) + 0.04 * sin(_clock * 13.1 + i))


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
	return material
