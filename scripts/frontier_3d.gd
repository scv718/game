extends Node3D
## 2026-11-08 바깥 경계(컨셉아트 반영). NaturalWorld3D 자식으로 붙는다.
## - 서쪽(x = WALL_X)·북쪽(z = WALL_Z) 산맥 대신 탑을 두른 긴 바깥 성벽. 적 길목에 넓은 관문(문짝 없음).
## - 성벽 너머 = 오염지대: 죽은 숲, 검은 바위 첨탑, 바닥의 보라 균열, 땅에 뚫린 소용돌이 포탈.
## - 성벽 안쪽 길목 = 전선: 방책 줄, 나무 망루, 화톳불, 붉은 깃발, 보급 야영지.
## 시각 전용 소품은 충돌이 없고, 성벽과 망루만 RESOURCE 충돌 상자로 길찾기에서 막는다.

const WALL_X := -850.0
## 2026-11-19 사용자: "전장을 서쪽 한 곳으로, 북쪽 포탈은 없애고 … 북쪽은 다른 나라 침략·기습 이벤트로 가끔".
## false면 북쪽에서 적이 나오지 않고, 북쪽 균열·포탈 둘레·보랏빛·북쪽 오염 땅이 사라진다(북쪽은 보통 숲과 들판).
const NORTH_PORTAL := false
const WALL_Z := -660.0
const WALL_S := 2.4
const GATE_HALF := 26.0
## 관문 중심: 서쪽 = z, 북쪽 = x (적 출현 지점과 마을 길목을 잇는 직선 위)
const WEST_GATE_Z := 18.0
const NORTH_GATE_X := -18.0
const WALLS := "res://assets/production/lowpoly_walls/"
const ART_DIR := "res://assets/production/frontier/"
const SEG_LEN := 8.0
const WALL_THICK := 2.2
const WALL_H := 4.2
const TOWER_W := 5.0
const TOWER_H := 6.0
const TOWER_EVERY := 5
const BANNER_RED := Color(0.55, 0.09, 0.08)
const FIRE := Color(1.0, 0.6, 0.3)

var world: Node3D
var rng := RandomNumberGenerator.new()
static var _scenes := {}
static var _billboards := {}


func _ready() -> void:
	name = "Frontier3D"
	rng.seed = 90817
	var north_end := _north_wall_end()
	_wall_line(Vector2(WALL_X, WALL_Z), Vector2(WALL_X, WorldCoords3D.WORLD_HALF_UNITS + 10.0), WEST_GATE_Z, true)
	_wall_line(Vector2(WALL_X, WALL_Z), Vector2(north_end, WALL_Z), NORTH_GATE_X, false)
	_tower(Vector3(WALL_X, 0, WALL_Z), WALL_S * 1.25, true)
	_gate(Vector3(WALL_X, 0, WEST_GATE_Z), true)
	_gate(Vector3(NORTH_GATE_X, 0, WALL_Z), false)
	_dead_lands(north_end)
	# 2026-11-22 사용자: 전선의 깃발·화톳불·말뚝 줄·천막 야영지는 "게임과 안 맞는다" → 세우지 않는다(함수는 남김).
	# 들판의 도트 바위(natural_world·map_zones가 모아 둔 것)
	for id in world.rock_sprites:
		_draw_batch(id, world.rock_sprites[id])


static func is_corrupt(p: Vector2, north_end := 360.0) -> bool:
	return p.x < WALL_X or (NORTH_PORTAL and p.y < WALL_Z and p.x < north_end)


func _north_wall_end() -> float:
	if world != null and world.has_method("river_x"):
		return float(world.river_x(WALL_Z)) - float(world.river_width(WALL_Z)) * 0.5 + 2.0
	return 340.0


# ── 성벽 ────────────────────────────────────────────────

func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path) as PackedScene
	return _scenes[path]


func _add_model(path: String, xf: Transform3D, shadow := true) -> Node3D:
	var node := _scene(path).instantiate() as Node3D
	node.transform = xf
	add_child(node)
	BuildingDressing3D._toon_no_shadow(node)
	if shadow:
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return node


