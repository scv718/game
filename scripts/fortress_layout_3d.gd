extends RefCounted
class_name FortressLayout3D

## 두 문의 도시(2027-01-02) 평면 배치의 단일 소스. 원본 배치: 두 문의 도시 plan3(도시)·plan4(바깥 길·개울).
## 성벽·성문(TownWall3D), 시설·민가(TownFill3D), 도시 그림(CityArt3D), 지면, 진지, 적의 진격로, 미니맵·작전판, 테스트가
## 모두 이 값을 읽는다. 다른 파일에 도시 좌표를 적지 않는다.
##
## 좌표: x = 동쪽(+), z = 남쪽(+), 단위 = world unit. 화면 위 = 서쪽(-x, 적이 오는 쪽), 화면 오른쪽 = 북쪽(-z).
##   - 서쪽 성벽에 문 둘: 정문(화면 왼쪽)과 작은 문(오른쪽). 적은 서쪽 전선 길로 와서 바위산 앞 갈림길에서 나뉜다.
##   - 뒤(동쪽)에 거점인 영주 저택과 뒷문. 뒷문에서 왕도 길·채석장 길로 이어진다.
## 도시 모델(assets/production/twin_city)은 tools/city/bake_city.gd가 이 값과 원본 모델로 굽는다. 성벽 꼭짓점·탑·문·시설
## 자리를 바꾸면 다시 구워야 한다.

## 플레이어가 짓는 시설·방어물의 표시 배율.
const BUILDING_SCALE := 1.5

# ── 성벽·탑·문 ──────────────────────────────────────────────
const TOWN_WALL := [
	Vector2(-32, 124), Vector2(-112, 124), Vector2(-112, 12), Vector2(-127, 4), Vector2(-127, -12), Vector2(-112, -20),
	Vector2(-112, -24), Vector2(-86, -24), Vector2(-86, -74), Vector2(-108, -74), Vector2(-108, -128), Vector2(-24, -128),
	Vector2(8, -151), Vector2(54, -138), Vector2(100, -155), Vector2(138, -134), Vector2(180, -143), Vector2(232, -124),
	Vector2(246, -70), Vector2(243, -8), Vector2(247, 64), Vector2(238, 146), Vector2(204, 153), Vector2(160, 134),
	Vector2(122, 159), Vector2(84, 167), Vector2(46, 153), Vector2(-4, 158),
]
## 탑 [중심, 반폭, 높이]. 무너지지 않고 옮길 수 없다.
const TOWERS := [
	[Vector2(-112, 124), 7.5, 17.0], [Vector2(-108, -128), 7.5, 17.0],
	[Vector2(-32, 124), 6.6, 15.0], [Vector2(-4, 158), 7.5, 17.0], [Vector2(122, 159), 8.3, 28.0], [Vector2(238, 146), 9.0, 20.0],
	[Vector2(247, 64), 6.7, 15.0], [Vector2(246, -70), 7.0, 15.0], [Vector2(232, -124), 8.0, 18.0], [Vector2(100, -155), 8.4, 19.0],
	[Vector2(8, -151), 7.3, 17.0], [Vector2(-24, -128), 6.7, 15.0],
]
## 문: 방향 이름(DefensePosts3D "<이름>_gate"), 중심, 통로 폭, 문루 반폭(성벽 따라), 통로 두께, 문짝 높이, 바깥 방향,
## 문짝 줄이 벽 가운데 줄에서 안쪽으로 들어간 거리(문루가 깊다), 문짝이 도는 쪽(1 = 바깥, -1 = 안), 문짝 안쪽에 남는 통로 길이.
const GATES := {
	"west": {"at": Vector2(-112, 44), "width": 22.5, "half": 25.0, "depth": 2.25, "door": 9.8, "out": Vector2(-1, 0), "door_at": 19.85, "swing": 1.0, "inner": 3.1},
	"small": {"at": Vector2(-86, -46), "width": 13.0, "half": 15.0, "depth": 2.0, "door": 9.1, "out": Vector2(-1, 0), "door_at": 9.5, "swing": 1.0, "inner": 8.4},
	"east": {"at": Vector2(243, -8), "width": 11.0, "half": 17.0, "depth": 2.0, "door": 9.5, "out": Vector2(1, 0), "door_at": -4.35, "swing": -1.0, "inner": 10.8},
}
const TOWN_GATES := [Vector2(-112, 44), Vector2(-86, -46), Vector2(243, -8)]
## 부서지는 성벽 한 구간의 기준 길이.
const WALL_PIECE := 12.0
const WALL_HEIGHT := 10.0
const WALL_THICK := 8.0
const RINGS := [
	{"name": "town_wall", "points": TOWN_WALL, "closed": true, "gates": TOWN_GATES, "scale": BUILDING_SCALE, "style": "fortress"},
]

