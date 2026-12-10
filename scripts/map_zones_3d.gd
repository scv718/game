extends Node3D

## 맵 구역 꾸미기(2026-11-08 사용자 템플릿 "맵 배치"를 따라). NaturalWorld3D가 마지막에 붙인다.
## 템플릿 구역 → 이 맵 좌표(월드 유닛, 북 = -Z):
##   북쪽 산맥·북부 균열(북쪽 출현 지점 -18,-920) / 북부 전장(북문 앞 평원)
##   동쪽 왕도(동문 → 강 돌다리 → 동쪽 끝 '왕국' 이정표, 푸른 왕실 깃발)
##   북동 고대 던전 입구(501,-614) / 남동 석재 지대(채석장 284,142 둘레 바위 노두)
##   남쪽 생산 지대(밭 둘레 약초밭·건초·물자 더미) / 남쪽 야생지(남쪽 출현 지점 95,680 둘레 메마른 땅)
##   들판 곳곳: 꽃밭·그루터기(빈 평원이 단조롭지 않게)
## 그림은 PixelLab(OpenCode 경유)으로 뽑은 위에서 본 도트(assets/production/map_zones, corruption)이고,
## 땅에 눕힌 평면으로 깐다(빌보드로 세우면 거의 수직 카메라에서 막대처럼 납작해진다).
## 그림 파일이 없으면 그 소품만 건너뛴다. 길·성벽·밭·물길 위에는 놓지 않는다.

