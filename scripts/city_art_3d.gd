extends Node3D
class_name CityArt3D

## 두 문의 도시 그림(2027-01-02). tools/city/bake_city.gd가 구운 묶음(assets/production/twin_city)을 꺼내 주고,
## 움직이지 않는 그림(바닥·절벽·마당·나무·소품·연기·가로등)을 세우고, 밤 불빛과 먼 시점용 모델 바꿈을 한곳에서 맡는다.
## 부서지거나 옮기는 것(성벽 구간·문·시설·민가)은 각 주인이 part()로 모델을 받아 자기 아래에 둔다.
## 여기 불빛은 그림일 뿐이다. 어둠 속 사거리 판정에 쓰는 불빛은 night_mark()로 따로 둔다.

const HOME := "res://assets/production/twin_city/"
const L := preload("res://scripts/fortress_layout_3d.gd")
## 화면 세로 크기가 이보다 크면 간단한 모델로 바꾼다.
const FAR_SIZE := 120.0
## 화면 세로 크기가 이 이상이면 화분·통 같은 잔소품을 숨긴다.
const FINE_SIZE := 240.0
const NO_SHADOW := ["Allotments", "Hemp", "YardRails", "Embrasure", "GateYard", "AfterSunset", "TwoYards",
	"keep_Parterre", "RutFlashes", "Fletchings", "Pegs", "MainApron", "PosternApron"]
const LARGE_WARES := ["Linen", "Roost", "Cart", "Rack", "LaneLamp", "Porch"]
const FLAT_WARES := ["Geranium", "Hampers", "WaterTub", "Stocks", "Casks", "Railwood", "Coal", "Bench"]
## 지붕 색 다섯(FortressLayout3D.HOMES의 지붕 번호).
const ROOFS := [Vector3(0.758, 0.812, 0.844), Vector3(0.951, 0.997, 1.057), Vector3(1.121, 1.067, 0.947), Vector3(1.219, 1.174, 1.083), Vector3(0.866, 0.899, 0.777)]
const PAINT := {
	"guild_hunters": {"roofing": Vector3(0.48, 0.626, 0.507)},
	"guild_shadows": {"roofing": Vector3(0.592, 0.592, 0.592), "limewash": Vector3(0.808, 0.757, 0.674)},
	"guild_mages": {"roofing": Vector3(0.448, 0.448, 0.448)},
}
const LIGHT_COLORS := {
	"flame": Color(1.0, 0.758, 0.479), "jade": Color(0.395, 0.866, 0.582), "astral": Color(0.685, 0.491, 0.951), "hearthside": Color(1.0, 0.668, 0.336),
	"court": Color(1.0, 0.722, 0.426), "floor_glow": Color(1.0, 0.857, 0.692), "alley": Color(1.0, 0.731, 0.463), "door": Color(1.0, 0.715, 0.418),
}
const LIGHT_DEFAULT := Color(1.0, 0.685, 0.392)
const LIGHT_WALL := Color(1.0, 0.806, 0.577)
const LIGHTS := &"city_lights_3d"
const SWAPS := &"city_near_far_3d"
const FINE := &"city_fine_3d"
const FLAMES := &"city_flames_3d"

static var _libs := {}
static var _mats := {}
static var _data := {}
static var _far := false
static var _evening := 0.0
var _fine_hidden := false
var _clock: Node
var _wares := []   # [MultiMesh, 번호, 원래 자리, 주인, 주인 기준 자리]


static func mesh(lib: String, item: String) -> Mesh:
	if not _libs.has(lib):
		var table := {}
		var pack := load(HOME + lib + ".res") as MeshLibrary
		for id in pack.get_item_list():
			table[pack.get_item_name(id)] = pack.get_item_mesh(id)
		_libs[lib] = table
	return _libs[lib].get(item)


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(HOME + "city_data.json"))
	return _data