# ── 적의 진격로 ─────────────────────────────────────────────
## 서쪽에서 온 적이 바위산 앞에서 갈린다. 정문으로 가는 몫(나머지는 작은 문).
const FORK := Vector2(-330, 0)
const MAIN_GATE_SHARE := 0.65
## 갈림길부터 문까지 [문, 점들, 길 폭].
const ENEMY_ROADS := {
	"west": [[Vector2(-330, 0), Vector2(-262, 40), Vector2(-112, 44)], 34.0],
	"small": [[Vector2(-330, 0), Vector2(-282, -70), Vector2(-222, -84), Vector2(-170, -58), Vector2(-86, -46)], 30.0],
}
## 포탈에서 갈림길까지(서쪽), 북쪽에서 온 적이 산자락과 개울 여울(x -170)을 지나 작은 문 길로 들어서는 점들.
const WEST_APPROACH := [Vector2(-850, 18), Vector2(-620, 10), Vector2(-430, -6)]
const NORTH_APPROACH := [Vector2(-18, -283), Vector2(-45, -176.5), Vector2(-61.5, -170.5), Vector2(-138, -187.5), Vector2(-170, -147),
	Vector2(-170, -126.187), Vector2(-170, -102), Vector2(-170, -58)]
## 문 앞에서 줄을 고르는 거리(문루 앞)와, 통로를 지난 뒤 안쪽으로 더 들어가는 거리.
const GATE_STAGING := 25.0
const GATE_BEYOND := 5.0
## 밖에서 지킬 자리(DefensePosts3D가 이름과 함께 쓴다).
const POST_POINTS := {
	"front": Vector2(-178, 44), "front_small": Vector2(-182, -62), "lookout": Vector2(-166, -14), "outer": Vector2(-130, 44),
	"outer_small": Vector2(-104, -46), "camp": Vector2(-76, 2), "square": Vector2(-32, 40), "manor": Vector2(135, -6),
}

## 방향별 집결지 가운데. 성문을 지키는 줄(문 안 7~17) 뒤에서 예비대가 기다린다. 북쪽은 작은 문, 남쪽은 광장이 맡는다.
const RALLY := {"west": Vector2(-48, 44), "north": Vector2(-42, -46), "east": Vector2(222, -8), "south": Vector2(-32, 62)}