func _block(pos: Vector3, size: Vector3, label: String) -> void:
	if world != null and world.has_method("_block"):
		world._block(pos, size, label)


## a→b 직선 성벽. gate_t(축 좌표)를 중심으로 GATE_HALF만큼 비운다. 탑은 TOWER_EVERY 구간마다.
func _wall_line(a: Vector2, b: Vector2, gate_t: float, along_z: bool) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var basis := TownWall3D._edge_basis(dir, (a + b) / 2.0, Vector2.ZERO)
	var gate_pos := (Vector2(a.x, gate_t) if along_z else Vector2(gate_t, a.y))
	var gate_s := (gate_pos - a).dot(dir)
	var tower_half := TOWER_W * WALL_S * 0.75
	var runs := [[tower_half, gate_s - GATE_HALF - TOWER_W * WALL_S * 0.8], [gate_s + GATE_HALF + TOWER_W * WALL_S * 0.8, length]]
	var seg := SEG_LEN * WALL_S
	for r in runs:
		var run: float = r[1] - r[0]
		if run < 1.0:
			continue
		var n := maxi(1, int(round(run / seg)))
		var piece := run / float(n)
		for i in n:
			var t: float = r[0] + piece * (float(i) + 0.5)
			var c := a + dir * t
			var center := Vector3(c.x, 0, c.y)
			var xf := Transform3D(basis.scaled(Vector3(piece / SEG_LEN, WALL_S, WALL_S)), center)
			# basis.scaled는 월드 축 배율이라 로컬 배율로 다시 만든다.
			xf.basis = Basis(basis.x * (piece / SEG_LEN), basis.y * WALL_S, basis.z * WALL_S)
			_add_model(WALLS + "wall_straight.glb", xf)
			if i > 0 and i % TOWER_EVERY == 0:
				_tower(Vector3(a.x + dir.x * (r[0] + piece * i), 0, a.y + dir.y * (r[0] + piece * i)), WALL_S, false)
		var mid: Vector2 = a + dir * ((float(r[0]) + float(r[1])) / 2.0)
		var size := Vector3(run, WALL_H * WALL_S, WALL_THICK * WALL_S + 1.0)
		if along_z:
			size = Vector3(size.z, size.y, size.x)
		_block(Vector3(mid.x, 0, mid.y), size, "OuterWall")


func _tower(pos: Vector3, s: float, lit: bool) -> void:
	_add_model(WALLS + "wall_tower.glb", Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), pos))
	var w := TOWER_W * s
	_block(pos, Vector3(w, TOWER_H * s, w), "OuterWallTower")
	if lit:
		_light(pos + Vector3(0, TOWER_H * s + 2.0, 0), FIRE, 2.5, 26.0)


## 관문: 문짝 없는 넓은 통로 양옆에 큰 탑, 바깥 면 붉은 깃발, 안쪽 화톳불.
func _gate(center: Vector3, west: bool) -> void:
	var side_axis := Vector3(0, 0, 1) if west else Vector3(1, 0, 0)
	var out_axis := Vector3(-1, 0, 0) if west else Vector3(0, 0, -1)
	var s := WALL_S * 1.15
	for side in [-1.0, 1.0]:
		var p: Vector3 = center + side_axis * side * (GATE_HALF + TOWER_W * s * 0.5)
		_add_model(WALLS + "wall_tower.glb", Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), p))
		_block(p, Vector3(TOWER_W * s, TOWER_H * s, TOWER_W * s), "OuterGateTower")
		# 카메라(남쪽 위)에서 보이는 면(+Z)에 깃발을 건다.
		_banner(p + Vector3(0, 0, TOWER_W * s * 0.5 + 0.3), Vector3(0, 0, 1), 3.4, 9.0, TOWER_H * s - 1.0)
		var fire_pos: Vector3 = p - out_axis * (TOWER_W * s * 0.5 + 4.0) - side_axis * side * 3.0
		_add_model("res://assets/production/lowpoly_fort/fort_brazier.glb", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 2.2), fire_pos), false)
		_light(fire_pos + Vector3(0, 3.0, 0), FIRE, 2.0, 22.0)


