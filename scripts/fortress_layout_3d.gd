extends RefCounted
class_name FortressLayout3D

## 통합(2026-10-27): 최전선 요새 크로스로드의 평면 배치(단일 소스).
## 성벽(TownWall3D), 지면(GroundTiles3D), 성내 채움(TownFill3D), 테스트가 모두 이 값을 읽는다.
##
## 방향(WorldMap.DIRECTION_ROLES와 일치): 서쪽 = 주 위협(포탈) 전선, 북쪽 = 보조 위협,
## 동쪽 = 왕도 출구(후방·민간), 남쪽 = 향후 이벤트.
##   - 외성벽: 서쪽으로 돌출한 12각 불규칙 다각형, 사방 성문, 바깥에 말라붙은 해자.
##   - 서쪽 이중 성벽: x=-50 내성벽. 두 벽 사이는 방책이 깔린 살상 지대.
##   - 서쪽 군사 구역(막사·훈련장·묘지), 중앙 분수 광장·상점, 거점 = 변방 영주 저택
##     (원작: 붉은 벽돌·대리석 저택, 낮은 벽돌 담장과 철문 앞마당), 동·남쪽 민간 구역, 동문 밖 판자촌.
## 좌표: x = 동쪽(+), z = 남쪽(+), 마을 중심(SettlementCenter) 원점, 단위 = world unit.

const OUTER := [
	Vector2(-58, -44), Vector2(-18, -50), Vector2(20, -50), Vector2(48, -38),
	Vector2(58, -12), Vector2(58, 14), Vector2(48, 40), Vector2(20, 50),
	Vector2(-18, 50), Vector2(-58, 44), Vector2(-64, 14), Vector2(-64, -14),
]
const OUTER_GATES := [Vector2(1, -50), Vector2(58, 1), Vector2(1, 50), Vector2(-64, 0)]
## 서쪽 내성벽(열린 선). 양 끝은 외성벽 위에 닿는다.
const INNER_WEST := [Vector2(-50, -45.2), Vector2(-50, 45.2)]
const INNER_WEST_GATES := [Vector2(-50, 0)]
## 거점(25, -3) = 영주 저택. 성벽이 아니라 낮은 벽돌 담장으로 두르고 남쪽 철문 하나로 드나든다.
## 앞마당(저택 정면 ~ 철문)은 진입로·정원, 왕도는 담장 남쪽으로 돌아간다.
const ESTATE := [Vector2(15, -11), Vector2(35, -11), Vector2(35, 9), Vector2(15, 9)]
const ESTATE_GATES := [Vector2(25, 9)]
const ESTATE_REF := Vector2(25, -1)

## 성벽 고리: 점, 닫힘, 성문, 크기 배율, 바깥 판정 기준점(이 점에서 먼 쪽이 바깥), 양식(TownWall3D.STYLES)
const RINGS := [
	{"name": "outer", "points": OUTER, "closed": true, "gates": OUTER_GATES, "scale": 1.0, "ref": Vector2.ZERO, "style": "fortress"},
	{"name": "inner_west", "points": INNER_WEST, "closed": false, "gates": INNER_WEST_GATES, "scale": 0.9, "ref": Vector2.ZERO, "style": "fortress"},
	{"name": "estate", "points": ESTATE, "closed": true, "gates": ESTATE_GATES, "scale": 1.0, "ref": ESTATE_REF, "style": "garden"},
]
## 무너진 구간: [고리 이름, 변 번호, 변 안 구간 번호]. 전선(서쪽) 외벽이 가장 많이 상했다.
## 외성벽 변 번호: 0 = 북서 사선, 9 = 남서 사선, 10 = 서쪽 정면(서문), 11 = 서북 사선.
const BROKEN := [
	["outer", 0, 1], ["outer", 9, 1], ["outer", 10, 0], ["outer", 11, 2], ["outer", 2, 1],
	["inner_west", 0, 2],
]