# ── 길·광장 ─────────────────────────────────────────────────
## 길 [시작, 끝, 반폭, 포장 여부].
const ROADS := [
	[Vector2(-112, 44), Vector2(-33, 44), 6.0, true], [Vector2(-56, 76), Vector2(-56, -118), 6.0, true],
	[Vector2(-86, -46), Vector2(-56, -46), 4.5, true], [Vector2(-56, -46), Vector2(-4, -50), 4.5, true], [Vector2(-4, -50), Vector2(22, -50), 4.5, true],
	[Vector2(-6, 17), Vector2(-4, -50), 4.0, true],
	[Vector2(-5, -9), Vector2(50, -8), 5.0, true], [Vector2(50, -8), Vector2(105, -8), 5.0, true],
	[Vector2(26, 140), Vector2(26, -8), 2.5, false], [Vector2(62, 140), Vector2(62, -8), 2.5, false],
	[Vector2(22, -50), Vector2(20, -132), 3.0, false], [Vector2(67, -8), Vector2(67, -72), 2.5, false],
	[Vector2(67, -72), Vector2(61, -80), 2.5, false], [Vector2(61, -80), Vector2(61, -134), 2.5, false],
	[Vector2(62, 77), Vector2(118, 77), 2.5, false], [Vector2(67, -73), Vector2(112, -73), 2.5, false],
	[Vector2(105, 60), Vector2(105, -72), 4.5, true],
	[Vector2(105, 60), Vector2(120, 77), 3.5, false], [Vector2(120, 77), Vector2(122, 138), 3.5, false],
	[Vector2(105, -72), Vector2(122, -82), 3.5, false], [Vector2(122, -82), Vector2(122, -132), 3.5, false],
	[Vector2(105, 60), Vector2(214, 60), 3.5, false], [Vector2(214, 60), Vector2(226, -8), 3.5, false],
	[Vector2(105, -72), Vector2(214, -72), 3.5, false], [Vector2(214, -72), Vector2(226, -8), 3.5, false],
	[Vector2(148, 60), Vector2(147, 118), 2.5, false], [Vector2(150, -72), Vector2(150, -124), 2.5, false],
	[Vector2(226, -8), Vector2(243, -8), 4.0, true],
	# 성 밖: 서쪽 전선 길과 두 갈래, 왕도 길, 채석장·벌목장·남쪽 길
	[Vector2(-850, 18), Vector2(-620, 10), 6.0, false], [Vector2(-620, 10), Vector2(-430, -6), 6.0, false], [Vector2(-430, -6), Vector2(-330, 0), 6.0, false],
	[Vector2(-330, 0), Vector2(-262, 40), 8.0, false], [Vector2(-262, 40), Vector2(-112, 44), 8.0, false],
	[Vector2(-330, 0), Vector2(-282, -70), 7.0, false], [Vector2(-282, -70), Vector2(-222, -84), 7.0, false],
	[Vector2(-222, -84), Vector2(-170, -58), 7.0, false], [Vector2(-170, -58), Vector2(-86, -46), 7.0, false],
	[Vector2(243, -8), Vector2(285, 4), 4.5, false], [Vector2(285, 4), Vector2(353, 12), 4.5, false], [Vector2(353, 12), Vector2(466, 2), 4.5, false],
	[Vector2(283, 4), Vector2(300, 70), 3.0, false], [Vector2(300, 70), Vector2(297, 128), 3.0, false],
	[Vector2(297, 145), Vector2(262, 265), 3.0, false], [Vector2(262, 265), Vector2(170, 372), 3.0, false], [Vector2(170, 372), Vector2(66, 482), 3.0, false],
	[Vector2(-150, 60), Vector2(-185, 130), 3.0, false], [Vector2(-185, 130), Vector2(-180, 185), 3.0, false],
]
## 장터 광장(중심 x, 중심 z, 반지름). 가운데에 공동 우물이 있다.
const PLAZA := Vector3(-16.0, 40.0, 15.0)
## 마을 공터(중심 x, 중심 z, 반지름): 지면 톤과 마을 나무에 쓴다.
const VILLAGE := Vector3(67.0, 4.0, 190.0)
## 성 앞 들판: 흙이 드러난 땅.
const MILITARY := Rect2(-201.0, -110.0, 80.0, 200.0)
const CORRUPT_WEST_X := -247.2
const CORRUPT_NORTH_Z := -280.8