func _banner(pos: Vector3, facing: Vector3, width: float, height: float, top: float) -> void:
	var cloth := BoxMesh.new()
	cloth.size = Vector3(width, height, 0.2)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BANNER_RED
	mat.roughness = 1.0
	var trim := StandardMaterial3D.new()
	trim.albedo_color = Color(0.78, 0.62, 0.25)
	var basis := Basis.looking_at(facing, Vector3.UP)
	var m := MeshInstance3D.new()
	m.mesh = cloth
	m.material_override = mat
	m.transform = Transform3D(basis, pos + Vector3(0, top - height / 2.0, 0))
	add_child(m)
	var emblem := BoxMesh.new()
	emblem.size = Vector3(width * 0.45, width * 0.45, 0.25)
	var e := MeshInstance3D.new()
	e.mesh = emblem
	e.material_override = trim
	e.transform = Transform3D(basis.rotated(facing.normalized(), PI / 4.0), pos + facing * 0.05 + Vector3(0, top - height * 0.35, 0))
	add_child(e)
	var rod := BoxMesh.new()
	rod.size = Vector3(width + 0.8, 0.3, 0.3)
	var r := MeshInstance3D.new()
	r.mesh = rod
	r.material_override = trim
	r.transform = Transform3D(basis, pos + Vector3(0, top, 0))
	add_child(r)