## 공용 재질. kind = surface / ground / verdure / vapour / dark(불 꺼진 건물).
static func material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/city/%s.gdshader" % ("surface" if kind == "dark" else kind))
	m.set_shader_parameter("texture_noise", load(HOME + "grain.png"))
	if kind == "ground":
		m.set_shader_parameter("tracks", load(HOME + "tracks.png"))
		m.set_shader_parameter("estate", load(HOME + "estate.png"))
	elif kind == "verdure":
		m.set_shader_parameter("leaf_cover", load(HOME + "fronds.png"))
	_mats[kind] = m
	return m


## 모델 조각 하나를 parent 아래에 세운다.
static func part(parent: Node, lib: String, item: String, shadow := true, kind := "surface") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = item
	mi.mesh = mesh(lib, item)
	mi.material_override = material(kind)
	if not shadow or item in NO_SHADOW:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## 옛 모델(model)의 외형만 도시 재질로 다시 구운 것으로 바꾼다(builds.res: 성 밖 건물과 부서진 단계).
## 둘째 표면(마력탑의 빛)은 자기 재질을 쓴다. 충돌은 원본으로 먼저 만들어 둔다.
static func dress(model: Node, item: String) -> void:
	var mi := model.find_child("*_Mesh", true, false) as MeshInstance3D
	if mi == null:
		return
	mi.mesh = mesh("builds", item)
	for surface in mi.mesh.get_surface_count():
		mi.set_surface_override_material(surface, material("surface") if surface == 0 else null)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## 시설 한 채(정면 = +Z, 바닥 가운데 = 원점)와 그 불빛.
static func facility(parent: Node3D, kind: String) -> void:
	var items := [kind]
	if kind == "keep":
		mesh("facilities", "")
		items = _libs["facilities"].keys().filter(func(k): return k.begins_with("keep_"))
	for item in items:
		var mi := part(parent, "facilities", item)
		for channel in PAINT.get(kind, {}):
			mi.set_instance_shader_parameter(channel, PAINT[kind][channel])
	for row in data().lights.get(kind, []):
		light(parent, row)


## 민가 한 채(정면 = +Z). size = [가로 배율, 깊이 배율].
static func home(parent: Node3D, model: String, size: Vector2, roof: int) -> MeshInstance3D:
	var basis := Basis(Vector3.UP, -PI / 2.0) * Basis.from_scale(Vector3(size.y, 1.0, size.x))
	var mi := part(parent, "homes", model + ("_far" if _far else "_near"), false)
	mi.name = "Home"
	mi.basis = basis
	mi.set_instance_shader_parameter("roofing", ROOFS[roof % ROOFS.size()])
	mi.set_meta("near", mesh("homes", model + "_near"))
	mi.set_meta("far", mesh("homes", model + "_far"))
	mi.add_to_group(SWAPS)
	var shade := part(parent, "homes", model + "_sun")
	shade.name = "HomeShade"
	shade.basis = basis
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	return mi


static func box(parent: Node, center: Vector3, size: Vector3, xf := Transform3D.IDENTITY) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf * Transform3D(Basis.IDENTITY, center)
	parent.add_child(cs)


## 구운 충돌 상자 [x, z, 반폭 x, 반폭 z]들을 body에 붙인다.
static func boxes(body: Node, key: String, height := 4.0, xf := Transform3D.IDENTITY) -> void:
	for b in data().boxes.get(key, []):
		box(body, Vector3(b[0], height / 2.0, b[1]), Vector3(b[2] * 2.0, height, b[3] * 2.0), xf)


## 그림용 불빛 한 줄 [x, y, z, 거리, 밤 세기, 낮 세기, 종류, 묶음].
static func light(parent: Node, row: Array) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = Vector3(row[0], row[1], row[2])
	l.omni_range = row[3]
	l.omni_attenuation = 1.47
	l.light_specular = 0.36
	l.light_color = LIGHT_COLORS.get(row[6], LIGHT_WALL if row[7] in ["curtain", "postern", "gateway"] else LIGHT_DEFAULT)
	l.set_meta("city_power", Vector2(row[5], row[4]))
	parent.add_child(l)
	l.add_to_group(LIGHTS)
	_shine(l)
	return l


