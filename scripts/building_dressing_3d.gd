extends Node3D
class_name BuildingDressing3D

## 통합(2026-10-27): low-poly 건물 주변 연출을 건물 자식으로 붙인다.
## - 바닥 패드: 건물 GLB에는 바닥이 없으므로 footprint보다 약간 큰 지면 타일(포장석/흙)을 깐다.
## - 밤 조명: 입구 옆 횃불 기둥(점광원) + 정면 창문 빛 번짐(점광원). NIGHT에만 켠다.
## 건물의 Visual 슬롯 아래에 붙는 시각 요소만 추가하며 충돌·내비게이션·선택에는 관여하지 않는다(그림자도 끈다).

const TORCH := preload("res://assets/production/lowpoly_env/torch.glb")
const PADS := {
	"paving": preload("res://assets/production/lowpoly_env/ground_paving.glb"),
	"dirt": preload("res://assets/production/lowpoly_env/ground_dirt.glb"),
}
const TILE := 4.0
## core_type -> [footprint(x, z), 바닥 종류]
const CONFIG := {
	"keep": [Vector2(10, 8), "paving"],
	"tavern": [Vector2(6, 5), "paving"],
	"inn": [Vector2(7, 6), "dirt"],
	"grocery": [Vector2(6, 5), "dirt"],
	"equipment": [Vector2(6, 5), "dirt"],
	"barracks": [Vector2(7, 6), "dirt"],
}
const WINDOW_LIGHT := Color(1.0, 0.72, 0.42)
const TORCH_LIGHT := Color(1.0, 0.66, 0.36)

var _night_lights: Array = []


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
	var pad_kind: String = CONFIG[core_type][1]
	# 바닥 패드(GLB 원점 = 타일 중앙 바닥, 4 x 4)
	var pad := (PADS[pad_kind] as PackedScene).instantiate() as Node3D
	pad.name = "GroundPad"
	pad.scale = Vector3((foot.x + 1.0) / TILE, 1.0, (foot.y + 1.0) / TILE)
	pad.position = Vector3(0.0, 0.004, 0.0)
	add_child(pad)
	_toon_no_shadow(pad)
	# 입구 옆 횃불(정면 = +Z, 오른쪽 앞 모서리)
	var torch := TORCH.instantiate() as Node3D
	torch.name = "EntranceTorch"
	torch.position = Vector3(foot.x / 2.0 + 0.5, 0.0, foot.y / 2.0 + 0.5)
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


func _on_phase_changed(phase: int, _day_number: int) -> void:
	var game_time := get_node_or_null("/root/GameTime")
	_set_night(game_time != null and phase == game_time.Phase.NIGHT)


func _set_night(on: bool) -> void:
	for l in _night_lights:
		(l as OmniLight3D).visible = on


func is_night_lit() -> bool:
	return not _night_lights.is_empty() and (_night_lights[0] as OmniLight3D).visible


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
