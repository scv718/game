extends Node3D

## 낮은 흙판의 단면과 밝은 앞날을 분리한다. 예고선 길이와 앞날은 이동 판정이 넘겨 준 값만 쓴다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const RIM_SHADER := preload("res://shaders/skill_split_ridge.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const SOIL := Color("432333")
const CLAY := Color("914119")
const OCHRE := Color("da732c")
const GOLD := Color("ffbd50")
const HOT := Color(1.28, 1.12, 0.70)
const FADE := 0.32
const PRO := preload("res://scripts/vfx/skill_pro.gd")   # 4묶음 검토: 새 방식 층(PRO.legacy면 예전 그대로)

static var _line: ArrayMesh
static var _edge: ArrayMesh
static var _rock: ArrayMesh
static var _chips: ArrayMesh
static var _dust: ArrayMesh
static var _grit: ArrayMesh
static var _trace: ArrayMesh
static var _spark: ArrayMesh

var _start: Vector3
var _width: float
var _length: float
var _rays: PackedVector3Array
var _seams: Array[MeshInstance3D] = []
var _rims: Array[MeshInstance3D] = []
var _plates: Array[MeshInstance3D] = []
var _trail := PackedFloat32Array([0.0, 0.0])
var _world: Node   # 새 층은 둔덕 노드가 먼저 사라져도 끝까지 보이게 전장에 붙인다
var _spike := PackedFloat32Array([0.0, 0.0])


static func _prepare_meshes() -> void:
	if _line != null:
		return
	var ink := ShaderMaterial.new()
	ink.shader = RIM_SHADER
	ink.render_priority = 14
	var g := Geo.new()
	# 가느다란 단층과 폭을 나타내는 짧은 옆금. 로컬 X 0..1, 양 가장자리 Z ±0.5.
	for i in 15:
		var x := X * (i / 14.0)
		var split := x + Z * (0.09 * sin(i * 2.1))
		g.rail(split - Z * 0.225, split + Z * 0.225, SOIL, CLAY, SOIL, i == 0)
	for i in 15:
		var x := X * (i / 14.0)
		var split := x + Z * (0.09 * sin(i * 2.1))
		g.rail(split - Z * 0.112, split + Z * 0.112, OCHRE, HOT, GOLD, i == 0)
	for sign_z in [-1.0, 1.0]:
		var side: Vector3 = Z * sign_z
		for i in 4:
			var p := X * ((i + 0.2) / 4.0)
			g.shard(p + side * 0.46, p + X * 0.19 + side * 0.46, side * 0.04, CLAY, GOLD)
			g.shard(p + side * 0.42, p + X * 0.09, side * 0.08, OCHRE, HOT)
	_line = g.bake()
	_line.surface_set_material(0, ink)
	g = Geo.new()
	g.glow(-X * 0.39 + Y * 0.86, X * 0.47, Z * 0.69, Color(GOLD, 0.79))
	for i in 7:
		var z := Z * (i / 6.0 - 0.5)
		var p := z + Y * (1.0 + 0.29 * sin(i * PI / 6.0)) - X * (0.12 + 0.08 * cos(i * 2.5))
		g.rail(p - X * 0.28, p + X * 0.11 - Y * 0.21, GOLD, HOT, OCHRE, i == 0)
	g.shard(-X * 0.46 - Z * 0.46 + Y * 0.32, -Z * 0.46 + Y * 0.18, Y * 0.11, OCHRE, HOT)
	g.shard(-X * 0.46 + Z * 0.46 + Y * 0.32, Z * 0.46 + Y * 0.18, Y * 0.11, OCHRE, HOT)
	for side in [Z, -Z]:
		g.shard(-X * 0.78 + side * 0.47, -X * 0.12 + Y * 1.07 + side * 0.48, Y * 0.22, OCHRE, HOT)
		g.shard(-X * 0.19 + side * 0.42, -X * 0.16 + Y * 1.06 + side * 0.45, X * 0.10, CLAY, GOLD)
	_edge = g.bake()
	_edge.surface_set_material(0, ink)
	_rock = _strata()
	g = Geo.new()
	g.glow(O, X * 1.24, Y * 1.15, Color(GOLD, 0.66))
	g.shard(-X, X, Y * 0.10, OCHRE, HOT)
	g.shard(-Y * 0.73, Y * 0.73, X * 0.13, GOLD, HOT)
	_spark = g.bake()
	g = Geo.new()
	for i in 11:
		var f := float((i * 7) % 11) / 10.0
		var side := Z * (1.0 if i % 2 else -1.0)
		var dir := (X * (0.48 + f) + Y * (1.1 - f * 0.7) + side * (0.1 + f * 0.4)).normalized()
		g.motion(f * 0.07, 0.9 - f * 0.15, dir * (1.65 + f * 0.94), 1.17)
		var p := Y * 0.26 + side * f * 0.27
		g.shard(p, p + dir * 1.05, side * 0.195, CLAY, HOT)
		g.shard(p, p + dir * 1.05, dir.cross(side) * 0.12, OCHRE, GOLD)
		g.glow(p, X * 0.49, Y * 0.5, Color(GOLD, 0.44))
	_chips = g.bake()
	g = Geo.new()
	for i in 6:
		var side := Z * (-1.0 if i % 2 == 0 else 1.0)
		var p := Y * 0.13 + side * i * 0.055
		g.motion(i * 0.01, 0.92 - 0.04 * i, side * (0.24 + i * 0.065) + Y * (0.43 + 0.08 * i), 0.55)
		g.glow(p, X * 0.55, Z * 0.5, Color(CLAY, 0.68))
		g.glow(p, X * 0.50, Y * 0.42, Color(GOLD, 0.59))
		g.shard(p, p + side * 0.19 + Y * 0.24, X * 0.11, OCHRE, HOT)
	_dust = g.bake()
	# 판이 갈라진 바로 뒤에 짧게 남는 어두운 틈과 노란 모서리. 옆쪽 먼지와 부딪힌 파편은 별도다.
	g = Geo.new()
	for side in [Z, -Z]:
		var toe: Vector3 = side * 0.47 + Y * 0.12
		var heel: Vector3 = toe - X * 0.74
		g.motion()
		g.shard(heel, toe, Z * 0.10, SOIL, CLAY)
		g.shard(heel + Y * 0.01, toe + Y * 0.01, Z * 0.042, OCHRE, GOLD)
		for n in 3:
			var p: Vector3 = toe - X * (0.16 + 0.25 * n)
			g.motion(n * 0.06, 0.83, side * (0.22 - 0.065 * n) + Y * (1.3 - 0.30 * n) - X * 0.38, 1.36)
			g.shard(p, p + Y * 0.30 + side * 0.10, X * 0.125, CLAY, OCHRE)
			g.shard(p, p + Y * 0.30 + side * 0.10, side * 0.10, OCHRE, GOLD)
	_grit = g.bake()
	g = Geo.new()
	for v in [-0.37, 0.37]:
		var s: Vector3 = Z * v
		g.quad(s, s + X, s + X + Z * 0.13, s + Z * 0.13, CLAY, GOLD, HOT, OCHRE)
	_trace = g.bake()


