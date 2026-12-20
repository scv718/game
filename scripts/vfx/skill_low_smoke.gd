extends Node3D

## 낮은 연무는 몸체의 실루엣을 남겨 두고, 전면의 짧은 흰 깃 둘로 남은 횟수를 보인다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const HAZE := preload("res://shaders/skill_low_smoke.gdshader")
const EDGE := preload("res://shaders/skill_split_ridge.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const FADE := 0.26
const SIGNALS := &"low_smoke_signals_3d"
const INK := Color("162d43")
const STEEL := Color("76acc6")
const PEARL := Color(1.12, 1.27, 1.28)
const LINEN := Color("ffdd9a")
static var _cloud: PlaneMesh
static var _bag: ArrayMesh
static var _mark: ArrayMesh
static var _spiral: ArrayMesh
static var _curl: ArrayMesh
static var _rustle: AudioStreamWAV

var _fog: Array[MeshInstance3D] = []
var _counts: Array[MeshInstance3D] = []
var _radius: float
var _span: float


static func _build() -> void:
	if _cloud != null:
		return
	_cloud = PlaneMesh.new()
	_cloud.size = Vector2(2.0, 2.0)
	_cloud.subdivide_width = 18
	_cloud.subdivide_depth = 18
	var mat := ShaderMaterial.new()
	mat.shader = HAZE
	mat.render_priority = 9
	_cloud.material = mat
	var g := Geo.new()
	g.glow(O, X * 0.76, Y * 0.76, Color(0.48, 0.86, 1.0, 0.58))
	g.shard(-X * 0.38, X * 0.39, Y * 0.32, INK, STEEL)
	g.shard(-Y * 0.30, Y * 0.34, Z * 0.31, INK, PEARL)
	g.shard(-X * 0.23 + Y * 0.18, X * 0.28 + Y * 0.18, Y * 0.082, LINEN, PEARL)
	g.shard(-X * 1.2, O, Y * 0.062, Color(STEEL, 0.08), PEARL)
	_bag = g.bake()
	g = Geo.new()
	g.glow(O, X * 0.54, Z * 0.86, Color("375a77d0"))
	for side: float in [-1.0, 1.0]:
		var end := Z * 0.68 * side - X * 0.21
		g.shard(end, X * 0.225, X * 0.31, INK, INK, 0.74)
		g.shard(end, X * 0.18, X * 0.22, STEEL, PEARL, 0.73)
		g.shard(end, X * 0.16, X * 0.102, PEARL, PEARL, 0.8)
	g.shard(-X * 0.36, O, Z * 0.19, INK, LINEN)
	_mark = g.bake()
	g = Geo.new()
	# 로컬 +X는 적 사수 쪽이다. 얇은 띠가 화살 진행 방향을 따라 안쪽으로 감긴다.
	for k in 3:
		g.motion(0.028 * k, 0.85, -X * (0.44 + k * 0.1) + Y * 0.71)
		for i in 25:
			var u := float(i) / 24.0
			var angle := 5.7 * u + k * 2.5
			var edge := Z * cos(angle) + Y * sin(angle)
			var p := X * (0.56 - 1.49 * u) + edge * (0.78 - 0.62 * u)
			var w := sin(PI * u) * (0.17 if k == 0 else 0.095)
			g.rail(p - edge * w, p + edge * w, Color(INK, 0), PEARL if k != 1 else LINEN, Color(STEEL, 0), i == 0)
	for i in 6:
		var p := Z * (float(i % 3) - 1.0) * 0.41 + Y * (float(i % 2) - 0.5) * 0.6
		g.motion(0.008 * i, 0.72, p * 1.30 + Y * 0.36 - X * 0.56)
		g.shard(p + X * 0.34, p - X * 0.42, Y * 0.055, Color(STEEL, 0), PEARL)
	_spiral = g.bake()
	# 가려진 화살도 닿은 방향을 알 수 있게 한 가닥만 부츠 앞까지 비친다.
	g = Geo.new()
	for strand in 2:
		for i in 37:
			var u := float(i) / 36.0
			var a := 7.9 * u - 1.0 + strand * PI
			var radial := Z * cos(a) + Y * sin(a)
			var p := X * (1.06 - 1.51 * u) + radial * (1.32 - 1.02 * u)
			var width := (0.15 if strand == 0 else 0.094) * sin(PI * u)
			g.rail(p - radial * width, p + radial * width, INK, PEARL, STEEL, i == 0)
	g.shard(X * 1.68, -X * 0.54, Z * 0.128, Color(STEEL, 0.1), LINEN)
	_curl = g.bake()
	var trace := ShaderMaterial.new()
	trace.shader = EDGE
	trace.render_priority = 15
	_curl.surface_set_material(0, trace)


static func pouch(parent: Node3D) -> MeshInstance3D:
	_build()
	return Geo.make(parent, _bag, &"SmokePouch", parent.global_position, Basis.IDENTITY)


static func toss(dot: MeshInstance3D, start: Vector3, end: Vector3, t: float) -> void:
	var u := clampf((t - 0.24) / 0.76, 0.0, 1.0)
	var tangent := end - start + Y * (4.8 - 9.6 * u)
	dot.global_transform = Transform3D(Geo.along(tangent, Geo.view(dot)), start.lerp(end, u) + Y * (4.8 * u * (1.0 - u)))


func spread(radius: float, duration: float) -> void:
	_build()
	_radius = radius
	_span = duration
	for i in 3:
		var mi := Geo.make(self, _cloud, &"SmokeLayer", global_position + Y * (0.075 + 0.086 * i), Basis.IDENTITY)
		mi.scale = Vector3(radius, 1.0, radius)
		mi.set_instance_shader_parameter(&"layer", float(i))
		_fog.append(mi)
	# 가장자리의 작은 연기가 발목 높이로 말려 오른다.
	var view := Geo.view(self)
	for i in 8:
		var angle := TAU * float(i) / 8.0
		var p := global_position + (X * cos(angle) + Z * sin(angle)) * radius * 0.68
		var pose := Basis(view.x, view.z, -view.y)
		var mist := Geo.make(self, _cloud, &"SmokeWisp", p + Y * 0.49, pose)
		mist.scale = Vector3(1.13, 1.0, 0.77 + 0.13 * float(i % 3))
		mist.set_instance_shader_parameter(&"layer", 3.0 + float(i))
		_fog.append(mist)
	var front := view.z.slide(Y).normalized()
	if front.is_zero_approx():
		front = X
	var flag_angle := _free_angle(front)
	for side: float in [-1.0, 1.0]:
		var toward := front.rotated(Y, side * flag_angle)
		var flag := Geo.make(self, _mark, &"SmokeCharge", global_position + toward * (radius - 0.08) + Y * 0.35, Geo.flat(toward))
		flag.add_to_group(SIGNALS)
		_counts.append(flag)
	seek(duration)


## 같은 자리에 여러 도적이 던져도 이미 남아 있는 깃을 덮지 않는다.
func _free_angle(front: Vector3) -> float:
	var marks := get_tree().get_nodes_in_group(SIGNALS)
	for i in 5:
		var angle := 0.43 + 0.61 * i
		var left := global_position + front.rotated(Y, angle) * (_radius - 0.08)
		var right := global_position + front.rotated(Y, -angle) * (_radius - 0.08)
		var clear := true
		for mark: MeshInstance3D in marks:
			if not mark.is_visible_in_tree() or mark.get_world_3d() != get_world_3d():
				continue
			if minf(WorldCoords3D.distance_xz(mark.global_position, left), WorldCoords3D.distance_xz(mark.global_position, right)) < 1.32:
				clear = false
				break
		if clear:
			return angle
	return 0.43


func seek(left: float) -> void:
	var age := _span - left
	for fog in _fog:
		fog.set_instance_shader_parameter(&"haze_age", age)
		fog.set_instance_shader_parameter(&"haze_left", left)
	for flag in _counts:
		if left <= 0.0:
			flag.hide()
		else:
			flag.set_instance_shader_parameter(&"opacity", 0.55 + 0.45 * smoothstep(0.0, 0.28, left))


func graze(target: Vector3, origin: Vector3, left: int) -> void:
	_counts[left].hide()
	# 역방향으로 연막 경계와 만나는 곳에만 가느다란 실밥을 남긴다.
	var toward := (origin - target).slide(Y).normalized()
	var diff := (target - global_position).slide(Y)
	var along := diff.dot(toward)
	var travel := sqrt(maxf(0.0, _radius * _radius - diff.length_squared() + along * along)) - along
	var p := target + toward * maxf(0.0, travel) + Y * 0.98
	Geo.play(self, _spiral, &"SmokeGraze", p, Geo.flat(toward), FADE, 0.0, 0.65)
	var curl := Geo.make(self, _curl, &"SmokeThread", p, Geo.flat(toward))
	var tw := curl.create_tween()
	tw.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(_turn_thread.bind(curl, p, toward), 0.0, 1.0, FADE - 0.018)
	tw.tween_callback(curl.queue_free)
	var audio := get_node_or_null(^"/root/AudioManager")
	if audio != null:
		audio.play_sfx(rustle(), -5.5)


static func _turn_thread(t: float, curl: MeshInstance3D, p: Vector3, incoming: Vector3) -> void:
	curl.global_position = p - incoming * t * 0.43 + Y * t * 0.5
	curl.basis = Geo.flat(incoming) * Basis(X, 2.1 * t)
	curl.scale = Vector3.ONE * (0.7 + 0.4 * smoothstep(0.0, 0.43, t))
	curl.set_instance_shader_parameter(&"opacity", 1.0 - smoothstep(0.38, 1.0, t))


## 짧은 마찰 두 번. 전투의 난수열과 분리한 고정 음원이다.
static func rustle() -> AudioStreamWAV:
	if _rustle != null:
		return _rustle
	var rng := RandomNumberGenerator.new()
	rng.seed = 3717
	var rate := 24000
	var samples := PackedByteArray()
	samples.resize(roundi(0.194 * rate) * 2)
	var coarse := 0.0
	var fine := 0.0
	for i in samples.size() >> 1:
		var t := float(i) / rate
		var v := rng.randf_range(-1.0, 1.0)
		coarse += 0.13 * (v - coarse)
		fine += (0.74 - 2.2 * t) * (v - fine)
		var nap := 0.78 + 0.22 * sin(TAU * (102.0 - 112.0 * t) * t)
		var flick := exp(-pow((t - 0.034) * 39.0, 2.0)) + 0.63 * exp(-pow((t - 0.098) * 26.0, 2.0))
		var envelope := smoothstep(0.0, 0.009, t) * (1.0 - smoothstep(0.13, 0.19, t))
		samples.encode_s16(i * 2, roundi(28800.0 * tanh(2.12 * (fine - coarse) * nap * flick) * envelope))
	_rustle = AudioStreamWAV.new()
	_rustle.mix_rate = rate
	_rustle.format = AudioStreamWAV.FORMAT_16_BITS
	_rustle.data = samples
	_rustle.resource_name = "LowSmokeRustle"
	return _rustle