func _light(pos: Vector3, color: Color, energy: float, light_range: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.shadow_enabled = false
	add_child(l)


# ── 오염지대 ────────────────────────────────────────────

## 서 있는 그림(나무·첨탑) 묶음. 같은 그림은 MultiMesh 한 개로 그린다.
func _billboard_mesh(id: String, tint: Color) -> QuadMesh:
	var key := id + str(tint)
	if _billboards.has(key):
		return _billboards[key]
	var path := ART_DIR + id + ".png"
	if not ResourceLoader.exists(path):
		_billboards[key] = null
		return null
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(path)
	mat.albedo_color = tint
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.5
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.center_offset.y = 0.45
	quad.material = mat
	_billboards[key] = quad
	return quad


func _draw_batch(id: String, xfs: Array, tint := Color.WHITE) -> void:
	var mesh := _billboard_mesh(id, tint)
	if mesh == null or xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var node := MultiMeshInstance3D.new()
	node.name = "Frontier_" + id
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _dead_lands(north_end: float) -> void:
	var west_spawn := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["west"])
	var north_spawn := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates()["north"])
	var portal := Vector2(west_spawn.x - 240.0, west_spawn.z)
	var north_portal := Vector2(north_spawn.x, north_spawn.z)
	var half := WorldCoords3D.WORLD_HALF_UNITS + 120.0
	# 2026-11-15: 포탈 뒤(맵 서쪽 끝 너머)가 비어 보여서 죽은 숲을 서쪽으로 훨씬 더 넓게 심는다(시각 전용)
	var far_west := WorldCoords3D.WORLD_HALF_UNITS + 1000.0
	var noise := FastNoiseLite.new()
	noise.seed = 4411
	noise.frequency = 0.012
	var trees := {"dead_tree_large": [], "dead_tree_medium": [], "dead_tree_small": []}
	var spires := {"rock_spire_a": [], "rock_spire_b": [], "corrupt_crystal_a": [], "corrupt_crystal_b": [], "corrupt_rock": [],
		"corrupt_bones": [], "corrupt_stump": [], "corrupt_thorns": []}
	var spacing := 14
	for x in range(int(-far_west), int(north_end), spacing):
		for z in range(int(-half), int(half), spacing):
			var p := Vector2(x, z) + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
			if not is_corrupt(p, north_end):
				continue
			# 성벽 바로 바깥 띠, 포탈 둘레, 포탈→관문 길은 비운다.
			if absf(p.x - WALL_X) < 14.0 and p.y > WALL_Z - 14.0:
				continue
			if absf(p.y - WALL_Z) < 14.0 and p.x > WALL_X - 14.0:
				continue
			if ((p - portal) * Vector2(1.0, 1.6)).length() < 190.0 or ((p - north_portal) * Vector2(1.0, 1.6)).length() < 120.0:
				continue
			if p.x < WALL_X and absf(p.y - WEST_GATE_Z) < 34.0 and p.x > portal.x:
				continue
			if p.y < WALL_Z and absf(p.x - NORTH_GATE_X) < 34.0 and p.y > north_portal.y:
				continue
			var n := noise.get_noise_2d(p.x, p.y)
			var r := rng.randf()
			if n > 0.28 and r < 0.30:
				# 2026-11-13: 첨탑만 반복되지 않게 수정 무리·균열 바위를 섞는다
				var pick_s := rng.randf()
				var id := "rock_spire_a" if pick_s < 0.3 else ("rock_spire_b" if pick_s < 0.55 else ("corrupt_crystal_a" if pick_s < 0.72 else ("corrupt_crystal_b" if pick_s < 0.86 else "corrupt_rock")))
				var h := rng.randf_range(10.0, 22.0) if pick_s < 0.55 else rng.randf_range(11.0, 18.0)
				spires[id].append(Transform3D(Basis.from_scale(Vector3.ONE * h), Vector3(p.x, 0, p.y)))
			elif n > -0.35 and r < 0.62:
				var pick := rng.randf()
				var id2 := "dead_tree_large" if pick < 0.35 else ("dead_tree_medium" if pick < 0.8 else "dead_tree_small")
				var h2 := rng.randf_range(13.0, 19.0) if id2 == "dead_tree_large" else rng.randf_range(9.0, 14.0)
				var extra := rng.randf()
				if extra < 0.004:
					spires["corrupt_bones"].append(Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(11.0, 14.0)), Vector3(p.x, 0, p.y)))
				elif extra < 0.10:
					spires["corrupt_stump"].append(Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(7.0, 10.0)), Vector3(p.x, 0, p.y)))
				elif extra < 0.17:
					spires["corrupt_thorns"].append(Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(9.0, 13.0)), Vector3(p.x, 0, p.y)))
				else:
					trees[id2].append(Transform3D(Basis.from_scale(Vector3.ONE * h2), Vector3(p.x, 0, p.y)))
	for id in trees:
		_draw_batch(id, trees[id], Color(0.86, 0.8, 0.92))
	for id in spires:
		_draw_batch(id, spires[id])
	# 포탈 둘레: 바위 첨탑이 둥글게 둘러선다(구덩이 가장자리).
	for c in ([[portal, 135.0, 36], [north_portal, 84.0, 24]] if NORTH_PORTAL else [[portal, 135.0, 36]]):
		var ring := {"rock_spire_a": [], "rock_spire_b": [], "corrupt_crystal_a": [], "corrupt_crystal_b": []}
		for i in int(c[2]):
			var a := TAU * i / float(c[2]) + rng.randf_range(-0.12, 0.12)
			var rr: float = float(c[1]) + rng.randf_range(-4.0, 6.0)
			var q: Vector2 = c[0] + Vector2(cos(a) * 1.25, sin(a) * 0.55) * rr
			ring[["rock_spire_a", "corrupt_crystal_a", "rock_spire_b", "corrupt_crystal_b"][i % 4]].append(
				Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(12.0, 20.0)), Vector3(q.x, 0, q.y)))
		for id in ring:
			_draw_batch(id, ring[id])
	_light(Vector3(portal.x, 30, portal.y), Color(0.65, 0.25, 1.0), 4.0, 320.0)
	if NORTH_PORTAL:
		_light(Vector3(north_portal.x, 16, north_portal.y), Color(0.65, 0.25, 1.0), 3.0, 140.0)


# ── 전선(성벽 안쪽 길목) ─────────────────────────────────

const FORT := "res://assets/production/lowpoly_fort/"
const TOWN := "res://assets/production/lowpoly_town/"
const VALLEY := "res://assets/production/lowpoly_valley/"
const PROP_S := 2.6
const PROPS := "res://assets/production/frontier_props/"


func _prop(path: String, pos: Vector3, yaw: float, s := PROP_S) -> void:
	_add_model(path, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), pos), false)


