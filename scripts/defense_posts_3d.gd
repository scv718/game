extends RefCounted
class_name DefensePosts3D

## 방어 진지(2026-11-19, 사용자: "전장을 서쪽 한 곳으로 고정"). 적은 서쪽 포탈에서만 온다(북쪽 포탈 제거).
## 성문 네 곳 대신 서쪽 전선을 따라 겹겹이 진지를 둔다. 진지 = 방어 방향(zone, 전투 AI용) + 지키는 지점.
## - 주 전선: 전방 목책 → 군사 구역 → 북문 → 광장(최후 방어선)
## - 예비: 동문·남문·서문. 표시만 전투 화면 기준이며 월드 방향과 저장 키는 그대로 쓴다.
## 부대는 squad["post"], 정예는 MercenaryData meta "post"(저장에 실림). 진지가 없으면 예전처럼 방향의 집결 지점.

const WEST := MercenaryData.DefenseZone.WEST
## id: [이름, 방향, 지점(월드 XZ, 없으면 방향의 집결 지점), 주 전선?]
const POSTS := {
	"front": ["전방 목책", MercenaryData.DefenseZone.WEST, Vector2(-259.6, 2.0), true],
	"camp": ["군사 구역", MercenaryData.DefenseZone.WEST, Vector2(-171.6, 2.0), true],
	## 2026-11-29 사용자: 성벽 위는 진지가 아니다. 성벽 수비대(WallGarrison3D) 궁수가 밤마다 저절로 선다.
	## 예전 저장의 "west_wall"은 POSTS에 없으니 북문(ZONE_DEFAULT)으로 돌아간다.
	"west_gate": ["북문", MercenaryData.DefenseZone.WEST, null, true],
	"square": ["광장", MercenaryData.DefenseZone.WEST, Vector2(-17.9, 4.0), true],
	"north_gate": ["동문", MercenaryData.DefenseZone.NORTH, null, false],
	"east_gate": ["남문", MercenaryData.DefenseZone.EAST, null, false],
	"south_gate": ["서문", MercenaryData.DefenseZone.SOUTH, null, false],
}
## 진지가 없는 예전 배치(방향만)를 이름으로 보일 때 쓰는 기본 진지.
const ZONE_DEFAULT := {MercenaryData.DefenseZone.WEST: "west_gate", MercenaryData.DefenseZone.NORTH: "north_gate",
	MercenaryData.DefenseZone.EAST: "east_gate", MercenaryData.DefenseZone.SOUTH: "south_gate"}


static func name_of(post: String) -> String:
	return str(POSTS.get(post, [""])[0])


static func gate_name(direction: String) -> String:
	return name_of(direction + "_gate")


static func zone_gate_name(zone: int) -> String:
	return name_of(ZONE_DEFAULT.get(zone, ""))


static func approach_name(direction: String) -> String:
	var gate := gate_name(direction)
	return gate.left(1) + "쪽" if not gate.is_empty() else direction


static func zone_of(post: String) -> int:
	return int(POSTS.get(post, ["", MercenaryData.DefenseZone.WEST])[1])


static func is_main(post: String) -> bool:
	return bool(POSTS.get(post, ["", 0, null, false])[3])


## 진지의 월드 지점. 지점이 없는 진지(성문)는 그 방향의 집결 지점.
static func point_of(tree: SceneTree, post: String) -> Vector3:
	var entry: Array = POSTS.get(post, [])
	if entry.is_empty():
		return Vector3.ZERO
	if entry[2] != null:
		return Vector3((entry[2] as Vector2).x, 0.0, (entry[2] as Vector2).y)
	var roster := tree.get_first_node_in_group("mercenary_roster_3d") if tree != null else null
	return roster.get_rally_point_for_zone(int(entry[1])) if roster != null else Vector3.ZERO


## 진지가 있으면 그 지점, 없으면 방향의 집결 지점.
static func rally(tree: SceneTree, zone: int, post: String) -> Vector3:
	if POSTS.has(post):
		return point_of(tree, post)
	var roster := tree.get_first_node_in_group("mercenary_roster_3d") if tree != null else null
	return roster.get_rally_point_for_zone(zone) if roster != null else Vector3.ZERO


## 성문마다 적이 오는 쪽.
const FACING := {MercenaryData.DefenseZone.WEST: Vector3.LEFT, MercenaryData.DefenseZone.EAST: Vector3.RIGHT,
	MercenaryData.DefenseZone.NORTH: Vector3.FORWARD, MercenaryData.DefenseZone.SOUTH: Vector3.BACK}


## 건물을 피해 자리를 옮기는 한계. 길찾기 지도가 아직 비어 있으면 가장 가까운 곳이 원점(0,0)으로 나온다.
const SPOT_SHIFT := 6.0


## 진지 지점에서 offset(x = 옆, y = 적 쪽)만큼 떨어진 자리. 건물에 걸리면 걸을 수 있는 가장 가까운 곳.
static func spot(tree: SceneTree, rally_point: Vector3, zone: int, offset: Vector2) -> Vector3:
	var front: Vector3 = FACING.get(zone, Vector3.LEFT)
	var at := rally_point + front * offset.y + front.cross(Vector3.UP) * offset.x
	var map := tree.root.get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return at
	var near := NavigationServer3D.map_get_closest_point(map, at)
	return Vector3(near.x, at.y, near.z) if WorldCoords3D.distance_xz(near, at) <= SPOT_SHIFT else at


## ── 2026-12-26 성문 자리: 예전 자리는 문에서 38~62 뒤라 밤새 적을 두고 서 있었다 ──
## 앞줄(근접)은 문 바로 안쪽, 뒷줄(마법사·치료사, 궁수)은 문 앞이 어두워도 사거리에 닿는 깊이. 가운데 문길은 비운다.
const HOLD_DEPTH: Array[float] = [6.5, 11.0, 13.5]
const HOLD_LANE := 3.4
const HOLD_GAP := 3.2
const HOLD_FILES := 6   # 더 넓히면 북문 안쪽 건물에 걸린다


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
	var x := HOLD_LANE + (0.0 if line == 0 else HOLD_GAP * 0.5) + floorf(file / 2.0) * HOLD_GAP
	return spot(tree, WorldCoords3D.flatten(gate.global_position), zone,
		Vector2(x if file % 2 else -x, -(HOLD_DEPTH[line] + floorf(float(k) / HOLD_FILES) * HOLD_GAP)))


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
