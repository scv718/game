extends SceneTree
## 두 문의 도시 모델 굽기(개발 도구). 원본 GLB를 게임용 묶음(assets/production/twin_city/*.res)으로 바꾼다.
##   TWIN_HOME=<원본 phase3c 폴더> bash tools/city/bake.sh
## - 시설: 부지 중심 기준, 정면 = +Z 로 옮겨 건물 하나가 한 조각이 되게 한다(클릭·이동·파손).
## - 성벽: FortressLayout3D.wall_pieces() 구간마다 잘라 구간 중심 기준으로 옮긴다. 탑·문루에 물린 나머지는 한 조각.
## - 문: 문짝 줄 가운데 기준(FortressLayout3D.gate_frame). 파손 100/70/30/0 단계를 만든다. 문짝은 좌우 한 장씩.
## - 충돌 상자(지면 0.5~3 높이의 몸체)와 조명 목록은 city_data.json에 적는다.

const OUT := "res://assets/production/twin_city/"
const L := preload("res://scripts/fortress_layout_3d.gd")
const RUIN := preload("res://scripts/city_ruin_3d.gd")
## 시설 묶음 파일
const LOT_FILES := ["garrison", "military", "industry", "westside", "quarters", "commons", "guilds"]
const SCENE_FILES := ["crags", "edge", "meadow", "orchard", "outskirts", "garden", "embers"]
var home := OS.get_environment("TWIN_HOME").replace("\\", "/")
var data := {"boxes": {}, "lights": {}, "static_lights": []}
var lot_of := {}   # 모델 조각 → 시설 종류


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for kind in L.FACILITIES:
		lot_of[L.FACILITIES[kind][0]] = kind
	_homes()
	_lots_and_scene()
	_walls()
	_gates()
	_ground()
	_plants()
	_lights()
	var f := FileAccess.open(OUT + "city_data.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	print("BAKE DONE")
	quit()


func read(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(home + "/" + path))


func parts(file: String) -> Dictionary:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	assert(doc.append_from_buffer(FileAccess.get_file_as_bytes(home + "/models/" + file + ".glb"), "", state) == OK)
	var scene := doc.generate_scene(state)
	var out := {}
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		out[String(mi.name)] = mi.mesh.surface_get_arrays(0)
	scene.free()
	return out


static func moved(a: Array, xf: Transform3D) -> Array:
	var out := a.duplicate()
	out[Mesh.ARRAY_VERTEX] = xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	out[Mesh.ARRAY_NORMAL] = Transform3D(xf.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	return out


static func mesh_of(a: Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
		arrays[k] = a[k]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	return m


func save(file: String, items: Dictionary) -> void:
	var lib := MeshLibrary.new()
	var i := 0
	for key in items:
		lib.create_item(i)
		lib.set_item_name(i, key)
		lib.set_item_mesh(i, mesh_of(items[key]))
		i += 1
	assert(ResourceSaver.save(lib, OUT + file + ".res", ResourceSaver.FLAG_COMPRESS) == OK)
	print("%s: %d meshes, %.1f MB" % [file, items.size(), FileAccess.get_file_as_bytes(OUT + file + ".res").size() / 1048576.0])


func lot_frame(kind: String) -> Transform3D:
	var f: Array = L.FACILITIES[kind]
	var c: Vector2 = f[1]
	if kind == "inn":
		c = Vector2(14, 42)   # 원본 모델은 옛 자리에 있다(plan3에서 여관과 민가가 자리를 바꿨다)
	return Transform3D(Basis(Vector3.UP, float(f[2])), Vector3(c.x, 0, c.y))


func _homes() -> void:
	var out := {}
	var used := {}
	for h in L.HOMES:
		used[h[0]] = true
	for suffix in ["near", "far", "sun"]:
		var src := parts("homes_" + suffix)
		for key in src:
			if used.has(key):
				out[key + "_" + suffix] = src[key]
	save("homes", out)


func _lots_and_scene() -> void:
	var lots := {}
	var scene := {}
	for file in LOT_FILES + SCENE_FILES:
		var src := parts(file)
		for key in src:
			if lot_of.has(key):
				var local := moved(src[key], lot_frame(lot_of[key]).affine_inverse())
				lots[lot_of[key]] = local
				data.boxes[lot_of[key]] = solid_boxes(local[Mesh.ARRAY_VERTEX], local[Mesh.ARRAY_INDEX], 1.0)
			else:
				scene[key] = src[key]
	var manor := parts("palace")
	var xf := lot_frame("keep").affine_inverse()
	var all := []
	for key in manor:
		lots["keep_" + key] = moved(manor[key], xf)
		all.append(lots["keep_" + key])
	var joined := joined_arrays(all)
	data.boxes["keep"] = solid_boxes(joined[Mesh.ARRAY_VERTEX], joined[Mesh.ARRAY_INDEX], 2.0)
	for key in ["CommonWell", "Ledge0", "Ledge1", "FoldedRidge", "RidgeLedges", "StepsAndLookout"]:
		data.boxes["scene_" + key] = solid_boxes(scene[key][Mesh.ARRAY_VERTEX], scene[key][Mesh.ARRAY_INDEX], 1.0 if key == "CommonWell" else 2.0, 1.2)
	var trim := parts("trimmings")
	for key in ["GateYard", "MainApron", "PosternApron"]:
		scene[key] = trim[key]
	save("facilities", lots)
	# 바깥 지형(NaturalWorld3D)이 그리는 바위산과 물가는 충돌만 남긴다.
	for key in ["FoldedRidge", "RidgeLedges", "GravelBanks", "Shoal"]:
		scene.erase(key)
	save("scene", scene)


static func joined_arrays(list: Array) -> Array:
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	out[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	out[Mesh.ARRAY_COLOR] = PackedColorArray()
	out[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	out[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
	out[Mesh.ARRAY_INDEX] = PackedInt32Array()
	for a in list:
		var base: int = out[Mesh.ARRAY_VERTEX].size()
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			out[k].append_array(a[k])
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX].duplicate()
		for i in ix.size():
			ix[i] += base
		out[Mesh.ARRAY_INDEX].append_array(ix)
	return out


## 지면 가까이(low~3) 걸린 삼각형을 cell 칸에 찍고, 밖에서 닿지 않는 안쪽을 메운 뒤 직사각형으로 묶는다.
## [[x, z, 반폭 x, 반폭 z], …] (조각 로컬)
static func solid_boxes(v: PackedVector3Array, ix: PackedInt32Array, cell: float, low := 0.6) -> Array:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in v:
		lo = lo.min(Vector2(p.x, p.z))
		hi = hi.max(Vector2(p.x, p.z))
	lo -= Vector2.ONE * cell
	var w := int(ceil((hi.x - lo.x) / cell)) + 2
	var d := int(ceil((hi.y - lo.y) / cell)) + 2
	var grid := PackedByteArray()
	grid.resize(w * d)
	for t in range(0, ix.size(), 3):
		var a := v[ix[t]]
		var b := v[ix[t + 1]]
		var c := v[ix[t + 2]]
		if maxf(a.y, maxf(b.y, c.y)) < low or minf(a.y, minf(b.y, c.y)) > 3.0:
			continue
		# 큰 삼각형도 빠짐없이: 반 칸 간격으로 훑으며 높이 범위 안의 점만 찍는다.
		var n := maxi(1, int(ceil(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / (cell * 0.4))))
		for i in n + 1:
			for j in n + 1 - i:
				var p := a + (b - a) * (float(i) / n) + (c - a) * (float(j) / n)
				if p.y >= low and p.y <= 3.0:
					grid[int((p.x - lo.x) / cell) + w * int((p.z - lo.y) / cell)] = 1
	var open := [Vector2i.ZERO]
	grid[0] = 2
	while not open.is_empty():
		var q: Vector2i = open.pop_back()
		for o in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var r: Vector2i = q + o
			if r.x >= 0 and r.y >= 0 and r.x < w and r.y < d and grid[r.x + w * r.y] == 0:
				grid[r.x + w * r.y] = 2
				open.append(r)
	var boxes := []
	for y in d:
		for x in w:
			if grid[x + w * y] == 2:
				continue
			var x1 := x
			while x1 + 1 < w and grid[x1 + 1 + w * y] != 2:
				x1 += 1
			var y1 := y
			while y1 + 1 < d and range(x, x1 + 1).all(func(k): return grid[k + w * (y1 + 1)] != 2):
				y1 += 1
			for yy in range(y, y1 + 1):
				for xx in range(x, x1 + 1):
					grid[xx + w * yy] = 2
			var size := Vector2(x1 - x + 1, y1 - y + 1) * cell
			if size.x * size.y < 2.5 * cell * cell:
				continue   # 기둥·통 하나짜리는 걸림돌로 두지 않는다
			var c := lo + Vector2(x, y) * cell + size / 2.0
			boxes.append([snappedf(c.x, 0.01), snappedf(c.y, 0.01), size.x / 2.0, size.y / 2.0])
	return boxes


func _walls() -> void:
	var curtain := parts("curtain")
	var ramparts := parts("ramparts")
	var trim := parts("trimmings")
	var pieces := L.wall_pieces()
	var out := {}
	var stone := [curtain.Curtain, curtain.Galleries, curtain.Arrowheads, ramparts.BackCurtain, trim.Embrasure, curtain.FireBaskets, ramparts.FireBaskets]
	var flame := [curtain.AfterSunset, ramparts.AfterSunset]
	for pair in [["wall", stone], ["flame", flame]]:
		var sink := {}
		for a in pair[1]:
			_slice(a, pieces, sink)
		for k in sink:
			if sink[k][Mesh.ARRAY_INDEX].is_empty():
				continue
			if k < 0:
				out[pair[0] + "_fixed"] = sink[k]
				continue
			var p: Dictionary = pieces[k]
			var local := moved(sink[k], Transform3D(p.basis, p.center).affine_inverse())
			if pair[0] == "wall":
				RUIN.cap(local, float(p.length))
			out["%s_%03d" % [pair[0], k]] = local
	out["towers"] = joined_arrays([curtain.CornerTowers])
	for key in ramparts:
		if key.begins_with("Lookout"):
			out[key] = ramparts[key]
	# 플레이어가 짓는 돌 성벽: 위에 아무것도 없는 곧은 구간을 본으로 쓴다(장식 쇠뇌가 있으면 바리스타와 겹친다).
	var pick := 71
	data["player_wall"] = [pick, pieces[pick].length]
	save("walls", out)


## 삼각형을 가장 가까운 성벽 변에 붙이고, 그 변의 구간 경계에서 자른다. 어느 구간에도 안 드는 것(탑·문 자리)은 -1.
func _slice(a: Array, pieces: Array, sink: Dictionary) -> void:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var edges := L.ring_edges(L.RINGS[0])
	var by_edge := {}
	for i in pieces.size():
		var e: int = pieces[i].edge
		var dir: Vector2 = (edges[e][1] - edges[e][0]).normalized()
		if not by_edge.has(e):
			by_edge[e] = []
		by_edge[e].append([(pieces[i].a - edges[e][0]).dot(dir), (pieces[i].b - edges[e][0]).dot(dir), i])
	var maps := {}
	for t in range(0, ix.size(), 3):
		var c := (v[ix[t]] + v[ix[t + 1]] + v[ix[t + 2]]) / 3.0
		var at := Vector2(c.x, c.z)
		var best := 0
		var gap := INF
		for e in edges.size():
			var dd := L.seg_distance(at, edges[e][0], edges[e][1])
			if dd < gap:
				gap = dd
				best = e
		var from: Vector2 = edges[best][0]
		var dir: Vector2 = (edges[best][1] - from).normalized()
		var length: float = from.distance_to(edges[best][1])
		# 이 변을 덮는 칸: 구간과 그 사이(탑·문 = -1). 맨 끝 구간은 모서리 밖까지 맡는다.
		var spans := []
		var cursor := -INF
		for s in by_edge.get(best, []):
			if s[0] > maxf(cursor, 0.0) + 0.05:
				spans.append([cursor, s[0], -1])
				cursor = s[0]
			spans.append([cursor, s[1], s[2]])
			cursor = s[1]
		if spans.is_empty() or cursor < length - 0.05:
			spans.append([cursor, INF, -1])
		else:
			spans[-1][1] = INF
		var poly := []
		for k in 3:
			poly.append([ix[t + k], (Vector2(v[ix[t + k]].x, v[ix[t + k]].z) - from).dot(dir)])
		for s in spans:
			var lo := minf(poly[0][1], minf(poly[1][1], poly[2][1]))
			var hi := maxf(poly[0][1], maxf(poly[1][1], poly[2][1]))
			if hi <= s[0] or lo >= s[1]:
				continue
			_emit(a, poly, s, s[2], lo >= s[0] and hi <= s[1], sink, maps)


func _emit(a: Array, poly: Array, span: Array, key: int, whole: bool, sink: Dictionary, maps: Dictionary) -> void:
	if not sink.has(key):
		sink[key] = joined_arrays([])
	if not maps.has(key):
		maps[key] = {}
	var out: Array = sink[key]
	var map: Dictionary = maps[key]
	if whole:
		for p in poly:
			if not map.has(p[0]):
				map[p[0]] = out[Mesh.ARRAY_VERTEX].size()
				for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
					out[k].append(a[k][p[0]])
			out[Mesh.ARRAY_INDEX].append(map[p[0]])
		return
	# 점 = [위치, 법선, 색, uv, uv2, t]
	var pts := poly.map(func(p): return [a[Mesh.ARRAY_VERTEX][p[0]], a[Mesh.ARRAY_NORMAL][p[0]], a[Mesh.ARRAY_COLOR][p[0]], a[Mesh.ARRAY_TEX_UV][p[0]], a[Mesh.ARRAY_TEX_UV2][p[0]], p[1]])
	for side in [[span[0], 1.0], [span[1], -1.0]]:
		if is_inf(side[0]):
			continue
		var kept := []
		for i in pts.size():
			var p: Array = pts[i]
			var q: Array = pts[(i + 1) % pts.size()]
			var dp: float = (p[5] - side[0]) * side[1]
			var dq: float = (q[5] - side[0]) * side[1]
			if dp >= 0.0:
				kept.append(p)
			if dp * dq < 0.0:
				var h := dp / (dp - dq)
				var mid := []
				for k in 6:
					mid.append(lerp(p[k], q[k], h))
				kept.append(mid)
		pts = kept
	if pts.size() < 3:
		return
	var base: int = out[Mesh.ARRAY_VERTEX].size()
	for p in pts:
		var k0 := 0
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			out[k].append(p[k0])
			k0 += 1
	for i in range(1, pts.size() - 1):
		out[Mesh.ARRAY_INDEX].append_array(PackedInt32Array([base, base + i, base + i + 1]))


func _gates() -> void:
	var out := {}
	for spec in [["west", "gateway", ["Piers", "Arch"]], ["small", "postern", ["Piers", "Arch"]], ["east", "rear_gate", ["ReturnPiers", "ReturnVault"]]]:
		var g: Dictionary = L.GATES[spec[0]]
		var inv := L.gate_frame(spec[0]).affine_inverse()
		var src := parts(spec[1])
		var piers := moved(src[spec[2][0]], inv)
		var arch := moved(src[spec[2][1]], inv)
		for stage in [100, 70, 30, 0]:
			out["%s_house_%d" % [spec[0], stage]] = RUIN.gatehouse(piers, arch, stage, float(g.width))
		var shut := moved(src["Night"], inv)
		for side in 2:
			var leaf := _half(shut, side)
			for stage in [100, 70, 30]:
				out["%s_leaf%d_%d" % [spec[0], side, stage]] = RUIN.leaf(leaf, stage)
		data.boxes["gate_" + spec[0]] = solid_boxes(piers[Mesh.ARRAY_VERTEX], piers[Mesh.ARRAY_INDEX], 1.0)
		out[spec[0] + "_open_ref"] = moved(src["Day"], inv)
	save("gates", out)


## 문짝 한 장(side 0 = 왼쪽 -X, 1 = 오른쪽). 두 짝에 걸친 빗장은 가운데에서 자른다.
func _half(a: Array, side: int) -> Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var span := [-INF, 0.0] if side == 0 else [0.0, INF]
	var sink := {}
	var maps := {}
	for t in range(0, ix.size(), 3):
		var poly := [0, 1, 2].map(func(k): return [ix[t + k], v[ix[t + k]].x])
		var lo := minf(poly[0][1], minf(poly[1][1], poly[2][1]))
		var hi := maxf(poly[0][1], maxf(poly[1][1], poly[2][1]))
		if hi > span[0] and lo < span[1]:
			_emit(a, poly, span, 0, lo >= span[0] and hi <= span[1], sink, maps)
	return sink[0]


func _ground() -> void:
	save("ground", {"ChimneyPlumes": parts("vapour").ChimneyPlumes})
	for spec in [["tracks", 3072, 4224], ["estate", 3072, 4224], ["grain", 1024, 1024], ["fronds", 512, 512]]:
		var im := Image.create_from_data(spec[1], spec[2], false, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes(home + "/maps/" + spec[0] + ".raw"))
		assert(im.save_png(ProjectSettings.globalize_path(OUT + spec[0] + ".png")) == OK)
	for s in ["surface", "ground", "vapour", "verdure"]:
		var target := ProjectSettings.globalize_path("res://shaders/city/%s.gdshader" % s)
		if not FileAccess.file_exists(target):
			DirAccess.make_dir_recursive_absolute(target.get_base_dir())
			DirAccess.copy_absolute(home + "/src/" + s + ".gdshader", target)


func _plants() -> void:
	var out := {}
	for pair in [["plants", ""], ["grove_lod", "_far"], ["dapple", "_sun"]]:
		var src := parts(pair[0])
		for key in src:
			out[key + pair[1]] = src[key]
	save("plants", out)
	save("wares", parts("wares"))
	var scatter = read("maps/scatter.json")
	var packed := {}
	for tile in scatter:
		packed[tile] = {}
		for kind in scatter[tile]:
			packed[tile][kind] = scatter[tile][kind].map(func(r): return r.map(func(x): return snappedf(x, 0.001)))
	data["scatter"] = packed
	data["wares"] = {}
	var items: Dictionary = read("maps/wares.json").items
	for kind in items:
		data.wares[kind] = []
		for r in items[kind]:
			var row: Array = r.map(func(x): return snappedf(x, 0.001))
			# 여관과 민가가 자리를 바꾸며 함께 옮긴 둘(원본 배치 기준)
			if kind == "WaterTub" and absf(r[0] + 42.092) < 0.01:
				row[0] = -24.592
			if kind == "Geranium" and absf(r[0] + 29.108) < 0.01 and absf(r[1] + 21.701) < 0.01:
				row[0] = -46.458
			data.wares[kind].append(row)


## 조명: 시설 부지 안의 것은 그 시설에 붙이고(옮기면 따라간다), 나머지는 도시에 고정한다.
func _lights() -> void:
	for file in ["gateway", "postern", "rear_gate", "curtain", "ramparts", "palace"] + LOT_FILES + SCENE_FILES + ["trimmings", "street"]:
		var rows: Array = read("maps/wares.json").lights if file == "street" else read("checks/assets/" + file + ".json").lights
		for l in rows:
			var at := Vector3(l.at[0], l.at[1], l.at[2])
			var owner := ""
			if file == "palace" or (file in LOT_FILES and file != "street"):
				for kind in L.FACILITIES:
					if (file == "palace") != (kind == "keep"):
						continue
					var f: Array = L.FACILITIES[kind]
					var local := lot_frame(kind).affine_inverse() * at
					if absf(local.x) <= f[3].x / 2.0 + 3.0 and absf(local.z) <= f[3].y / 2.0 + 3.0:
						owner = kind
						at = local
						break
			var row := [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), l.range, l.power, l.day, l.kind, file]
			if owner == "":
				data.static_lights.append(row)
			else:
				if not data.lights.has(owner):
					data.lights[owner] = []
				data.lights[owner].append(row)