## 어둠 속 사거리 판정에만 쓰는 불빛(그림에는 나타나지 않는다). 켜고 끄기는 부르는 쪽이 맡는다.
static func night_mark(parent: Node, pos: Vector3, radius: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.omni_range = 0.01
	l.light_energy = 0.0
	parent.add_child(l)
	NightLight3D.register(l, radius)
	return l


static func flame(parent: Node, lib: String, item: String) -> MeshInstance3D:
	var mi := part(parent, lib, item, false)
	mi.add_to_group(FLAMES)
	mi.visible = _evening > 0.0
	return mi


static func _shine(l: OmniLight3D) -> void:
	var p: Vector2 = l.get_meta("city_power")
	l.light_energy = lerpf(p.x, p.y, _evening)
	l.visible = l.light_energy > 0.02 and not l.has_meta(SiegeTarget3D.META_DOWN)


func _ready() -> void:
	name = "CityArt3D"
	add_to_group("city_art_3d")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_far = false
	_evening = 0.0
	_clock = get_node_or_null("/root/GameTime")
	_rocks()
	mesh("scene", "")
	for item in _libs["scene"]:
		if item == "AfterSunset":
			flame(self, "scene", item)
		else:
			part(self, "scene", item)
	_floor()
	if DisplayServer.get_name() != "headless":
		part(self, "ground", "ChimneyPlumes", false, "vapour")
		_plant()
	_set_out_wares()
	_sync_evening(true)


## 성벽 안 바닥. 바깥 지면과 성벽 가운데 선(높이 0)에서 맞닿는다.
func _floor() -> void:
	var ring := PackedVector2Array(L.TOWN_WALL)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in Geometry2D.triangulate_polygon(ring):
		st.add_vertex(Vector3(ring[i].x, 0.0, ring[i].y))
	var mi := MeshInstance3D.new()
	mi.name = "Bed"
	mi.mesh = st.commit()
	mi.material_override = material("ground")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## 바위산(그림은 NaturalWorld3D)·절벽·공동 우물: 걸어서 지나갈 수 없다.
func _rocks() -> void:
	var body := StaticBody3D.new()
	body.name = "CityRocks"
	body.collision_layer = CollisionLayers3D.BUILDING
	body.collision_mask = 0
	body.add_to_group("terrain_footprints_3d")
	add_child(body)
	for key in data().boxes:
		if key.begins_with("scene_"):
			boxes(body, key)


func _batch(source: Mesh, rows: Array, kind: String, item: String) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = source
	mm.instance_count = rows.size()
	for i in rows.size():
		mm.set_instance_transform(i, rows[i])
	var node := MultiMeshInstance3D.new()
	node.name = item
	node.multimesh = mm
	node.material_override = material(kind)
	add_child(node)
	return node


func _plant() -> void:
	var scatter: Dictionary = data().scatter
	for tile in scatter:
		for kind in scatter[tile]:
			var rows: Array = scatter[tile][kind].map(func(a): return Transform3D(Basis(Vector3.UP, a[3]) * Basis.from_scale(Vector3(a[5], a[6], a[4])), Vector3(-a[1], a[2], -a[0])))
			rows = rows.filter(func(t): return L.inside_town(Vector2(t.origin.x, t.origin.z)))
			if rows.is_empty():
				continue
			var node := _batch(mesh("plants", kind), rows, "verdure", "Grove_%s_%s" % [kind, tile])
			var sun := mesh("plants", kind + "_sun")
			if sun != null:
				_batch(sun, rows, "verdure", "Canopy_%s_%s" % [kind, tile]).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			if sun != null or kind.begins_with("Sward") or kind.begins_with("Flint") or kind == "Flower":
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var far := mesh("plants", kind + "_far")
			if far != null:
				node.set_meta("near", mesh("plants", kind))
				node.set_meta("far", far)
				node.add_to_group(SWAPS)


func _set_out_wares() -> void:
	var wares: Dictionary = data().wares
	for kind in wares:
		var rows: Array = wares[kind].map(func(p): return Transform3D(Basis(Vector3.UP, p[3]).scaled(Vector3.ONE * float(p[4])), Vector3(-p[1], p[2], -p[0])))
		var node := _batch(mesh("wares", kind), rows, "surface", "Fittings_" + kind)
		if kind in FLAT_WARES:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not kind in LARGE_WARES:
			node.add_to_group(FINE)
		for i in rows.size():
			_wares.append([node.multimesh, i, rows[i], null, Transform3D.IDENTITY])


## 성벽·시설·민가가 다 선 뒤 한 번: 집 앞 소품과 불빛을 그 주인에게 맡긴다(주인을 옮기면 따라가고, 무너지면 꺼진다).
func adopt() -> void:
	var owners := []   # [노드, 역변환, 반폭]
	for node: Node3D in get_tree().get_nodes_in_group("town_buildings_3d") + get_tree().get_nodes_in_group("core_buildings_3d"):
		if node.has_meta("lot"):
			owners.append([node, node.global_transform.affine_inverse(), node.get_meta("lot") / 2.0 + Vector2(2.6, 2.6)])
	for node: Node3D in get_tree().get_nodes_in_group("town_wall_segments_3d"):
		owners.append([node, node.global_transform.affine_inverse(), Vector2(float(node.get_meta("wall_length")) / 2.0, L.WALL_THICK / 2.0 + 1.5)])
	for w in _wares:
		var who := _owner_of(owners, w[2].origin)
		if who != null:
			w[3] = who
			w[4] = who.global_transform.orthonormalized().affine_inverse() * w[2]
	if DisplayServer.get_name() == "headless":
		return
	for row in data().static_lights:
		var at := Vector3(row[0], row[1], row[2])
		var who := _owner_of(owners, at)
		var l := light(who if who != null else self, row)
		if who != null:
			l.position = who.global_transform.affine_inverse() * at


static func _owner_of(owners: Array, at: Vector3) -> Node3D:
	var best: Node3D = null
	var gap := INF
	for o in owners:
		var p: Vector3 = o[1] * at
		var over := maxf(absf(p.x) - o[2].x, absf(p.z) - o[2].y)
		if over < minf(gap, 0.0):
			gap = over
			best = o[0]
	return best


## 건물을 옮기거나 저장을 연 뒤 집 앞 소품을 다시 맞춘다.
func refresh_wares() -> void:
	for w in _wares:
		if w[3] == null:
			continue
		var gone: bool = not is_instance_valid(w[3]) or w[3].is_queued_for_deletion()
		w[0].set_instance_transform(w[1], Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3(0, -50, 0)) if gone else w[3].global_transform.orthonormalized() * w[4])


