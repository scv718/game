extends RefCounted
class_name DefensePosts3D

## 방어 진지(2026-11-19, 사용자: "전장을 서쪽 한 곳으로 고정"). 적은 서쪽 포탈에서만 온다(북쪽 포탈 제거).
## 성문 네 곳 대신 서쪽 전선을 따라 겹겹이 진지를 둔다. 진지 = 방어 방향(zone, 전투 AI용) + 지키는 지점.
## - 서쪽 전선(주): 전방 목책 → 군사 구역 → 서문 → 광장(최후 방어선)
## - 예비: 북문·동문·남문(나중의 북쪽 침략·기습 대비)
## 부대는 squad["post"], 정예는 MercenaryData meta "post"(저장에 실림). 진지가 없으면 예전처럼 방향의 집결 지점.

const WEST := MercenaryData.DefenseZone.WEST
## id: [이름, 방향, 지점(월드 XZ, 없으면 방향의 집결 지점), 주 전선?]
const POSTS := {
	"front": ["전방 목책", MercenaryData.DefenseZone.WEST, Vector2(-214.0, 2.0), true],
	"camp": ["군사 구역", MercenaryData.DefenseZone.WEST, Vector2(-126.0, 2.0), true],
	## 2026-11-21 성벽 수비: 서문 둘레 성벽 위(WallRampart3D). 원거리는 성 밖을 쏘고 근접은 기어오른 적을 막는다. 자리가 모자라면 성문 안쪽.
	"west_wall": ["서쪽 성벽", MercenaryData.DefenseZone.WEST, null, true],
	"west_gate": ["서문", MercenaryData.DefenseZone.WEST, null, true],
	"square": ["광장", MercenaryData.DefenseZone.WEST, Vector2(-16.0, 4.0), true],
	"north_gate": ["북문", MercenaryData.DefenseZone.NORTH, null, false],
	"east_gate": ["동문", MercenaryData.DefenseZone.EAST, null, false],
	"south_gate": ["남문", MercenaryData.DefenseZone.SOUTH, null, false],
}
## 진지가 없는 예전 배치(방향만)를 이름으로 보일 때 쓰는 기본 진지.
const ZONE_DEFAULT := {MercenaryData.DefenseZone.WEST: "west_gate", MercenaryData.DefenseZone.NORTH: "north_gate",
	MercenaryData.DefenseZone.EAST: "east_gate", MercenaryData.DefenseZone.SOUTH: "south_gate"}


static func name_of(post: String) -> String:
	return str(POSTS.get(post, [""])[0])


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
		actor.set_defense_zone(zone_of(post), point_of(tree, post))
		if post == WallRampart3D.POST:
			WallRampart3D.deploy(tree, [actor])
	return true
