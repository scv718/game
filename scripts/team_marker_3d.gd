extends MeshInstance3D
class_name TeamMarker3D

## 통합(2026-10-27): 밤 전투 가독성용 발밑 팀 색 원판.
## 밤 조명에서는 유닛 몸체가 어둠에 묻히므로, 조명 영향을 받지 않는(unshaded) 원판을 NIGHT에만 보인다.
## 아군 = 청색, 적 = 적색. 그림자·충돌·선택에는 관여하지 않는다.

const ALLY_COLOR := Color(0.38, 0.62, 1.0)
const ENEMY_COLOR := Color(1.0, 0.36, 0.28)
## 2026-11-19 사용자: "팀 표시도 빼기" → 끔. 다시 쓰려면 true로.
const ENABLED := false


static func attach(owner_node: Node3D, color: Color) -> TeamMarker3D:
	if not ENABLED:
		return null
	var marker := TeamMarker3D.new()
	marker.name = "TeamMarker"
	var disc := CylinderMesh.new()
	disc.top_radius = 0.55
	disc.bottom_radius = 0.55
	disc.height = 0.02
	disc.radial_segments = 12
	marker.mesh = disc
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	marker.material_override = mat
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.position = Vector3(0.0, 0.03, 0.0)
	owner_node.add_child(marker)
	return marker


func _ready() -> void:
	var game_time := get_node_or_null("/root/GameTime")
	if game_time == null:
		visible = false
		return
	game_time.phase_changed.connect(_on_phase_changed)
	visible = game_time.get_phase() == game_time.Phase.NIGHT


func _on_phase_changed(phase: int, _day_number: int) -> void:
	var game_time := get_node_or_null("/root/GameTime")
	visible = game_time != null and phase == game_time.Phase.NIGHT