# ── 지형 ────────────────────────────────────────────────────
## 지나갈 수 없는 바위: 두 갈래 길 사이의 바위산과 남쪽 성벽 밑 바위 둘.
const ROCKS := [
	[Vector2(-262, 7), Vector2(-268, -20), Vector2(-236, -36), Vector2(-196, -38), Vector2(-160, -30), Vector2(-152, -14), Vector2(-166, 2), Vector2(-210, 9)],
	[Vector2(40, 164), Vector2(70, 176), Vector2(96, 182), Vector2(84, 198), Vector2(52, 192), Vector2(36, 178)],
	[Vector2(110, 150), Vector2(136, 148), Vector2(164, 150), Vector2(172, 172), Vector2(150, 192), Vector2(118, 190), Vector2(104, 172)],
]

## 밭·산맥은 없다(지면 셰이더와 나무 심기가 빈 목록을 읽는다).
const FIELDS := []
const MOUNTAINS := []

# ── 건물 ────────────────────────────────────────────────────
## 시설: 종류(핵심 건물 이름 또는 svc_*) → [모델 조각 이름, 중심, 정면 각도(Y 라디안, 0 = +z), 부지 크기(정면 가로 x 깊이)].
## 훈련장 부지 안 병영 셋과 길드 넷은 이름표만 있는 건물이다(기능은 나중에 정한다).
const FACILITIES := {
	"keep": ["Manor", Vector2(157, -6), -PI / 2, Vector2(110, 84)],
	"tavern": ["LongEavesTavern", Vector2(-20, -6), PI / 2, Vector2(18, 13)],
	"inn": ["ThreeStoreyLodge", Vector2(14, 24.5), PI / 2, Vector2(18, 13)],
	"grocery": ["DryGoods", Vector2(14, 70), PI / 2, Vector2(15, 12)],
	"equipment": ["Armoury", Vector2(-41, 9), 0.0, Vector2(12, 15)],
	"svc_smithy": ["OpenFoundry", Vector2(-34, 73), PI, Vector2(12.6, 17.4)],
	"svc_engineer": ["Builders", Vector2(-32, 103), PI / 2, Vector2(24, 19)],
	"svc_runesmith": ["InscribedStone", Vector2(-8, 122), PI / 2, Vector2(13.2, 13.5)],
	"svc_trading": ["CanvasMarket", Vector2(-10, 78), PI, Vector2(15.9, 20.4)],
	"svc_kitchen": ["Cookhouse", Vector2(-41, -23), PI, Vector2(12.6, 17.7)],
	"svc_alchemy": ["GlassGuild", Vector2(-20, -36.5), PI, Vector2(12.3, 12.9)],
	"svc_infirmary": ["Hospice", Vector2(12, -28), PI / 2, Vector2(14.7, 12.8)],
	"svc_warehouse": ["WinchBarn", Vector2(-40, -87), 0.0, Vector2(12.8, 15)],
	"svc_expedition": ["CaravanPost", Vector2(-24, -72), 0.0, Vector2(12.9, 15.3)],
	"svc_bathhouse": ["Baths", Vector2(39, -92), -PI / 2, Vector2(34, 26)],
	"svc_training": ["DrillRange", Vector2(-62, 98), PI / 2, Vector2(27, 19.5)],
	"svc_memorial": ["MemoryGarden", Vector2(193, -98), 0.0, Vector2(44, 40)],
	"barracks_1": ["GarrisonStone", Vector2(-92, 84), PI / 2, Vector2(12, 10)],
	"barracks_2": ["GarrisonGallery", Vector2(-92, 104), PI / 2, Vector2(12, 10)],
	"barracks_3": ["GarrisonYard", Vector2(-68, 67), 0.0, Vector2(10, 12)],
	"guild_fighters": ["Fighters", Vector2(-83, -101), PI / 2, Vector2(39, 33)],
	"guild_mages": ["Astrolabe", Vector2(91, 112), PI / 2, Vector2(46, 42)],
	"guild_hunters": ["Hunters", Vector2(91, -105), PI / 2, Vector2(48, 41)],
	"guild_shadows": ["Veiled", Vector2(190, 93), PI, Vector2(42, 50)],
}
## 민가: [모델, x, z, 각도(라디안, 0 = 정면 +x), 가로 배율, 깊이 배율, 지붕 색, 가로(z), 깊이(x)].
const HOMES := [
	["Croft1", 13.80, 133.98, 0.0236, 1.0450, 1.0340, 2, 11.22, 9.08],
	["Jetty2", 14.29, 117.82, 0.0562, 1.0450, 1.0193, 2, 12.93, 9.50],
	["HoistHouse4", 13.59, 101.44, -0.0458, 1.0189, 1.0340, 3, 12.16, 9.48],
	["Weavers0", 37.89, 133.87, 3.1664, 0.9652, 1.0029, 1, 13.50, 9.50],
	["Croft1", 38.06, 118.56, 3.1898, 1.0450, 1.0340, 0, 11.22, 9.08],
	["Longhouse0", 37.23, 101.78, 3.1851, 0.9221, 1.0340, 2, 13.50, 8.93],
	["HoistHouse0", 37.74, 85.74, 3.1251, 1.0450, 1.0340, 0, 12.47, 9.48],
	["Croft2", 36.79, 64.75, 3.1779, 1.0450, 1.0340, 4, 11.22, 9.08],
	["Weavers1", 37.10, 50.30, 3.1685, 0.9652, 1.0029, 3, 13.50, 9.50],
	["Longhouse2", 37.70, 33.60, 3.1335, 0.9221, 1.0340, 1, 13.50, 8.93],
	["Weavers0", 37.37, 13.96, 3.1539, 0.9652, 1.0029, 2, 13.50, 9.50],
	["Croft2", 51.31, 133.42, -0.0217, 1.0450, 1.0340, 0, 11.22, 9.08],
	["Weavers0", 50.87, 102.54, 0.0078, 0.9652, 1.0029, 1, 13.50, 9.50],
	["Croft1", 51.50, 86.00, 0.0000, 1.0450, 1.0340, 4, 11.22, 9.08],
	["HoistHouse0", 50.54, 65.24, -0.0076, 1.0450, 1.0340, 2, 12.47, 9.48],
	["Rubble4", 51.62, 50.06, 0.0303, 1.0112, 1.0337, 0, 13.50, 9.50],
	["Croft2", 51.73, 33.67, 0.0569, 1.0450, 0.9823, 0, 11.22, 8.63],
	["HoistHouse0", 50.89, 14.02, 0.0022, 1.0450, 1.0340, 2, 12.47, 9.48],
	["Croft1", 73.50, 60.57, 3.0839, 1.0450, 1.0340, 2, 11.22, 9.08],
	["Weavers0", 72.84, 44.42, 3.1340, 0.9652, 1.0029, 3, 13.50, 9.50],
	["Croft2", 72.84, 10.24, 3.1928, 1.0450, 1.0340, 0, 11.22, 9.08],
	["HoistHouse0", 91.60, 60.22, 0.0603, 1.0450, 1.0340, 2, 12.47, 9.48],
	["Jetty2", 91.57, 44.37, -0.0534, 1.0450, 1.0193, 3, 12.93, 9.50],
	["Weavers1", 91.88, 27.68, 0.0496, 0.9652, 1.0029, 1, 13.50, 9.50],
	["HoistHouse4", 92.00, 10.00, 0.0000, 1.0450, 1.0340, 0, 12.47, 9.48],
	["HoistHouse0", 40.92, -27.46, -1.5120, 1.0450, 1.0340, 2, 12.47, 9.48],
	["Croft2", 41.97, -43.55, 3.1265, 1.0450, 1.0340, 0, 11.22, 9.08],
	["Weavers1", 55.90, -28.30, -0.0439, 0.9652, 1.0029, 4, 13.50, 9.50],
	["HoistHouse0", 56.00, -44.00, 0.0000, 1.0450, 1.0340, 3, 12.47, 9.48],
	["HoistHouse0", 78.14, -28.06, 3.1683, 1.0450, 1.0340, 1, 12.47, 9.48],
	["Croft2", 78.33, -43.98, 3.1999, 1.0450, 1.0340, 0, 11.22, 9.08],
	["Weavers1", 78.07, -60.26, 3.1100, 0.9652, 1.0029, 2, 13.50, 9.50],
	["Rubble4", 92.48, -31.00, -0.0287, 1.0112, 1.0337, 1, 13.50, 9.50],
	["HoistHouse0", 92.00, -47.00, 0.0000, 1.0450, 1.0340, 2, 12.47, 9.48],
	["Croft1", 92.01, -62.56, 1.5679, 1.0450, 1.0340, 2, 11.22, 9.08],
	["Weavers0", -4.37, -95.97, 0.0452, 0.9652, 1.0029, 0, 13.50, 9.50],
	["Longhouse2", -4.34, -114.03, -0.0576, 0.9221, 1.0340, 4, 13.50, 8.93],
	["Weavers0", 12.10, 8.03, -0.0161, 0.9652, 1.0029, 2, 13.50, 9.50],
	["Rubble1", 0.26, -61.11, -1.4940, 0.9910, 0.8962, 0, 13.23, 8.24],
	["Longhouse0", 26.25, -39.25, 1.5708, 0.9037, 0.8965, 3, 13.23, 7.75],
	["Longhouse0", 17.25, 87.25, 0.0000, 0.9037, 0.8965, 2, 13.23, 7.75],
	["Longhouse2", 17.25, 42.00, 0.0000, 0.9037, 0.8965, 0, 13.23, 7.75],
	["Rubble0", 70.75, 28.75, 3.1416, 0.9910, 0.8962, 0, 13.23, 8.24],
	["Rubble1", 53.25, 118.75, 0.0000, 0.9910, 0.8962, 1, 13.23, 8.24],
	["Jetty0", 31.06, -57.97, -3.1172, 0.8705, 0.7482, 2, 10.77, 6.97],
	["Jetty0", 29.61, -117.56, -3.1172, 1.0241, 0.8837, 3, 12.67, 8.24],
	["Row4", 11.46, -82.25, 0.0244, 1.0220, 0.9823, 1, 27.00, 9.77],
	["Rubble0", 11.40, -105.11, 0.0244, 0.9910, 0.8962, 4, 13.23, 8.24],
	["Jetty0", 11.01, -121.20, 0.0244, 1.0241, 0.8837, 2, 12.67, 8.24],
	["Ell2", 55.50, -61.00, 0.0000, 1.0366, 1.0340, 1, 17.00, 14.85],
	["Jetty0", 52.25, -117.75, 0.0000, 1.0241, 0.8837, 0, 12.67, 8.24],
	["Jetty0", 128.36, 71.73, -2.4186, 0.9144, 0.7818, 2, 11.31, 7.29],
	["Jetty0", 112.43, 143.53, 0.0328, 0.9509, 0.8195, 1, 11.76, 7.64],
	["Longhouse2", 130.15, 88.92, -3.1088, 0.9037, 0.8965, 2, 13.23, 7.75],
	["Ell0", 133.48, 106.67, -3.1088, 1.0366, 1.0340, 0, 17.00, 14.85],
	["Rubble4", 131.32, 124.60, -3.1088, 0.9910, 0.8962, 0, 13.23, 8.24],
	["Row1", 132.25, -96.50, 3.1416, 1.0220, 0.9823, 4, 27.00, 9.77],
	["Rubble0", 131.75, -119.35, 3.1416, 0.9910, 0.8962, 2, 13.23, 8.24],
	["Jetty0", 157.75, 69.75, 1.5708, 1.0241, 0.8837, 2, 12.67, 8.24],
	["Rubble0", 218.85, 69.75, 1.5708, 0.9910, 0.8962, 0, 13.23, 8.24],
	["Row1", 226.61, 47.50, 2.9669, 1.0220, 0.9823, 2, 27.00, 9.77],
	["Longhouse0", 230.09, 24.91, 2.9669, 0.9037, 0.8965, 2, 13.23, 7.75],
	["Ell0", 161.00, -84.50, -1.5708, 0.8863, 0.9502, 3, 14.53, 13.65],
	["Longhouse2", 225.01, -66.18, -2.9562, 0.9037, 0.8965, 0, 13.23, 7.75],
	["Jetty0", 227.98, -50.36, -2.9562, 1.0241, 0.8837, 0, 12.67, 8.24],
	["Longhouse0", 230.95, -34.53, -2.9562, 0.9037, 0.8965, 2, 13.23, 7.75],
	["Rubble0", 156.36, 82.90, 3.1244, 0.9566, 0.8787, 0, 12.77, 8.07],
	["Longhouse0", 156.08, 99.00, 3.1244, 0.9037, 0.8965, 2, 13.23, 7.75],
	["Ell4", 158.52, 116.89, 3.1244, 1.0366, 1.0340, 3, 17.00, 14.85],
	["Ell0", 161.50, -102.50, 3.1416, 1.0366, 1.0340, 2, 17.00, 14.85],
	["Rubble1", 158.75, -120.35, 3.1416, 0.9910, 0.8962, 4, 13.23, 8.24],
]
## 일꾼 자리를 주는 새 게임 민가(HOMES 번호). 나머지는 풍경이라 일꾼 자리를 세지 않는다.
const WORKER_HOMES := [41, 37, 9, 8, 40, 7]


