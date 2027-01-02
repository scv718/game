extends RefCounted
class_name DefensePosts3D

## 방어 진지. 적은 서쪽에서 와서 바위산 앞에서 갈려 정문과 작은 문으로 온다(FortressLayout3D.ENEMY_ROADS).
## 진지 = 방어 방향(zone, 전투 AI용) + 지키는 지점(FortressLayout3D.POST_POINTS). 성문 진지는 문 바로 안쪽이다.
## - 주 전선: 앞 목책 둘 → 정문·작은 문 → 예비대 광장 → 장터 광장
## - 예비: 바위산 망루·문 앞 둘·저택 앞마당·뒷문
## 성벽 위는 진지가 아니다: 성벽 수비대(WallGarrison3D) 궁수가 밤마다 저절로 선다.
## 부대는 squad["post"], 정예는 MercenaryData meta "post"(저장에 실림). 진지가 없으면 방향의 기본 진지.

const WEST := MercenaryData.DefenseZone.WEST
const EAST := MercenaryData.DefenseZone.EAST
## id: [이름, 방향, 주 전선?]. "<문>_gate"는 그 이름의 성문, 나머지는 POST_POINTS의 지점.
const POSTS := {
	"front": ["앞 목책 왼쪽", WEST, true],
	"front_small": ["앞 목책 오른쪽", WEST, true],
	"west_gate": ["정문", WEST, true],
	"small_gate": ["작은 문", WEST, true],
	"camp": ["예비대 광장", WEST, true],
	"square": ["장터 광장", WEST, true],
	"lookout": ["바위산 망루", WEST, false],
	"outer": ["정문 앞", WEST, false],
	"outer_small": ["작은 문 앞", WEST, false],
	"manor": ["저택 앞마당", WEST, false],
	"east_gate": ["뒷문", EAST, false],
}
## 진지가 없는 배치(방향만)를 이름으로 보일 때 쓰는 기본 진지.
const ZONE_DEFAULT := {MercenaryData.DefenseZone.WEST: "west_gate", MercenaryData.DefenseZone.NORTH: "small_gate",
	MercenaryData.DefenseZone.EAST: "east_gate", MercenaryData.DefenseZone.SOUTH: "square"}
## 적이 오는 세계 방향 → 화면 기준 방위(화면 위 = 서쪽).
const APPROACH := {"west": "북쪽", "north": "동쪽", "east": "남쪽", "south": "서쪽"}


static func name_of(post: String) -> String:
	return str(POSTS.get(post, [""])[0])


static func gate_name(direction: String) -> String:
	return name_of(direction + "_gate")


static func zone_gate_name(zone: int) -> String:
	return name_of(ZONE_DEFAULT.get(zone, ""))


static func approach_name(direction: String) -> String:
	return APPROACH.get(direction, direction)


static func zone_of(post: String) -> int:
	return int(POSTS.get(post, ["", MercenaryData.DefenseZone.WEST])[1])


static func is_main(post: String) -> bool:
	return bool(POSTS.get(post, ["", 0, false])[2])


## 진지의 월드 지점. 정문은 서쪽 집결지, 작은 문은 북쪽 집결지, 뒷문은 동쪽 집결지.
static func point_of(tree: SceneTree, post: String) -> Vector3:
	if FortressLayout3D.POST_POINTS.has(post):
		return WorldCoords3D.flatten(Vector3(FortressLayout3D.POST_POINTS[post].x, 0.0, FortressLayout3D.POST_POINTS[post].y))
	var zone: Variant = ZONE_DEFAULT.find_key(post)
	var roster := tree.get_first_node_in_group("mercenary_roster_3d") if tree != null else null
	return roster.get_rally_point_for_zone(int(zone)) if roster != null and zone != null else Vector3.ZERO


## 진지가 있으면 그 지점, 없으면 방향의 집결 지점.
static func rally(tree: SceneTree, zone: int, post: String) -> Vector3:
	if POSTS.has(post):
		return point_of(tree, post)
	var roster := tree.get_first_node_in_group("mercenary_roster_3d") if tree != null else null
	return roster.get_rally_point_for_zone(zone) if roster != null else Vector3.ZERO


## 방향마다 맡은 문(ZONE_DEFAULT)에서 적이 오는 쪽.
const FACING := {MercenaryData.DefenseZone.WEST: Vector3.LEFT, MercenaryData.DefenseZone.EAST: Vector3.RIGHT,
	MercenaryData.DefenseZone.NORTH: Vector3.LEFT, MercenaryData.DefenseZone.SOUTH: Vector3.LEFT}


## 건물을 피해 자리를 옮기는 한계. 길찾기 지도는 장면을 연 뒤 1초쯤까지 비어 있거나(0) 성문 길목만 있다(1). 그때는 옮기지 않는다.
const SPOT_SHIFT := 6.0


