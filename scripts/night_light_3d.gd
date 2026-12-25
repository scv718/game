extends RefCounted
class_name NightLight3D

## ── 밤 어둠과 불빛 (2026-11-23 사용자: 야간전에는 횃불이 있어야 한다, 1+2+3 전부) ──
## - 밤에는 불빛(LIGHT_GROUP에 든 OmniLight3D, 반지름 meta "light_radius") 밖의 적이 '어둠 속'이다.
##   어둠 속 적은 흐리게 보이고 발밑 표시가 꺼지며, 아군 궁수·마법사의 사거리가 DARK_RANGE배로 준다.
## - 성벽 탑·성문 횃불, 건물 입구·창문 불빛, 플레이어가 지은 횃불대(TorchPost3D)가 불빛이다.
## - 아군 둘레 CARRY_RADIUS는 늘 보인다(붙어 싸우는 적은 보인다).
## - 낮에는 어디나 밝다.

const LIGHT_GROUP := "light_sources_3d"
const META_RADIUS := "light_radius"
const CARRY_RADIUS := 4.5
const DARK_RANGE := 0.6


## 불빛으로 등록한다(밤에 켜지는 OmniLight3D).
static func register(light: Light3D, radius: float) -> void:
	light.set_meta(META_RADIUS, radius)
	light.add_to_group(LIGHT_GROUP)


## 2026-11-23 사용자: 어둠(사거리 감소·횃불 효과)은 '완전한 밤'에만. 해질녘·저녁·새벽녘에는 적용하지 않는다.
## 조명(EnvironmentLighting3D.TIME_KEYS)이 밤 색으로 다 바뀐 0.58 ~ 새벽으로 넘어가기 시작하는 0.94 구간 =
## 밤 진행도 DARK_FROM ~ DARK_UNTIL.
const DARK_FROM := 0.16
const DARK_UNTIL := 0.88


static func is_night(tree: SceneTree) -> bool:
	var gt := tree.root.get_node_or_null("GameTime")
	if gt == null or gt.get_phase() != gt.Phase.NIGHT:
		return false
	var p: float = gt.get_phase_progress()
	return p >= DARK_FROM and p < DARK_UNTIL


## 2026-12-25 성능: 불빛의 자리와 반지름은 물리 틱마다 한 번만 모은다(적마다 모든 불빛의 켜짐까지 확인하던 것).
## 켜져 있는지는 반지름 안에 든 불빛만 그 자리에서 본다.
static var _frame := -1
static var _tree_id := 0
static var _lights: Array = []
static var _spots := PackedVector3Array()
static var _radii := PackedFloat64Array()


static func _gather(tree: SceneTree) -> void:
	var frame := Engine.get_physics_frames()
	if frame == _frame and _tree_id == tree.get_instance_id() and _lights.size() == tree.get_node_count_in_group(LIGHT_GROUP):
		return
	_frame = frame
	_tree_id = tree.get_instance_id()
	_lights = tree.get_nodes_in_group(LIGHT_GROUP)
	_spots.resize(_lights.size())
	_radii.resize(_lights.size())
	for i in _lights.size():
		var light := _lights[i] as Light3D
		_spots[i] = light.global_position if light != null else Vector3.ZERO
		_radii[i] = float(light.get_meta(META_RADIUS, 0.0)) if light != null else -1.0


static func _shining(node: Variant) -> bool:
	if not is_instance_valid(node) or not (node as Light3D).is_visible_in_tree():
		return false
	var owner_torch := (node as Node).get_parent() as TorchPost3D
	return owner_torch == null or owner_torch.is_burning()


## pos가 보이는가(낮이면 늘 true).
static func lit_at(tree: SceneTree, pos: Vector3) -> bool:
	if not is_night(tree):
		return true
	_gather(tree)
	for i in _spots.size():
		var dx := _spots[i].x - pos.x
		var dz := _spots[i].z - pos.z
		if sqrt(dx * dx + dz * dz) <= _radii[i] and _shining(_lights[i]):
			return true
	for m in tree.get_nodes_in_group("mercenaries_3d"):
		var p: Vector3 = m.global_position
		var dx := p.x - pos.x
		var dz := p.z - pos.z
		if sqrt(dx * dx + dz * dz) <= CARRY_RADIUS and m.get("alive") != false:
			return true
	return false


## 적이 어둠 속인가(적이 스스로 0.25초마다 갱신하는 lit 값).
static func is_dark(e: Node) -> bool:
	return e != null and is_instance_valid(e) and e.get("lit") == false