## 예전 배치(2026-11-29 이전) 좌표 → 마을을 2배로 넓힌 뒤의 좌표. 성 밖 먼 곳(숲·채석장)의 자리 계산에만 남아 있다.
const SPREAD_INNER := 12.0
const SPREAD_TOWN := 110.0
const SPREAD_K := (SPREAD_TOWN * 1.41421356 - SPREAD_INNER) / (SPREAD_TOWN - SPREAD_INNER)
const SPREAD_D := SPREAD_TOWN * 1.41421356 - SPREAD_TOWN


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


## 지금 장면에 선 성벽의 고리(성벽이 없는 시험 장면은 상수).
static func rings_for(context: Node) -> Array:
	if is_instance_valid(context) and context.is_inside_tree():
		var wall := context.get_tree().get_first_node_in_group("town_perimeter_3d")
		if wall:
			return wall.rings
	return RINGS


static func inside_defenses(context: Node, p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, PackedVector2Array(rings_for(context)[0].points))


## 문 자리(중심)로 찾은 문 이름. 없으면 "".
static func gate_at(p: Vector2) -> String:
	for g in GATES:
		if (GATES[g].at as Vector2).distance_to(p) < 1.0:
			return g
	return ""


## 적의 길목: 방향(west·north)과 문 이름 → 바깥에서 문 안쪽까지 점들. 다른 방향은 [].
static func enemy_route(dir: String, gate: String) -> Array[Vector3]:
	var pts := []
	match dir:
		"west":
			pts = WEST_APPROACH + (ENEMY_ROADS[gate][0] as Array).slice(0, -1)
		"north":
			gate = "small"
			pts = NORTH_APPROACH.duplicate()
	var out: Array[Vector3] = []
	if pts.is_empty():
		return out
	var d: Dictionary = GATES[gate]
	pts.append(d.at + d.out * GATE_STAGING)
	pts.append(d.at - d.out * (float(d.door_at) + float(d.inner) + GATE_BEYOND))
	for p in pts:
		out.append(Vector3(p.x, 0.0, p.y))
	return out


