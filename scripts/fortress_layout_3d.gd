extends RefCounted
class_name FortressLayout3D

## 통합(2026-10-27): 변방 분지 크로스로드의 평면 배치(단일 소스). 컨셉아트 3장 기준.
## 성벽·관문(TownWall3D), 지면(GroundTiles3D), 마을 채움(TownFill3D), 테스트가
## 모두 이 값을 읽는다.
##
## 방향(WorldMap.DIRECTION_ROLES와 일치):
##   - 서쪽 = 주 위협. 트인 평야 너머 오염 지대와 포탈, 그 앞에 목책·화톳불이 있는 메마른 전선.
##   - 북쪽 = 보조 위협. 평야 너머 균열.
##   (2026-10-29 산맥과 고개 방벽을 뺐다. 마을 성벽이 유일한 방어선이다.)
##   - 동쪽 = 왕도(후방). 개울과 돌다리, 동남쪽 채석장.
##   - 남쪽 = 농장 지대(밀밭·풍차·농가).
##   - 마을(컨셉아트 2): 12각 마을 성벽 안의 계획된 마을. 사방 성문에서 들어온 큰길이 중앙 분수
##     광장에서 만나고, 위아래 골목 두 줄이 구획을 나눈다. 집은 길을 따라 늘어서 길을 바라본다.
##     거점 = 북쪽 중앙의 영주 저택(낮은 벽돌 담장 정원), 진입로가 광장으로 곧장 이어진다.
##     핵심 상점은 광장 둘레 큰길·골목에 정면을 둔다. 군사 구역과 밭은 성 밖이다.
## 좌표: x = 동쪽(+), z = 남쪽(+), 마을 중심(SettlementCenter) 원점, 단위 = world unit.
## 2026-10-28: 영지 전체를 1.4배로 넓혔다(위치·산 크기). 건물 실제 크기와 광장 반경은 그대로다.
## 2026-10-31: 큰 도트 캐릭터와 비율을 맞추려고 영지 배치와 건물·성벽 크기를 함께 1.5배로 키웠다.
## 2026-11-29 사용자: 마을 넓이 2배(위치만 벌림, 건물 크기·개수는 그대로). 아래 좌표는 모두 spread()로 옮긴 값이다:
##   광장(축별 |t| ≤ SPREAD_INNER)은 그대로, 마을 성벽 안쪽(≤ SPREAD_TOWN)은 SPREAD_K배로 벌리고, 그 밖은 SPREAD_D만큼
##   바깥으로 민다. 영주 저택·담장은 크기를 지키려고 통째로 옮겼다(ESTATE 중심 기준 이동).

## 건물·성벽 표시 배율(나무·덤불은 제외).
const BUILDING_SCALE := 1.5
## 마을 넓이 2배(2026-11-29) 배치 변환 상수. 성벽 안 면적이 약 2배(가로·세로 √2배)가 된다.
const SPREAD_INNER := 12.0
const SPREAD_TOWN := 110.0
const SPREAD_K := (SPREAD_TOWN * 1.41421356 - SPREAD_INNER) / (SPREAD_TOWN - SPREAD_INNER)
const SPREAD_D := SPREAD_TOWN * 1.41421356 - SPREAD_TOWN


## 옛 배치(2026-11-29 이전) 좌표 → 지금 배치 좌표. 축별로 따로 옮긴다(직선·사각형이 그대로 유지된다).
## 상수 좌표는 이미 옮긴 값이고, 코드 안에 남은 옛 좌표를 옮길 때 쓴다.
static func spread(p: Vector2) -> Vector2:
	return Vector2(_spread_axis(p.x), _spread_axis(p.y))


static func spread3(p: Vector3) -> Vector3:
	return Vector3(_spread_axis(p.x), p.y, _spread_axis(p.z))


static func _spread_axis(t: float) -> float:
	var a := absf(t)
	if a <= SPREAD_INNER:
		return t
	if a <= SPREAD_TOWN:
		return signf(t) * (SPREAD_INNER + (a - SPREAD_INNER) * SPREAD_K)
	return signf(t) * (a + SPREAD_D)