## 길 [시작, 끝, 반폭]. 성 안·다리는 자갈 포장, 성 밖은 흙길(GroundTiles3D).
const ROADS := [
	# 서쪽 주 도로: 외성문 → 내성문 → 광장
	[Vector2(-200, 0), Vector2(-64, 0), 1.8], [Vector2(-64, 0), Vector2(-50, 0), 2.0],
	[Vector2(-50, 0), Vector2(1.5, 1), 2.0],
	# 북쪽
	[Vector2(1, -165), Vector2(1, -50), 1.6], [Vector2(1, -50), Vector2(1.5, -14), 1.8],
	[Vector2(1.5, -14), Vector2(1.5, 1), 1.8],
	# 남쪽
	[Vector2(1.5, 1), Vector2(1.5, 14), 1.8], [Vector2(1.5, 14), Vector2(1, 50), 1.8],
	[Vector2(1, 50), Vector2(1, 165), 1.6],
	# 동쪽 왕도: 남쪽 길에서 갈라져 저택 담장 남쪽을 돌아 동문으로
	[Vector2(1.5, 16), Vector2(38, 15.5), 2.0], [Vector2(38, 15.5), Vector2(58, 1), 2.0],
	[Vector2(58, 1), Vector2(200, 1), 1.8],
	# 성 밖 일터로 가는 흙길(MapLayout3D 외곽 링): 채석장, 북서·북동·남서 벌목 숲
	[Vector2(72, 1), Vector2(132, 62), 1.3], [Vector2(-78, 0), Vector2(-112, -86), 1.2],
	[Vector2(84, 1), Vector2(140, -112), 1.2], [Vector2(1, 74), Vector2(-150, 128), 1.2],
	# 저택 진입로: 현관 계단 → 철문 → 왕도
	[Vector2(25, 1.5), Vector2(25, 9), 1.3], [Vector2(25, 9), Vector2(25, 15.5), 1.5],
	# 핵심 건물 앞 갈림길(정면 = +Z)
	[Vector2(-4, -7), Vector2(-2, -1), 1.1],
	[Vector2(8, 13.5), Vector2(1.5, 13), 1.1], [Vector2(-5, 9.5), Vector2(1.5, 9.5), 1.1],
	[Vector2(-13, 11), Vector2(-5, 9.5), 1.1],
	# 군사 구역 골목(막사·묘지 / 훈련장)
	[Vector2(-36, 0.3), Vector2(-36, -30), 1.4], [Vector2(-36, 0.3), Vector2(-36, 24), 1.4],
	# 민간 구역 골목
	[Vector2(14, 15.8), Vector2(44, 27), 1.4], [Vector2(1.5, -20), Vector2(42, -28), 1.4],
	[Vector2(-20, 0.6), Vector2(-20, 34), 1.2], [Vector2(-14, 0.8), Vector2(-14, -34), 1.2],
]
## 광장(중심 xz, 반지름). 가운데 분수대(반지름 3.3)를 두르는 보행 고리를 남긴다.
const PLAZA := Vector3(1.5, 1.0, 7.0)
## 해자: 외성벽 중심선에서 바깥으로 [안쪽, 바깥쪽] 거리. 성문 앞(GATE_BRIDGE 이내)은 다리.
const MOAT := Vector2(4.0, 9.5)
const GATE_BRIDGE := 5.0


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


## 가장 가까운 성벽 중심선까지 거리(모든 고리).
static func wall_distance(p: Vector2) -> float:
	var best := INF
	for ring in RINGS:
		for e in ring_edges(ring):
			best = minf(best, seg_distance(p, e[0], e[1]))
	return best


## 가장 가까운 길/광장 가장자리까지 거리(음수 = 길 위).
static func road_distance(p: Vector2) -> float:
	var best := INF
	for r in ROADS:
		best = minf(best, seg_distance(p, r[0], r[1]) - float(r[2]))
	return minf(best, p.distance_to(Vector2(PLAZA.x, PLAZA.y)) - PLAZA.z)


static func inside_outer(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, PackedVector2Array(OUTER))


static func inside_estate(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, PackedVector2Array(ESTATE))