static func gate_half_open(p: Vector2) -> float:
	var g := gate_at(p)
	return float(GATES[g].width) / 2.0 if g != "" else 4.5


## 문짝 줄의 가운데를 원점으로 한 문의 자리. 문 모델·충돌·통로가 모두 이 기준이다.
static func gate_frame(g: String) -> Transform3D:
	var d: Dictionary = GATES[g]
	var p: Vector2 = d.at - d.out * float(d.door_at)
	return Transform3D(facing_basis(d.out), Vector3(p.x, 0.0, p.y))


## 벽·문 모델의 방향: 로컬 -Z = 바깥, +X = 벽을 따라. out = 바깥쪽 xz.
static func facing_basis(out: Vector2) -> Basis:
	var inward := Vector3(-out.x, 0.0, -out.y).normalized()
	return Basis(Vector3.UP.cross(inward), Vector3.UP, inward)


## 둘레 성벽을 부서지는 구간으로 나눈 목록. 탑과 문루 자리는 비운다.
## [{edge, a, b(구간 양 끝, 벽 로컬 +X 순), center, length, basis}]. 모델 굽기와 TownWall3D가 같은 목록을 쓴다.
static func wall_pieces() -> Array:
	var out := []
	var edges := ring_edges(RINGS[0])
	for ei in edges.size():
		var a: Vector2 = edges[ei][0]
		var b: Vector2 = edges[ei][1]
		var length := a.distance_to(b)
		var dir := (b - a) / length
		var cuts := []
		for t in TOWERS:
			for end in [[a, 0.0], [b, length]]:
				if (t[0] as Vector2).distance_to(end[0]) < 0.1:
					cuts.append([float(end[1]) - float(t[1]) * 0.85, float(end[1]) + float(t[1]) * 0.85])
		for g in GATES:
			if seg_distance(GATES[g].at, a, b) < 1.0:
				var tg: float = (GATES[g].at - a).dot(dir)
				cuts.append([tg - float(GATES[g].half), tg + float(GATES[g].half)])
		cuts.sort_custom(func(x, y): return x[0] < y[0])
		var runs := []
		var cursor := 0.0
		for c in cuts:
			runs.append([cursor, c[0]])
			cursor = maxf(cursor, c[1])
		runs.append([cursor, length])
		var side := Vector2(-dir.y, dir.x)
		if inside_town((a + b) / 2.0 + side):
			side = -side
		var basis := facing_basis(side)
		for r in runs:
			var run: float = r[1] - r[0]
			if run < 2.0:
				continue
			var n := maxi(1, roundi(run / WALL_PIECE))
			for i in n:
				var p0 := a + dir * (float(r[0]) + run * i / n)
				var p1 := a + dir * (float(r[0]) + run * (i + 1) / n)
				var mid := (p0 + p1) / 2.0
				out.append({"edge": ei, "a": p0, "b": p1, "center": Vector3(mid.x, 0.0, mid.y), "length": run / n, "basis": basis})
	return out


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


