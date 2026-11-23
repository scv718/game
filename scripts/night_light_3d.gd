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


## pos가 보이는가(낮이면 늘 true).
static func lit_at(tree: SceneTree, pos: Vector3) -> bool:
	if not is_night(tree):
		return true
	for l in tree.get_nodes_in_group(LIGHT_GROUP):
		var light := l as Light3D
		if light == null or not light.is_visible_in_tree():
			continue
		var owner_torch := light.get_parent() as TorchPost3D
		if owner_torch != null and not owner_torch.is_burning():
			continue
		var r := float(light.get_meta(META_RADIUS, 0.0))
		if WorldCoords3D.distance_xz(light.global_position, pos) <= r:
			return true
	for m in tree.get_nodes_in_group("mercenaries_3d"):
		if is_instance_valid(m) and m.get("alive") != false \
				and WorldCoords3D.distance_xz((m as Node3D).global_position, pos) <= CARRY_RADIUS:
			return true
	return false


## 적이 어둠 속인가(적이 스스로 0.25초마다 갱신하는 lit 값).
static func is_dark(e: Node) -> bool:
	return e != null and is_instance_valid(e) and e.get("lit") == false