const ZONE_DIR := "res://assets/production/map_zones/"
const CORRUPT_DIR := "res://assets/production/corruption/"
const DUNGEON_RUINS := preload("res://assets/production/map_zones/dungeon_old_ruins.glb")
const DUNGEON_CENTER := Vector2(501, -614)
const DUNGEON_TRAIL := [
	Vector2(382, 9.9), Vector2(398, 8.4), Vector2(397, -36), Vector2(351, -105),
	Vector2(306, -178), Vector2(283, -239), Vector2(292, -310),
	Vector2(325, -385), Vector2(363, -457), Vector2(393, -526),
	Vector2(421, -562), Vector2(480, -576), Vector2(501, -608),
]
const SOUTH_TRAIL := [
	Vector2(0.5, 300), Vector2(10, 364), Vector2(32, 422),
	Vector2(66, 482), Vector2(58, 540), Vector2(87, 609),
	Vector2(102, 684), Vector2(112, 711),
]
const TRAIL_SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D dirt : source_color, filter_nearest, repeat_enable;
uniform float opacity = 0.9;
uniform float fade_in = 0.03;
uniform float fade_out = 0.03;
varying vec2 ground;
void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec3 soil = texture(dirt, ground / 28.0).rgb;
	float grain = texture(dirt, ground / 15.5).r;
	float side = abs(UV.x * 2.0 - 1.0);
	float edge = 1.0 - smoothstep(0.48, 0.98, side + (grain - 0.38) * 0.65);
	float ends = smoothstep(0.0, fade_in, UV.y) * (1.0 - smoothstep(1.0 - fade_out, 1.0, UV.y));
	vec2 cell = floor(ground * 3.5);
	float stipple = fract(sin(dot(cell, vec2(41.37, 93.53))) * 43758.54);
	if (edge * ends * opacity < stipple) discard;
	ALBEDO = vec3(0.22, 0.145, 0.088) * mix(0.75, 1.23, smoothstep(0.02, 0.16, soil.r));
	ROUGHNESS = 1.0;
}
"""
## 도트 밀도: 나무(128px ≈ 12~20유닛)와 맞춘다.
const PX_PER_UNIT := 7.0
const SEED := 551208

var world: Node3D
var rng := RandomNumberGenerator.new()
var placed := 0
static var _materials := {}


func _ready() -> void:
	name = "MapZones3D"
	rng.seed = SEED
	_royal_road()
	_trail("SouthernWoodlandTrail", SOUTH_TRAIL, 7.2, 0.92, 0.16)
	_dungeon_ruins()
	_stone_zone()
	_production_belt()


# ── 공통 ─────────────────────────────────────────────────

static func texture(dir: String, id: String) -> Texture2D:
	var path := dir + id + ".png"
	return load(path) if ResourceLoader.exists(path, "Texture2D") else null


static func flat_material(tex: Texture2D) -> StandardMaterial3D:
	if _materials.has(tex):
		return _materials[tex]
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_materials[tex] = m
	return m


## 땅에 눕혀 까는 그림(위에서 본 바닥 그림). 나머지(나무·덤불·수정·바위·깃발·표지판 등 3/4 시점 그림)는
## 나무 도트와 같이 카메라를 보고 서는 빌보드로 세운다.
const FLAT := ["corrupt_fissure", "north_rift", "herb_bed", "wooden_bridge", "flowers"]
static var _stand_materials := {}


static func stand_material(tex: Texture2D) -> StandardMaterial3D:
	if _stand_materials.has(tex):
		return _stand_materials[tex]
	var m := flat_material(tex).duplicate() as StandardMaterial3D
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	_stand_materials[tex] = m
	return m


## 도트 한 장. scale 1 = 원본 픽셀 크기 그대로(PX_PER_UNIT). FLAT이면 높이 h에 눕히고, 아니면 세운다.
static func lay(parent: Node3D, dir: String, id: String, pos: Vector3, scale := 1.0, yaw := 0.0, h := 0.06) -> MeshInstance3D:
	var tex := texture(dir, id)
	if tex == null:
		return null
	var flat := id in FLAT
	var quad := QuadMesh.new()
	quad.size = Vector2(tex.get_width(), tex.get_height()) / PX_PER_UNIT * scale
	quad.material = flat_material(tex) if flat else stand_material(tex)
	if not flat:
		quad.center_offset = Vector3(0.0, quad.size.y * 0.45, 0.0)
	var node := MeshInstance3D.new()
	node.name = id.to_pascal_case()
	node.mesh = quad
	node.position = Vector3(pos.x, h if flat else 0.0, pos.z)
	node.rotation = Vector3(-PI / 2.0, yaw, 0.0) if flat else Vector3.ZERO
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _lay(id: String, pos: Vector3, scale := 1.0, yaw := 0.0, h := 0.06, dir := ZONE_DIR) -> MeshInstance3D:
	var n := lay(self, dir, id, pos, scale, yaw, h)
	if n != null:
		placed += 1
	return n


## 길·성벽·밭·물길·마을 안을 피한 빈 땅인지.
func free_ground(p: Vector2, margin := 6.0) -> bool:
	if FortressLayout3D.inside_town(p) or FortressLayout3D.in_field(p, margin):
		return false
	if FortressLayout3D.road_distance(p) < margin or FortressLayout3D.in_stream(p, margin):
		return false
	if FortressLayout3D.wall_distance(p) < margin + 6.0:
		return false
	var rx: float = world.river_x(p.y) if world != null else 336.0
	var rw: float = world.river_width(p.y) if world != null else 26.0
	if absf(p.x - rx) < rw * 0.5 + margin:
		return false
	return true


func _scatter(ids: Array, center: Vector2, radius: Vector2, count: int, scale_range := Vector2(0.9, 1.2), margin := 6.0, dir := ZONE_DIR) -> int:
	var n := 0
	for i in count * 3:
		if n >= count:
			break
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf())
		var p := center + Vector2(cos(a) * radius.x, sin(a) * radius.y) * r
		if not free_ground(p, margin):
			continue
		if _lay(ids[rng.randi() % ids.size()], Vector3(p.x, 0, p.y), rng.randf_range(scale_range.x, scale_range.y),
				rng.randf_range(-0.35, 0.35), 0.05 + rng.randf() * 0.04, dir) != null:
			n += 1
	return n


func _block(pos: Vector3, size: Vector3, label: String) -> void:
	if world != null and world.has_method("_block"):
		world._block(pos, size, label)


func _rock(key: String, pos: Vector3, height: float) -> Node3D:
	return world._model(key, pos, height) if world != null and world.has_method("_model") else null


# ── 동쪽 왕도 ─────────────────────────────────────────────

func _royal_road() -> void:
	# 동문 밖 길(FortressLayout 동서 큰길: (100.8,0)→(172,21)→(420,2)) 양옆에 왕실 깃발과 이정석.
	var pts := [Vector2(155.6, 6.0), Vector2(217.6, 25.2), Vector2(465.6, 2.0)]  # 2026-11-29 마을 넓이 2배로 옮김
	var d := 0.0
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x)
		var length := a.distance_to(b)
		var t := 20.0 - fmod(d, 40.0)
		while t < length:
			var p := a + dir * t
			for s in [-1.0, 1.0]:
				var q: Vector2 = p + side * s * 7.5
				# 2026-11-22 사용자: 왕도 양옆 파란 깃발은 지움(이정석·다리·이정표는 둔다).
				pass
			t += 40.0
		d += length
	for x in [200.0, 300.0, 400.0]:
		var stone := Vector2(x, 30.0 - x * 0.06)
		# 2026-12-11 사용자: x 200 이정석이 개울 한가운데(다리 옆 물 위)에 서 있었다 → 물·둑 위면 건너뛴다.
		if FortressLayout3D.in_stream(stone, 2.0) or absf(stone.x - world.river_x(stone.y)) < world.river_width(stone.y) * 0.5 + 3.0:
			continue
		_lay("milestone", Vector3(stone.x, 0, stone.y), 1.0)
	# 왕도 끝 이정표(동쪽 = 왕국·수도)
	_lay("signpost", Vector3(475.6, 0, -10), 1.6, 0.0, 0.1)
	# 강 건너는 자리(여울): 왕도(217.8,25.2)→(465.6,2.1)가 강을 건너는 z(ROYAL_BRIDGE_Z)에 판자 나무다리를 동서로 놓는다.
	# 2026-12-11: 늘인 판자 그림(wooden_bridge) 대신 3D 다리(Blender D:/game-art/bridge_river_20261211/build_bridge.py).
	# 시각 전용: 걷기는 NaturalWorld3D가 다리 폭만큼 열어 둔 여울이 맡는다.
	var bridge_z: float = world.ROYAL_BRIDGE_Z
	var bridge_scene := load("res://assets/production/lowpoly_valley/river_bridge.glb") as PackedScene
	if bridge_scene == null:
		push_warning("MapZones3D: river_bridge.glb not imported, royal road bridge skipped")
		return
	var bridge := bridge_scene.instantiate() as Node3D
	bridge.name = "RiverBridge"
	bridge.position = Vector3(world.river_x(bridge_z), 0.0, bridge_z)
	bridge.scale = Vector3.ONE * (world.river_width(bridge_z) + 10.0) / 30.0
	add_child(bridge)
	BuildingDressing3D._toon_no_shadow(bridge)


# ── 북동 고대 던전 ────────────────────────────────────────

func _dungeon_ruins() -> void:
	var c := Vector3(DUNGEON_CENTER.x, 0, DUNGEON_CENTER.y)
	var ruins := DUNGEON_RUINS.instantiate() as Node3D
	ruins.name = "DungeonEntrance"
	ruins.position = c
	add_child(ruins)
	BuildingDressing3D._toon_no_shadow(ruins)
	placed += 1
	_trail("DungeonApproachTrail", DUNGEON_TRAIL, 7.5, 0.95, 0.02)
	_ruins_foothill()

	var entrance := ServiceInteractable3D.new()
	entrance.name = "DungeonEntranceInteract"
	entrance.prompt = "북동쪽 폐허 · 원정 준비"
	entrance.service_type = "svc_expedition"
	entrance.collision_layer = CollisionLayers3D.INTERACTABLE
	entrance.collision_mask = 0
	entrance.position = c + Vector3(0, 8, 0)
	var shape := BoxShape3D.new()
	shape.size = Vector3(22, 16, 22)
	var volume := CollisionShape3D.new()
	volume.shape = shape
	entrance.add_child(volume)
	add_child(entrance)


static func trail_distance(point: Vector2, points: Array) -> float:
	var distance := INF
	for i in range(1, points.size()):
		var nearest := Geometry2D.get_closest_point_to_segment(point, points[i - 1], points[i])
		distance = minf(distance, point.distance_squared_to(nearest))
	return sqrt(distance)


func _trail(label: String, points: Array, width: float, opacity: float, fade_out: float) -> void:
	var curve := Curve3D.new()
	curve.bake_interval = 4.0
	for i in points.size():
		var here: Vector2 = points[i]
		var before: Vector2 = points[maxi(0, i - 1)]
		var after: Vector2 = points[mini(i + 1, points.size() - 1)]
		var tangent := (after - before) * 0.16
		var handle := Vector3(tangent.x, 0.0, tangent.y)
		curve.add_point(Vector3(here.x, 0.12, here.y), -handle, handle)
	var length := curve.get_baked_length()
	var steps := ceili(length / 4.0)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(steps + 1):
		var t := float(i) / steps
		var offset := t * length
		var center := curve.sample_baked(offset)
		var direction := curve.sample_baked(minf(length, offset + 2.0)) - curve.sample_baked(maxf(0.0, offset - 2.0))
		var side := Vector3(-direction.z, 0.0, direction.x).normalized()
		var radius := width * (0.96 + 0.12 * sin(offset * 0.033) + 0.07 * sin(offset * 0.105))
		for edge in [1.0, -1.0]:
			surface.set_normal(Vector3.UP)
			surface.set_uv(Vector2(edge * 0.5 + 0.5, t))
			surface.add_vertex(center + side * radius * edge)
	var shader := Shader.new()
	shader.code = TRAIL_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("dirt", preload("res://assets/production/ground/dirt_track.png"))
	material.set_shader_parameter("opacity", opacity)
	material.set_shader_parameter("fade_out", fade_out)
	var trail := MeshInstance3D.new()
	trail.name = label
	trail.mesh = surface.commit()
	trail.material_override = material
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)


func _ruins_foothill() -> void:
	# A low, irregular outcrop wraps the masonry behind the open south-facing steps.
	var material := world.terrain_material.duplicate() as ShaderMaterial
	material.set_shader_parameter("ridge_mode", 3)
	var source := PlaneMesh.new()
	source.size = Vector2(126, 86)
	source.subdivide_width = 42
	source.subdivide_depth = 30
	var arrays := source.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = SEED + 3
	noise.frequency = 0.107
	for i in vertices.size():
		var v := vertices[i]
		var left := 1.0 - (Vector2(v.x + 18, v.z + 5) / Vector2(45, 30)).length()
		var right := 1.0 - (Vector2(v.x - 26, v.z - 1) / Vector2(31, 21)).length()
		var height := maxf(left * 17.0, right * 11.0)
		height += noise.get_noise_2d(v.x, v.z) * 4.0
		v.y = maxf(0.0, height - 1.5)
		# Keep the arch recess and the approach visibly open.
		if absf(v.x) < 12.0:
			v.y *= 1.0 - smoothstep(-2.0, 14.0, v.z)
		vertices[i] = v
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var surface := SurfaceTool.new()
	surface.create_from(raw, 0)
	surface.generate_normals()
	var outcrop := MeshInstance3D.new()
	outcrop.name = "DungeonFoothill"
	outcrop.mesh = surface.commit()
	outcrop.material_override = material
	outcrop.position = Vector3(DUNGEON_CENTER.x, 0.0, DUNGEON_CENTER.y - 16.0)
	outcrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(outcrop)
	_foothill_footprint(outcrop.position, vertices, source.subdivide_width + 2, source.subdivide_depth + 2)


func _foothill_footprint(center: Vector3, vertices: PackedVector3Array, cols: int, rows: int) -> void:
	var body := StaticBody3D.new()
	body.name = "DungeonFoothillFootprint"
	body.position = center
	body.collision_layer = CollisionLayers3D.BUILDING
	body.collision_mask = 0
	body.add_to_group("terrain_footprints_3d")
	var step := absf(vertices[1].x - vertices[0].x)
	var row_depth := absf(vertices[cols].z - vertices[0].z)
	for row in rows - 1:
		var run := -1
		for col in cols:
			var i := row * cols + col
			var blocked := col < cols - 1 and (
				vertices[i].y + vertices[i + 1].y + vertices[i + cols].y + vertices[i + cols + 1].y
			) * 0.25 > 1.8
			if blocked and run == -1:
				run = col
			elif not blocked and run != -1:
				var collision := CollisionShape3D.new()
				var shape := BoxShape3D.new()
				shape.size = Vector3((col - run) * step, 4.2, row_depth)
				collision.shape = shape
				collision.position = Vector3((vertices[row * cols + run].x + vertices[i].x) * 0.5, 2.02,
					(vertices[i].z + vertices[i + cols].z) * 0.5)
				body.add_child(collision)
				run = -1
	add_child(body)


# ── 남동 석재 지대 ────────────────────────────────────────

const QUARRY := "res://assets/production/quarry/"

## 채석장 바깥쪽에 모양이 다른 암석을 둔다. 적재장은 채석장 모델에 포함된다.
func _stone_zone() -> void:
	# 2026-11-13: 사용자 요청으로 채석장 둘레 바위를 모두 치웠다. 업종은 채석장의 곡괭이 간판이 알린다.
	pass


func _model(path: String, pos: Vector3, yaw: float, s: float) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var node := (load(path) as PackedScene).instantiate() as Node3D
	node.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), pos)
	add_child(node)
	BuildingDressing3D._toon_no_shadow(node)
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	placed += 1
	return node


# ── 남쪽 생산 지대 ────────────────────────────────────────

func _production_belt() -> void:
	# 2026-11-22 사용자: 남쪽 약초밭·건초 더미·상자 더미는 논밭과 함께 지움.
	return
	# 밭 둘레: 약초밭(남동쪽), 건초·물자 더미(밭 사이 길가)
	for p in [Vector2(105, 150), Vector2(112, 178), Vector2(-100, 170), Vector2(-96, 198)]:
		if free_ground(p, 2.0):
			_lay("herb_bed", Vector3(p.x, 0, p.y), 1.0, 0.0, 0.07)
	_scatter(["haystack"], Vector2(10, 245), Vector2(60, 18), 6, Vector2(0.9, 1.1), 3.0)
	_scatter(["crates_barrels"], Vector2(20, 120), Vector2(30, 10), 3, Vector2(0.9, 1.0), 3.0)