## 길(축)에 수직으로 방책 한 줄. 길 양옆 gap만큼은 비우고, 조각마다 조금씩 비틀어 손으로 세운 느낌을 낸다.
## kind: "frise" = 말뚝 방책(Blender, 위에서 X자 가시가 보임), "stakes" = 뾰족 통나무 목책
## p(t, off): 축 좌표 t, 옆 오프셋 off → 월드 위치
func _barrier_row(p: Callable, t: float, gap: float, reach: float, yaw: float, kind: String) -> void:
	var path := PROPS + "front_%s.glb" % kind
	var s := 2.2 if kind == "frise" else 2.0
	var step := 6.0 * s
	for side in [-1.0, 1.0]:
		var off := gap
		while off < reach:
			var pos: Vector3 = p.call(t + rng.randf_range(-2.0, 2.0), side * (off + step / 2.0))
			_prop(path, pos, yaw + rng.randf_range(-0.18, 0.18), s)
			off += step + rng.randf_range(1.0, 5.0)


func _front_banner(pos: Vector3, facing: Vector3) -> void:
	var pole := BoxMesh.new()
	pole.size = Vector3(0.4, 11.0, 0.4)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.2, 0.12)
	var m := MeshInstance3D.new()
	m.mesh = pole
	m.material_override = wood
	m.position = pos + Vector3(0, 5.5, 0)
	add_child(m)
	_banner(pos + Vector3(0, 0, 0.3), Vector3(0, 0, 1), 2.6, 5.5, 10.5)


func _front_line_west() -> void:
	var z0 := WEST_GATE_Z
	var p := func(t: float, off: float) -> Vector3: return Vector3(t, 0, z0 + off)
	# 성벽에서 마을 쪽으로: 방책 줄 → 목책 줄 → 망루 → 야영지
	for row in [[-790.0, "frise", 14.0, 140.0], [-760.0, "frise", 30.0, 120.0], [-690.0, "stakes", 22.0, 170.0],
			[-610.0, "frise", 16.0, 120.0], [-580.0, "frise", 34.0, 100.0], [-500.0, "stakes", 22.0, 150.0],
			[-420.0, "frise", 16.0, 90.0]]:
		_barrier_row(p, row[0], row[2], row[3], PI / 2.0, row[1])
	for t in [-760.0, -640.0, -520.0, -380.0]:
		for side in [-1.0, 1.0]:
			_front_banner(p.call(t, side * 12.0), Vector3(-1, 0, 0))
	for t in [-720.0, -560.0, -430.0]:
		for side in [-1.0, 1.0]:
			var fp: Vector3 = p.call(t, side * 26.0)
			_prop(FORT + "fort_brazier.glb", fp, 0.0, 3.0)
			_light(fp + Vector3(0, 3, 0), FIRE, 1.5, 16.0)
	# 보급 야영지(길 남쪽): 천막·수레·상자
	var camp := Vector3(-360, 0, z0 + 70)
	for i in 5:
		_prop(TOWN + "town_tent.glb", camp + Vector3(i * 13.0 - 26.0, 0, rng.randf_range(-6, 6)), PI + rng.randf_range(-0.3, 0.3))
	_prop(TOWN + "town_cart.glb", camp + Vector3(-40, 0, -18), 0.4)
	_prop(TOWN + "town_crates.glb", camp + Vector3(36, 0, -14), 0.0)
	_prop(TOWN + "town_barrels.glb", camp + Vector3(42, 0, -6), 0.0)
	_prop(FORT + "fort_weaponrack.glb", camp + Vector3(0, 0, -20), 0.0)


func _front_line_north() -> void:
	var x0 := NORTH_GATE_X
	var p := func(t: float, off: float) -> Vector3: return Vector3(x0 + off, 0, t)
	for row in [[-620.0, "frise", 14.0, 110.0], [-590.0, "frise", 30.0, 90.0], [-520.0, "stakes", 22.0, 130.0],
			[-440.0, "frise", 16.0, 80.0]]:
		_barrier_row(p, row[0], row[2], row[3], 0.0, row[1])
	for t in [-560.0, -400.0]:
		for side in [-1.0, 1.0]:
			_front_banner(p.call(t, side * 12.0), Vector3(0, 0, -1))