## 진지 지점에서 offset(x = 옆, y = 적 쪽)만큼 떨어진 자리. 건물에 걸리면 걸을 수 있는 가장 가까운 곳.
static func spot(tree: SceneTree, rally_point: Vector3, zone: int, offset: Vector2) -> Vector3:
	var front: Vector3 = FACING.get(zone, Vector3.LEFT)
	var at := rally_point + front * offset.y + front.cross(Vector3.UP) * offset.x
	var map := tree.root.get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) < 2:
		return at
	var near := NavigationServer3D.map_get_closest_point(map, at)
	return Vector3(near.x, at.y, near.z) if WorldCoords3D.distance_xz(near, at) <= SPOT_SHIFT else at


## ── 2026-12-26 성문 자리: 예전 자리는 문에서 38~62 뒤라 밤새 적을 두고 서 있었다 ──
## 앞줄(근접)은 문 바로 안쪽, 뒷줄(마법사·치료사, 궁수)은 문 앞이 어두워도 사거리에 닿는 깊이. 가운데 문길은 비운다.
const HOLD_DEPTH: Array[float] = [6.5, 11.0, 13.5]
const HOLD_LANE := 3.4
const HOLD_GAP := 3.2
const HOLD_FILES := 6   # 더 넓히면 문 안쪽 건물에 걸린다


## 진지가 지키는 마을 성문. 성문 진지가 아니거나 성문이 없는 장면은 null(예전 자리 그대로).
static func gate_of(tree: SceneTree, post: String) -> Gate3D:
	if tree != null and post.ends_with("_gate"):
		for g in tree.get_nodes_in_group("gates_3d"):
			if "passage_size" in g and g.get_direction() == post.trim_suffix("_gate"):
				return g
	return null


## 성문에서 k번째로 설 자리. line: 0 앞줄, 1 마법사·치료사, 2 궁수.
static func hold_spot(tree: SceneTree, gate: Gate3D, zone: int, line: int, k: int) -> Vector3:
	var file := k % HOLD_FILES
	# 문루가 깊은 문(작은 문·뒷문)은 통로를 벗어난 안쪽에서 줄을 시작한다.
	var back: float = maxf(0.0, FortressLayout3D.GATES.get(gate.get_direction(), {"inner": 0.0}).inner - 3.0)
	var x := HOLD_LANE + (0.0 if line == 0 else HOLD_GAP * 0.5) + floorf(file / 2.0) * HOLD_GAP
	return spot(tree, WorldCoords3D.flatten(gate.global_position), zone,
		Vector2(x if file % 2 else -x, -(back + HOLD_DEPTH[line] + floorf(float(k) / HOLD_FILES) * HOLD_GAP)))


## 정예 Actor에게 지금 진지를 맡긴다(부대장은 부대가 따로 세운다).
static func hold(tree: SceneTree, actor: Node) -> void:
	var squads := tree.get_first_node_in_group("squad_roster_3d")
	if squads != null and squads.role_of(actor.merc_data.id) != "leader":
		actor.hold_at(gate_of(tree, post_of_merc(actor.merc_data)))


## 정예가 설 자리(부대 편성이 없는 장면은 진지 지점).
static func merc_spot(tree: SceneTree, m: MercenaryData) -> Vector3:
	var squads := tree.get_first_node_in_group("squad_roster_3d")
	return squads.elite_spot(m) if squads != null else rally(tree, m.defense_zone, str(m.get_meta("post", "")))


## 지금 맡은 진지 id(진지가 없으면 방향의 기본 진지, 방향도 없으면 "").
static func post_of_squad(squad: Dictionary) -> String:
	var p := str(squad.get("post", ""))
	return p if POSTS.has(p) else str(ZONE_DEFAULT.get(int(squad.get("zone", 0)), ""))


static func post_of_merc(m: MercenaryData) -> String:
	if m == null:
		return ""
	var p := str(m.get_meta("post", ""))
	return p if POSTS.has(p) else str(ZONE_DEFAULT.get(int(m.defense_zone), ""))


## 정예를 진지에 둔다(방향 + 지점). 밤이면 바로 그 지점으로 간다.
static func assign_merc(tree: SceneTree, merc_id: String, post: String) -> bool:
	var roster := tree.get_first_node_in_group("mercenary_roster_3d")
	if roster == null or not POSTS.has(post):
		return false
	var m: MercenaryData = roster.get_mercenary(merc_id)
	if m == null or not m.alive:
		return false
	roster.set_defense_zone(merc_id, zone_of(post))
	m.set_meta("post", post)
	var actor: Node = roster.get_actor(merc_id)
	if actor != null and is_instance_valid(actor) and actor.has_method("set_defense_zone"):
		actor.set_defense_zone(zone_of(post), merc_spot(tree, m))
		hold(tree, actor)
	return true