func _process(_delta: float) -> void:
	_sync_evening()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var far := cam.size > FAR_SIZE
	if far != _far:
		_far = far
		for node in get_tree().get_nodes_in_group(SWAPS):
			var m: Mesh = node.get_meta("far" if far else "near")
			if node is MultiMeshInstance3D:
				node.multimesh.mesh = m
			else:
				node.mesh = m
	var hide_fine := cam.size >= FINE_SIZE
	if hide_fine != _fine_hidden:
		_fine_hidden = hide_fine
		for node in get_tree().get_nodes_in_group(FINE):
			node.visible = not hide_fine


## 해질녘에 불이 켜지고 새벽에 꺼진다(마을 등불과 같은 곡선).
func _sync_evening(force := false) -> void:
	var value := 0.0
	if _clock != null and _clock.get_phase() == _clock.Phase.NIGHT:
		var p: float = _clock.get_phase_progress()
		value = smoothstep(0.0, 0.16, p) * (1.0 - smoothstep(0.88, 1.0, p))
	if not force and absf(value - _evening) < 0.004 and (value == _evening or (value > 0.0 and value < 1.0)):
		return
	_evening = value
	for kind in ["surface", "ground", "verdure", "vapour"]:
		material(kind).set_shader_parameter("night", value)
	for l in get_tree().get_nodes_in_group(LIGHTS):
		_shine(l)
	for f in get_tree().get_nodes_in_group(FLAMES):
		f.visible = value > 0.0 and not f.has_meta(SiegeTarget3D.META_DOWN)