## 서쪽 고개 방벽(남북 직선). 중간 꼭짓점마다 탑, 가운데 관문. 양 끝은 고개 절벽에 박힌다.
const WEST_WALL := [Vector2(-205.2, -86.7), Vector2(-205.2, -40.6), Vector2(-205.2, 40.6), Vector2(-205.2, 86.7)]
const WEST_GATES := [Vector2(-205.2, 0.0)]
## 북쪽 고개 관문(동서 직선)
const NORTH_WALL := [Vector2(-74.4, -243.0), Vector2(-34.4, -243.0), Vector2(34.4, -243.0), Vector2(74.4, -243.0)]
const NORTH_GATES := [Vector2(0.0, -243.0)]
## 마을 성벽(12각). 성문은 큰길이 지나는 네 곳(서·동·남·북). 핵심 건물 위치는 main_3d.tscn과 맞춘다.
const TOWN_WALL := [
	Vector2(-135.9, -92.0), Vector2(-92.9, -117.5), Vector2(-31.3, -129.8), Vector2(37.5, -129.8), Vector2(99.0, -111.3), Vector2(142.1, -55.9),
	Vector2(142.1, 55.9), Vector2(99.0, 117.5), Vector2(31.3, 135.9), Vector2(-31.3, 135.9), Vector2(-92.9, 117.5), Vector2(-135.9, 92.0),
]
## 2026-11-22 사용자: 북문을 북쪽 성벽 가운데로(예전 (-42, -89.1) 모퉁이 쪽).
const TOWN_GATES := [Vector2(-135.9, 0.0), Vector2(142.1, 0.0), Vector2(0.0, 135.9), Vector2(0.0, -129.8)]
## 2026-11-16 사용자: "성문이 한 칸짜리라 작다, 적어도 서쪽은 2~3칸짜리 큰 성문으로". 성문별 폭 배율.
## 통로·문루(탑·아치·문짝)·충돌이 모두 이 배율로 커진다. 서문 = 적이 몰려오는 정문.
const DISTRICT_SPACING := 0.8
const GATE_WIDTH_MULT := {Vector2(-135.9, 0.0): 2.5}


## The source plots and legacy saves use the original perimeter. Gameplay uses
## the wall actually built for this scene, including its full-width entrances.
static func rings_for(context: Node) -> Array:
	if is_instance_valid(context) and context.is_inside_tree():
		var wall := context.get_tree().get_first_node_in_group("town_perimeter_3d")
		if wall:
			return wall.rings
	return RINGS


static func inside_defenses(context: Node, p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, PackedVector2Array(rings_for(context)[0].points))


static func gate_width_mult(g: Vector2) -> float:
	for k in GATE_WIDTH_MULT:
		if (k as Vector2).distance_to(g) < 0.5 or (k * DISTRICT_SPACING).distance_to(g) < 0.5:
			return float(GATE_WIDTH_MULT[k])
	return 1.0


## 거점(0, -27) = 영주 저택. 낮은 벽돌 담장으로 두르고 남쪽 철문으로 광장과 잇는다.
## 2026-11-04: 성(거점)을 포탈(서쪽) 반대편인 마을 동쪽 끝으로 옮겼다. 적은 서문→큰길→광장을 지나야 성에 닿는다.
## 정문은 서쪽(광장 쪽), 뒷문은 동쪽(동문·강·왕도 쪽). 성 정면도 서쪽 정문을 본다(main_3d.tscn Keep yaw -90°).
const ESTATE := [Vector2(78.0, -21.0), Vector2(120.0, -21.0), Vector2(120.0, 21.0), Vector2(78.0, 21.0)]
const ESTATE_GATES := [Vector2(78.0, 0.0), Vector2(120.0, 0.0)]
const ESTATE_REF := Vector2(99.0, 0.0)

## 성벽 고리: 고개 방벽(WEST_WALL·NORTH_WALL)은 산맥과 함께 뺐다(지면 오염 경계 기준으로만 쓴다).
## 점, 닫힘, 성문, 크기 배율, 바깥 판정 기준점(이 점에서 먼 쪽이 바깥), 양식(TownWall3D.STYLES)
const RINGS := [
	{"name": "town_wall", "points": TOWN_WALL, "closed": true, "gates": TOWN_GATES, "scale": BUILDING_SCALE, "ref": Vector2.ZERO, "style": "fortress"},
	{"name": "estate", "points": ESTATE, "closed": true, "gates": ESTATE_GATES, "scale": BUILDING_SCALE, "ref": ESTATE_REF, "style": "garden"},
]
## 무너진 구간: [고리 이름, 변 번호, 변 안 구간 번호]. 서쪽 방벽은 늘 보수 중이다.
const BROKEN := [["west_wall", 0, 0], ["west_wall", 2, 0]]

