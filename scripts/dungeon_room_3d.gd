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
## depth는 지하의 절대 층수다. 기존 7층 지도는 0을 사용한다.
const DEPTH_NAMES := [
	"무너진 회랑", "이끼 낀 계단", "잊힌 경비실", "기울어진 주랑", "날개 해의 옥좌",
	"부서진 납골실", "검게 탄 서고", "녹슨 철문", "갈라진 제단", "침묵의 종루",
	"쌍수차 취수장", "빗살 수문", "녹독 배양조", "뒤집힌 나루", "범람의 대수문",
	"폐광 승강장", "탈선한 광차길", "푸른 광맥", "발파 지휘소", "천공기의 심장",
	"불씨 송풍실", "쇳물 분배로", "갈라진 모루", "사슬 담금터", "왕의 주조로",
	"일식의 전실", "서약의 저울", "빛을 가둔 성가대", "찢어진 성화실", "검은 해의 성소",
	"거수의 갈비굴", "창백한 균사림", "고치의 요람", "조수 없는 바다", "뼈의 아가리",
	"별을 잃은 관측대", "쌍월의 거울못", "떨어진 별의 정원", "멎은 모래시계", "뒤집힌 천구",
	"서문의 그림자", "붉은 닻의 부두", "균열의 수정벽", "뒤틀린 성문교", "경계의 두 눈",
	"봉인축 하부", "태양을 잇는 도관", "이름 없는 왕좌", "아홉 인장의 방", "서쪽 게이트의 심장",
]
const SHALLOW_ROOMS := [
	"corridor", "stairs", "guardroom", "colonnades", "boss",
	"ossuary", "library", "gate", "altar", "boss",
]
const DEPTH_LIGHTS := [
	Color("51cfea"), Color("ffb754"), Color("ff642b"), Color("ffdc88"),
	Color("55f5c9"), Color("999fff"), Color("fc517a"), Color("ff9156"),
]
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
var depth := 0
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


static func depth_name(number: int) -> String:
	return DEPTH_NAMES[number - 1] if number >= 1 and number <= DEPTH_NAMES.size() else ""


static func depth_mesh(number: int) -> String:
	if depth_name(number).is_empty():
		return ""
	if number <= SHALLOW_ROOMS.size():
		var theme := "ne_ruins" if number <= 5 else "ne_crypt"
		return "res://assets/production/dungeon_rooms/%s_%s.res" % [theme, SHALLOW_ROOMS[number - 1]]
	return "res://assets/production/dungeon_rooms/depths/floor_%02d.res" % number


func _ready() -> void:
	var selected := depth_mesh(depth)
	if selected.is_empty() or not ResourceLoader.exists(selected):
		depth = 0
		selected = ""
	elif depth <= 10:
		kind = "ne_ruins" if depth <= 5 else "ne_crypt"
		variant = SHALLOW_ROOMS[depth - 1]
	else:
		variant = "depth"
	var style: Dictionary = ROOMS.get(kind, ROOMS["ne_ruins"])
	if depth > 10:
		style = style.duplicate()
		style.torch = DEPTH_LIGHTS[floori((depth - 11) / 5.0)]
		style.ambient = Color("8898bd").lerp(style.torch, 0.2)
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
	env.ambient_light_energy = 0.43
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.09
	env.tonemap_white = 5.1
	env.ssao_enabled = true
	env.ssao_radius = 0.62 * UNIT
	env.ssao_intensity = 2.5
	env.ssao_power = 1.48
	env.ssao_detail = 0.84
	env.ssao_light_affect = 0.61
	env.glow_enabled = true
	env.glow_intensity = 0.84
	env.glow_strength = 0.91
	env.glow_hdr_threshold = 1.04
	camera.environment = env
	add_child(camera)
	camera.position = Vector3(0.0, 11.0, 16.0) * UNIT
	camera.far = 80.0 * UNIT
	camera.look_at_from_position(camera.position, Vector3(0.0, 1.1, -0.55) * UNIT)
	camera.current = true
	var path: String = style.mesh
	if not selected.is_empty():
		path = selected
	elif not variant.is_empty():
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
		if depth > 10:
			mat.set_shader_parameter(&"depth_color", DEPTH_LIGHTS[floori((depth - 11) / 5.0)])
		if surface == "stone":
			_floor = mat
			mat.set_shader_parameter(&"depth", depth)
			mat.set_shader_parameter(&"boss", variant == "boss")
			mat.set_shader_parameter(&"seal_floor", variant in ["", "boss", "altar", "ossuary"])
			mat.set_shader_parameter(&"flooded", variant == "pool" or depth in [11, 13, 14, 15, 24, 34, 37])
			mat.set_shader_parameter(&"drain", variant == "drain")
			mat.set_shader_parameter(&"moss", variant == "stairs")
			mat.set_shader_parameter(&"ashes", variant == "library")
			mat.set_shader_parameter(&"rift", variant == "altar")
			mat.set_shader_parameter(&"portcullis", variant == "gate")
		mat.set_shader_parameter(&"crypt", _cold_room())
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


func _cold_room() -> bool:
	if depth > 10:
		return depth <= 15 or depth >= 31
	return kind == "ne_crypt"


func _depth_lighting(tint: Color) -> void:
	var center := tint
	var fill := Color("9dbceb")
	if depth <= 15 or depth >= 31:
		fill = Color("ffd192") if depth < 36 else Color("899eff")
	if depth == 13:
		center = Color("b6ed57")
	elif depth == 18:
		center = Color("57deff")
	elif depth == 24:
		center = Color("82ccff")
	elif depth == 30:
		center = Color("ff8738")
	elif depth == 37:
		fill = Color("9587f9")
	elif depth == 45:
		center = Color("bf6194")
	_light(Vector3(-0.15, 1.3, -2.94), center, 4.7, 4.2)
	_light(Vector3(-5.7, 1.68, -3.31), fill, 3.7, 4.4)
	_light(Vector3(5.19, 1.37, -3.47), tint.lerp(fill, 0.27), 2.7, 4.0)


func _lighting(tint: Color) -> void:
	var crypt := _cold_room()
	var key := DirectionalLight3D.new()
	key.light_energy = 0.42 if crypt else 0.52
	key.light_color = Color("b8d9ff") if crypt else Color("d0dcff")
	key.rotation_degrees = Vector3(-49.0, -38.0, 0.0)
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 36.0 * UNIT
	key.shadow_bias = 0.035
	key.shadow_normal_bias = 0.29
	key.light_angular_distance = 3.2
	add_child(key)
	for side in [-1.0, 1.0]:
		_light(Vector3(side * 5.1, 2.95, 2.77), Color("ffe5ce"), 5.5, 6.5)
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
	if depth > 10:
		_depth_lighting(tint)
	elif variant in ["pool", "drain"]:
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
			if child is Node3D and child.has_meta(&"look") and child.visible:
				var p: Vector3 = child.position / UNIT
				# 모델 자체가 걷거나 돌진하면 그 발밑으로 접촉 그림자를 옮긴다.
				if child.has_meta(&"ground_anchor"):
					var anchor: Variant = child.get_meta(&"ground_anchor")
					if is_instance_valid(anchor) and anchor is Node3D and anchor.is_inside_tree():
						p = to_local(anchor.global_position) / UNIT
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
