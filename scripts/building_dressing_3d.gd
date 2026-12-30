extends Node3D
class_name BuildingDressing3D

## 통합(2026-10-27): low-poly 건물 주변 연출을 건물 자식으로 붙인다.
## - 바닥: 건물 둘레 자갈 앞마당은 GroundTiles3D 지면 셰이더가 그린다(여기서는 깔지 않는다).
## - 밤 조명: 입구 옆 횃불 기둥(점광원) + 정면 창문 빛 번짐(점광원). NIGHT에만 켠다.
## 건물의 Visual 슬롯 아래에 붙는 시각 요소만 추가하며 충돌·내비게이션·선택에는 관여하지 않는다(그림자도 끈다).

const TORCH := preload("res://assets/production/lowpoly_env/torch.glb")
## core_type -> [footprint(x, z), 예전 바닥 종류(현재 미사용, 지면 셰이더가 자갈로 통일)]
const CONFIG := {
	"keep": [Vector2(20.25, 16.2), "paving"],
	# 핵심 가게는 일반 집(몸체 6 x 5)보다 크게: 주점(용병·모험가 집회소) 가장 넓게, 여관 가장 높게, 대장간은 트인 작업장까지.
	"tavern": [Vector2(21.6, 13.2), "paving"],
	"inn": [Vector2(15.6, 12.6), "dirt"],
	"grocery": [Vector2(14.1, 12.0), "dirt"],
	"equipment": [Vector2(14.4, 12.6), "dirt"],
	"barracks": [Vector2(10.5, 9.0), "dirt"],
}
## core_type -> 건물 몸체(벽) 범위 Rect2(x, z, 폭, 깊이), 건물 기준 좌표(정면 = +Z). 충돌 상자를 여기에 맞춘다.
## 앞마당(술자리·진열대·무기대·간판)은 몸체 밖이라 지나다닐 수 있다.
const BODY := {
	"keep": Rect2(-10.125, -8.1, 20.25, 16.2),
	"tavern": Rect2(-9.75, -6.15, 19.5, 8.4),
	"inn": Rect2(-7.5, -5.85, 11.25, 8.1),
	"grocery": Rect2(-6.0, -5.7, 12.3, 8.4),
	"equipment": Rect2(-6.45, -5.85, 11.1, 7.8),
}
## 간판이 오른쪽 앞에 있는 가게는 입구 횃불을 왼쪽 앞에 둔다(기본 오른쪽).
const TORCH_SIDE := {"tavern": -1.0, "grocery": -1.0}
const WINDOW_LIGHT := Color(1.0, 0.72, 0.42)
const TORCH_LIGHT := Color(1.0, 0.66, 0.36)

var _night_lights: Array = []
static var _solid_shapes: Dictionary = {}


## 작업장·시설 low-poly 모델을 Visual 아래에 붙이고 기존 placeholder(상자·작물 줄)는 숨긴다.
## placeholder 노드는 남겨 둔다(크기를 읽는 테스트·도구 호환). 모델이 없으면 null.
static func attach_model(visual: Node3D, path: String) -> Node3D:
	if visual == null or not ResourceLoader.exists(path):
		return null
	for child in visual.get_children():
		if child is Node3D:
			(child as Node3D).visible = false
	var model := (load(path) as PackedScene).instantiate() as Node3D
	model.name = "ArtModel"
	visual.add_child(model)
	_toon_no_shadow(model)
	attach_solid_collision(model)
	return model

static func attach_solid_collision(node: Node3D) -> void:
	if node is MeshInstance3D and node.mesh != null and not node.has_node("SolidCollision"):
		var shape := _solid_shapes.get(node.mesh) as ConcavePolygonShape3D
		if shape == null:
			shape = node.mesh.create_trimesh_shape()
			if shape != null:
				shape.backface_collision = true
				_solid_shapes[node.mesh] = shape
		if shape != null:
			var body := StaticBody3D.new()
			body.name = "SolidCollision"
			body.collision_layer = CollisionLayers3D.BUILDING
			body.collision_mask = 0
			body.add_to_group("building_model_colliders_3d")
			var collision := CollisionShape3D.new()
			collision.shape = shape
			body.add_child(collision)
			node.add_child(body)
	for child in node.get_children():
		if child is Node3D:
			attach_solid_collision(child)


static func attach(building: Node3D, core_type: String) -> BuildingDressing3D:
	if not CONFIG.has(core_type):
		return null
	var d := BuildingDressing3D.new()
	d.name = "BuildingDressing"
	building.add_child(d)
	d._build(core_type)
	return d


func _build(core_type: String) -> void:
	var foot: Vector2 = CONFIG[core_type][0]
	# 입구 옆 횃불(정면 = +Z, 오른쪽 앞 모서리)
	var torch := TORCH.instantiate() as Node3D
	torch.name = "EntranceTorch"
	torch.position = Vector3((foot.x / 2.0 + 0.5) * float(TORCH_SIDE.get(core_type, 1.0)), 0.0, foot.y / 2.0 + 0.5)
	add_child(torch)
	_toon_no_shadow(torch)
	_add_light("TorchLight", torch.position + Vector3(0.0, 2.3, 0.0), TORCH_LIGHT, 2.2, 7.0)
	# 정면 창문 빛 번짐(건물 앞 바닥과 벽을 따뜻하게)
	_add_light("WindowGlow", Vector3(0.0, 1.6, foot.y / 2.0 + 0.8), WINDOW_LIGHT, 1.3, 5.5)
	var game_time := get_node_or_null("/root/GameTime")
	if game_time != null:
		game_time.phase_changed.connect(_on_phase_changed)
		_set_night(game_time.get_phase() == game_time.Phase.NIGHT)
	else:
		_set_night(false)


func _add_light(light_name: String, pos: Vector3, color: Color, energy: float, light_range: float) -> void:
	var l := OmniLight3D.new()
	l.name = light_name
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.omni_attenuation = 1.2
	l.shadow_enabled = false
	add_child(l)
	_night_lights.append(l)
	NightLight3D.register(l, light_range)


func _on_phase_changed(phase: int, _day_number: int) -> void:
	var game_time := get_node_or_null("/root/GameTime")
	_set_night(game_time != null and phase == game_time.Phase.NIGHT)


func _set_night(on: bool) -> void:
	for l in _night_lights:
		(l as OmniLight3D).visible = on and not l.has_meta(SiegeTarget3D.META_DOWN)


func is_night_lit() -> bool:
	return not _night_lights.is_empty() and (_night_lights[0] as OmniLight3D).visible


static func add_detail(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var detail := MeshInstance3D.new()
	detail.name = mesh.resource_name
	detail.mesh = mesh
	detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(detail)
	return detail


static func _toon_no_shadow(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var base := mi.mesh.surface_get_material(s)
				var mat := (base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
				mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				mat.roughness = 1.0
				mi.set_surface_override_material(s, mat)
	for c in node.get_children():
		_toon_no_shadow(c)