## 밝은 표토 바로 아래에 붉은 층, 그 아래 어두운 흙을 두어 밤에도 한 방향으로 누운 면이 읽힌다.
static func _strata() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var z0 := -0.50 + float(i) / 3.0
		var z1 := z0 + 0.326
		var y := 1.31 if i == 1 else 1.03
		var a := Vector3(-0.97, 0.08, z0 + 0.04)
		var b := Vector3(-0.88, 0.07, z1)
		var c := Vector3(-0.14, y, z1 - 0.02)
		var d := Vector3(-0.23, y * 0.89, z0)
		var p := Vector3(0.0, 0.0, z0)
		var q := Vector3(0.0, 0.0, z1)
		var e := p.lerp(d, 0.65)
		var f := q.lerp(c, 0.62)
		_face(surface, p, q, f, e, SOIL, CLAY)
		_face(surface, e, f, c, d, OCHRE, GOLD)
		var l := a.lerp(d, 0.86)
		var r := b.lerp(c, 0.86)
		_face(surface, a, b, r, l, SOIL, OCHRE.lightened(i * 0.035))
		_face(surface, l, r, c, d, OCHRE, GOLD)
		_face(surface, a, p, d, d, SOIL, CLAY)
		_face(surface, q, b, c, c, CLAY, OCHRE)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(mat)
	return surface.commit()


static func _face(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, dark: Color, light: Color) -> void:
	s.set_color(dark)
	s.add_vertex(a)
	s.add_vertex(b)
	s.set_color(light)
	s.add_vertex(c)
	if c != d:
		s.set_color(dark.lightened(0.04))
		s.add_vertex(a)
		s.set_color(light)
		s.add_vertex(c)
		s.add_vertex(d)


func prepare(caster: Node3D, start: Vector3, dirs: PackedVector3Array, limits: PackedFloat32Array, width: float, length: float) -> void:
	_prepare_meshes()
	_start = start
	_width = width
	_length = length
	_rays = dirs
	var axis := (dirs[0] + dirs[1]).normalized()
	var tip := Contact.source(caster, caster.global_position + Y * 3.6, axis)
	Geo.play(self, _spark, &"RidgeFocus", tip, Geo.view(caster), 0.16, 0.0, 0.20)
	for i in 2:
		var pose := Geo.flat(dirs[i])
		_seams.append(Geo.make(self, _line, &"RidgeSeam", start, pose))
		_plates.append(Geo.make(self, _rock, &"RidgePlate", start, pose))
		_rims.append(Geo.make(self, _edge, &"RidgeLip", start, pose))
		seek(i, 0.0, 0.0, limits[i], false)
	_world = caster.get_parent()
	if not PRO.legacy and _world != null:
		for i in 2:
			var d := dirs[i]
			PRO.ground(_world, "crack", start + d * limits[i] * 0.5 + Y * 0.03, Basis(Y.cross(d) * width * 1.6, Y, d * limits[i] * 1.1), 1.6, 0.4, 0.5, 0.0,
					Color(0.06, 0.04, 0.02, 0.9), Color("ff9a3a"), Color("fff0c0"))