## 산맥: [종류, 중심 xz, y 회전(도), 배율]. 2026-10-29 산맥을 뺐다(화면이 깔끔하고, 적이 고개 밖으로도
## 돌아 들어와 방어가 어려워진다). 비워 두면 지면 암반·미니맵·산기슭 돌·나무 제외가 모두 사라진다.
const MOUNTAINS := []

## 길 [시작, 끝, 반폭, 포장 여부]. 마을 안 큰길·골목은 흙길, 자갈은 광장·저택 진입로뿐.
const ROADS := [
	# The workshops share a delivery lane between the smithy and builders guild.
	[Vector2(0.0, -86.3), Vector2(19.3, -86.3), 1.0, false],
	[Vector2(19.3, -86.3), Vector2(28.1, -86.7), 1.0, false],
	# 동서 큰길: 서쪽 고개 → 군사 구역 → 서문 → 광장 → 동문 → 돌다리 → 왕도
	[Vector2(-368.1, 20.8), Vector2(-297.6, 4.2), 2.7, false], [Vector2(-297.6, 4.2), Vector2(-205.2, 0.0), 3.0, false],
	[Vector2(-205.2, 0.0), Vector2(-135.9, 0.0), 3.0, false], [Vector2(-135.9, 0.0), Vector2(-10.5, 0.0), 3.0, false],
	[Vector2(10.5, 0.0), Vector2(78.0, 0.0), 3.0, true], [Vector2(120.0, 0.0), Vector2(142.1, 0.0), 3.0, false],
	[Vector2(142.1, 0.0), Vector2(180.0, 19.0), 3.0, false],
	[Vector2(180.0, 19.0), Vector2(217.8, 25.2), 3.0, false], [Vector2(217.8, 25.2), Vector2(465.6, 2.1), 2.7, false],
	# 남북: 북쪽 고개 → 북문 → 서쪽 남북길(넓은 주점 자리를 비켜 x=-24) → 큰길 / 광장 → 남문 → 농장
	[Vector2(-20.8, -363.6), Vector2(-12.9, -329.1), 2.4, false], [Vector2(-12.9, -329.1), Vector2(0.0, -243.0), 2.7, false],
	[Vector2(0.0, -243.0), Vector2(0.0, -129.8), 2.7, false],
	[Vector2(0.0, 10.5), Vector2(0.0, 135.9), 2.7, false], [Vector2(0.0, 135.9), Vector2(6.3, 209.4), 2.4, false],
	[Vector2(6.3, 209.4), Vector2(0.0, 308.1), 2.1, false],
	# 골목: 북쪽 줄(저택 양옆), 남쪽 줄
	[Vector2(-117.5, -49.8), Vector2(-28.3, -49.8), 1.8, false], [Vector2(28.3, -49.8), Vector2(123.6, -49.8), 1.8, false],
	[Vector2(-117.5, 55.9), Vector2(123.6, 55.9), 1.8, false], [Vector2(28.3, -49.8), Vector2(28.3, 0.0), 1.65, false],
	# 성 진입로(자갈): 서쪽 정문 → 성 현관(정면이 서쪽 정문을 본다), 성 뒤 → 동쪽 뒷문
	[Vector2(78.0, 0.0), Vector2(90.9, 0.0), 2.4, true], [Vector2(107.1, 0.0), Vector2(120.0, 0.0), 2.1, true],
	# 옛 저택 자리(북쪽 중앙): 광장에서 북쪽 시설 구역으로 가는 흙길
	[Vector2(0.0, -10.5), Vector2(0.0, -129.8), 2.4, false],
	# 채석장 길, 군사 구역 골목(막사·묘지 / 훈련장)
	[Vector2(222.0, 25.2), Vector2(297.4, 144.9), 1.95, false],
	[Vector2(-171.6, 0.0), Vector2(-171.6, -105.2), 1.8, false], [Vector2(-171.6, 0.0), Vector2(-171.6, 92.9), 1.8, false],
]
## 길을 따라 집을 늘어세우는 구간: [시작, 끝, 양쪽(0) / 왼쪽(1) / 오른쪽(-1)]. 집 정면은 길을 본다.
const STREETS := [
	[Vector2(-129.8, 0.0), Vector2(-19.0, 0.0), 0], [Vector2(19.0, 0.0), Vector2(73.8, 0.0), 0],
	[Vector2(0.0, -19.0), Vector2(0.0, -117.5), 0],
	[Vector2(0.0, 19.0), Vector2(0.0, 129.8), 0], [Vector2(-68.3, -92.9), Vector2(-68.3, -4.2), 0],
	[Vector2(-129.8, -49.8), Vector2(-28.3, -49.8), 0], [Vector2(28.3, -49.8), Vector2(129.8, -49.8), 0],
	[Vector2(-129.8, 55.9), Vector2(129.8, 55.9), 0],
]
## 광장(중심 xz, 반지름): 분수대(반지름 3.3)를 두르는 둥근 자갈 광장.
const PLAZA := Vector3(0.0, 0.0, 10.5)
## 마을 공터(중심 xz, 반지름): 이 안의 풀은 밟혀 메마른 톤.
const VILLAGE := Vector3(0.0, 4.2, 135.9)
## 군사 구역(마을 성벽과 서쪽 방벽 사이): 흙이 드러난 땅.
const MILITARY := Rect2(-201.0, -135.9, 55.8, 265.7)
## 오염: 서쪽 고개 바깥(x < 이 값)과 북쪽 고개 바깥(z < 이 값)에서 점점 짙어진다.
const CORRUPT_WEST_X := -247.2
const CORRUPT_NORTH_Z := -280.8
## 동쪽 개울: x = STREAM.x + STREAM.y * sin(z * STREAM.z), 반폭 STREAM_HALF
const STREAM := Vector3(192.6, 14.7, 0.0167)
const STREAM_HALF := 5.7
## 밭: [중심 xz, 반폭 xz, 작물(0 밀 / 1 채소 / 2 밀·이랑 남북 / 3 채소·이랑 남북)]
## 2026-11-22 사용자: 남쪽 논·밭은 지움(농가·풍차와 함께). 빈 목록이면 지면 밭 그림·울타리·미니맵 밭도 없다.
const FIELDS := []