## 가장 가까운 성벽 중심선까지 거리.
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


## 북쪽 개울의 물 안인지. 물길은 바깥 지형(riverbank_3d.gd)의 것이다. 모델 굽기 도구가 이 파일만 떼어 쓰므로 load로 읽는다.
static func in_stream(p: Vector2, margin := 0.0) -> bool:
	return load("res://scripts/riverbank_3d.gd").in_creek(p, margin)


## 지도에 그릴 개울 가운데 줄(4m 간격).
static func stream_line() -> PackedVector2Array:
	var points: PackedVector3Array = load("res://scripts/riverbank_3d.gd").stream
	var out := PackedVector2Array()
	for i in range(0, points.size(), 8):
		out.append(Vector2(points[i].x, points[i].y))
	return out


static func in_field(_p: Vector2, _margin := 0.0) -> bool:
	return false


## 바위산·성벽 밑 바위 안인지. 배치 회피용.
static func in_mountain(p: Vector2, margin := 0.0) -> bool:
	for rock in ROCKS:
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array(rock)):
			return true
		if margin > 0.0:
			for i in rock.size():
				if seg_distance(p, rock[i], rock[(i + 1) % rock.size()]) < margin:
					return true
	return false


static func inside_town(p: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(p, PackedVector2Array(TOWN_WALL))