func seek(i: int, progress: float, to: float, limit: float, done: bool) -> void:
	var dir := _rays[i]
	var point := _start + dir * to
	var basis := Geo.flat(dir)
	basis.z *= _width
	var seam := basis
	seam.x *= maxf(0.001, limit - to)
	_seams[i].global_transform = Transform3D(seam, point + Y * 0.095)
	_seams[i].set_instance_shader_parameter(&"opacity", 0.53 + 0.47 * smoothstep(0.0, 0.84, progress))
	_seams[i].visible = not done and limit - to > 0.015
	var height := smoothstep(0.0, 0.56, to)
	basis.x *= clampf(to, 0.001, 1.0)
	basis.y *= maxf(0.001, height)
	for mesh in [_plates[i], _rims[i]]:
		mesh.global_transform = Transform3D(basis, point + Y * 0.055)
		mesh.visible = to > 0.001
	if to - _trail[i] >= 0.59 and not done:
		# 전면이 지나간 자리에서 판이 차례로 낮아진다.
		_trail[i] = to
		var cut := Geo.flat(dir)
		cut.z *= _width
		Geo.play(self, _grit, &"RidgeGrit", point, cut, 0.30, 0.0, 0.30)
		var base := basis
		base.y *= 0.62
		var bed := Geo.make(self, _rock, &"RidgeBed", point, base)
		var lower := bed.create_tween()
		lower.tween_property(bed, "scale:y", 0.02, 0.30).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		lower.tween_callback(bed.queue_free)
	# 적 앞에서 일찍 멈춰 길이가 1~2m뿐인 경우가 많아, 짧은 간격으로 내고 멈출 때도 하나 더 낸다.
	if not PRO.legacy and _world != null and to > 0.05 and (to - _spike[i] >= 0.4 or (done and to - _spike[i] >= 0.15)):
		# 새 층: 앞날이 지나가는 자리마다 돌 가시가 바깥으로 기울어 솟고, 밑동 용암빛·돌 조각·흙먼지
		_spike[i] = to
		var side := Y.cross(dir).normalized() * (1.0 if i == 0 else -1.0)
		var lean := Basis(dir, deg_to_rad(18.0) * (1.0 if i == 0 else -1.0)) * Basis(Y, to * 2.3)
		ElementSkills3D._crystal(_world, point + side * _width * 0.15, lean, _width * 1.1, 2.2 + 1.0 * minf(to / 2.5, 1.0), 0.0, 0.6, "stone")
		PRO.VOL.shell(_world, PRO.VOL.tube(0.5, 0.2, 1.0), "magma", Transform3D(Basis.IDENTITY.scaled(Vector3(1.3, 2.4, 1.3)), point), 0.5, 0.0, 0.5, Vector3(0.4, 0.2, 0.4), 0.05, 0.4)
		PRO.emitter(_world, "rock", Transform3D(Basis.IDENTITY, point + Y * 0.3), 0.4, 6, 0.6, Vector2(0.25, 0.5), Vector2(4.0, 7.0), 22.0, 30.0, 0.0, 0.0, 1.0)
		PRO.emitter(_world, "quake_dust", Transform3D(Basis.IDENTITY, point + Y * 0.4), 0.5, 2, 0.8, Vector2(1.6, 2.4), Vector2(1.0, 2.0), 0.0, 40.0, 0.0, 0.0, 1.0)
	if done:
		if limit < _length - 0.001:
			Geo.play(self, _dust, &"RidgeStop", point, Geo.flat(dir), 0.21)
		if to > 0.001:
			var lower := _plates[i].create_tween()
			lower.tween_property(_plates[i], "scale:y", 0.015, 0.14)
			lower.tween_callback(_plates[i].hide)
			var fade := _rims[i].create_tween()
			fade.tween_property(_rims[i], ^"instance_shader_parameters/opacity", 0.0, 0.105)
			fade.tween_callback(_rims[i].hide)


func chips(at: Vector3, dir: Vector3) -> void:
	Geo.play(self, _chips, &"RidgeHit", at, Geo.flat(dir), FADE, 0.0, 0.52)
	if not PRO.legacy and _world != null:
		PRO.emitter(_world, "rock", Transform3D(PRO._dir_basis(Y.cross(dir), Y + dir * 0.5), at), 0.3, 10, 0.6, Vector2(0.25, 0.5), Vector2(5.0, 8.0), 22.0, 35.0, 0.0, 0.0, 1.0)
		PRO.flash(_world, at + Y, Color("ffb46a"), 1.5, 3.0, 0.04, 0.25)


func scrape(at: Vector3, dir: Vector3, distance: float, dust: bool) -> void:
	var pose := Geo.flat(dir)
	if dust:
		Geo.play(self, _dust, &"RidgeDust", at + dir * distance, pose, 0.20)
	pose.x *= distance
	Geo.play(self, _trace, &"RidgeTrack", at + Y * 0.085, pose, 0.235, 0.0, 0.2)