static func ring_edges(ring: Dictionary) -> Array:
	var pts: Array = ring["points"]
	var out := []
	var n := pts.size()
	var count := n if ring["closed"] else n - 1
	for i in count:
		out.append([pts[i], pts[(i + 1) % n]])
	return out


static func seg_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var h := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return (p - a - ab * h).length()


## 가장 가까운 성벽·담장 중심선까지 거리(모든 고리).
static func wall_distance(p: Vector2, context: Node = null) -> float:
	var best := INF
	for ring in rings_for(context):
		for e in ring_edges(ring):
			best = minf(best, seg_distance(p, e[0], e[1]))
	return best


## 가장 가까운 길/광장 가장자리까지 거리(음수 = 길 위).
static func road_distance(p: Vector2) -> float:
	var best := INF
	for r in ROADS:
		best = minf(best, seg_distance(p, r[0], r[1]) - float(r[2]))
	return minf(best, p.distance_to(Vector2(PLAZA.x, PLAZA.y)) - PLAZA.z)


static func stream_x(z: float) -> float:
	var local_x := STREAM.x + STREAM.y * sin(z * STREAM.z)
	var trunk := 381.6 + sin(z * (0.016 / 3.0)) * 81.0 + sin(z * (0.033 / 3.0) + 0.7) * 27.0
	return lerpf(local_x, trunk, smoothstep(335.6, 610.6, absf(z)))


static func in_stream(p: Vector2, margin := 0.0) -> bool:
	return absf(p.x - stream_x(p.y)) < STREAM_HALF + margin


static func in_field(p: Vector2, margin := 0.0) -> bool:
	for f in FIELDS:
		var c: Vector2 = f[0]
		var h: Vector2 = f[1]
		if absf(p.x - c.x) < h.x + margin and absf(p.y - c.y) < h.y + margin:
			return true
	return false


## 산 몸통(충돌 상자와 같은 크기) 안인지. 배치 회피용.
static func in_mountain(p: Vector2, margin := 0.0) -> bool:
	for m in MOUNTAINS:
		var half: Vector2 = Mountains3D.body_half(m[0]) * float(m[3]) + Vector2(margin, margin)
		var local := (p - (m[1] as Vector2)).rotated(deg_to_rad(float(m[2])))
		if absf(local.x) < half.x and absf(local.y) < half.y:
			return true
	return false


static func inside_town(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, PackedVector2Array(TOWN_WALL))


static func inside_estate(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, PackedVector2Array(ESTATE))
