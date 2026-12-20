extends RefCounted

## 물은 중심으로 감겨 들어가고 바람은 위로 풀린다. 원의 중앙은 유닛과 이동 방향이 보이도록 비운다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
static var _shapes := {}


## 부채꼴의 외곽과 양옆이 판정 한계다. 안쪽 물결만 앞으로 움직인다.
static func sector(parent: Node, origin: Vector3, dir: Vector3, reach: float, angle: float, form: float, element: String) -> void:
	if dir.is_zero_approx():
		return
	var key := element + "_sector_" + str(angle)
	if not _shapes.has(key):
		var p: Array = Contact.COLORS.get(element, Contact.COLORS.water)
		var g := Geo.new()
		var half := deg_to_rad(angle) * 0.5
		g.arc(0.993, 0.047, -half, half * 2.0, Color(p[1], 0.38), Color(p[2], 0.87), 0, -1, 0, false)
		for sign_z in [-1.0, 1.0]:
			var edge := Vector3(cos(half), 0.0, sin(half) * sign_z)
			g.shard(edge * 0.12, edge, edge.cross(Y) * 0.009, Color(p[1], 0.24), Color(p[2], 0.96), 0.84)
			# 끝에 박힌 짧은 결정은 양옆에서 보아도 각도를 드러낸다.
			g.shard(edge * 0.84, edge, edge.cross(Y) * 0.024, p[1], p[3], 0.7)
		for j in 3:
			for i in 33:
				var t := i / 32.0
				var a := (t * 2.0 - 1.0) * half
				var radial := X * cos(a) + Z * sin(a)
				var pos := radial * (0.07 + 0.2 * j)
				var w := radial * sin(PI * t) * 0.07
				g.motion(0.015 * j, 0.69, radial * 0.51)
				g.rail(pos - w, pos, Color(p[1], 0), Color(p[2], 0.73), Color(p[3], 0.46), i == 0, 0.91)
		if element == "earth":
			_fissures(g, p, half)
		_shapes[key] = g.bake()
	var axes := Geo.flat(dir).scaled_local(Vector3(reach, 1, reach))
	Geo.play(parent, _shapes[key], &"SkillSector", origin + Y * 0.16, axes, maxf(form, 0.12) + 0.53, 0.0, 0.38)


## 부채꼴 안에서 지면이 세 갈래로 갈라진 후 균열을 따라 암편이 솟는다.
## XZ는 반경의 비율이고, 수직 높이는 월드 단위로 고정한다.
static func _fissures(g: Geo, p: Array, half: float) -> void:
	for arm in 3:
		var a := (arm - 1.0) * half * 0.68
		var d := X * cos(a) + Z * sin(a)
		var side := d.cross(Y)
		for i in 10:
			var t := i / 9.0
			var bend := side * sin(arm * 1.9 + i * 2.56) * (0.018 + 0.031 * t)
			var at := d * (0.11 + t * 0.85) + bend + Y * 0.06
			var w := side * (0.009 + 0.026 * sin(PI * t))
			g.motion(-0.02 + 0.18 * t, 0.74)
			g.rail(at - w, at + w, p[0], p[3], p[1], i == 0)
		for i in 5:
			var t := i / 4.0
			var base := d * (0.34 + t * 0.47)
			var h := 0.55 + 0.65 * sin(t * PI + arm * 0.28)
			var top := base + d * 0.075 + Y * h
			g.motion(t * 0.18, 0.62, d * 0.057 + Y * (h * 1.45), h * 2.8)
			g.shard(base, top, d * 0.055, p[0], p[2], 0.31)
			g.shard(base, top, side * 0.044, p[1], p[3], 0.42)
			g.motion(t * 0.18 + 0.035, 0.65, d * 0.09 + Y * 2.28, 2.5)
			g.glow(top, d * 0.08, Y * 0.49, p[2])


## 관통 범위 양 끝은 고정하고 가운데 물살이 흘러가는 방향을 보인다.
static func channel(parent: Node, origin: Vector3, dir: Vector3, length: float, width: float, element: String) -> void:
	if dir.is_zero_approx():
		return
	var key := element + "_line"
	if not _shapes.has(key):
		var p: Array = Contact.COLORS.get(element, Contact.COLORS.water)
		var g := Geo.new()
		for side in [-1.0, 1.0]:
			var edge: Vector3 = Z * side
			for i in 31:
				var t := i / 30.0
				var pos := X * t + edge * 0.5
				var k := sin(PI * t)
				g.rail(pos - edge * 0.145, pos, Color(p[1], 0), Color(p[2], 0.19 + k * 0.64), Color(p[1], 0.45), i == 0, 0.88)
			for j in 3:
				var base := 0.06 + 0.25 * j
				g.motion(j * 0.043, 0.8, X * 0.24)
				for i in 21:
					var t := i / 20.0
					var spine := X * (base + t * 0.19) + edge * (0.25 + 0.1 * sin(t * TAU + j))
					var w := edge * 0.028 * sin(PI * t)
					g.rail(spine - w, spine + w, Color(p[1], 0.1), p[3], p[2], i == 0)
			g.motion()
			g.shard(X * 0.925 + edge * 0.32, X, X * 0.014, p[1], p[3])
		_shapes[key] = g.bake()
	var axes := Geo.flat(dir).scaled_local(Vector3(length, 1, width))
	Geo.play(parent, _shapes[key], &"WaterChannel", origin + Y * 0.15, axes, 0.72, 0.0, 0.31)


## 예고의 윤곽과 방향 화살표를 파도가 지나가는 지면에 고정한다.
static func wave_zone(parent: Node, start: Vector3, forward: Vector3, length: float, width: float, duration: float) -> void:
	if not _shapes.has("wave_zone"):
		var g := Geo.new()
		var corners := [-Z * 0.5, Z * 0.5, X + Z * 0.5, X - Z * 0.5]
		var pale := Color("8ceff3ad")
		var rim := Color("409ba9aa")
		var pool := Color("227b9a19")
		g.quad(corners[0], corners[1], corners[2], corners[3], pool, pool, pool, pool)
		for i in corners.size():
			var a: Vector3 = corners[i]
			var b: Vector3 = corners[(i + 1) % corners.size()]
			g.shard(a, b, (b - a).cross(Y) * 0.014, rim, pale, 0.55)
		for lane in [-0.25, 0.0, 0.25]:
			var tip: Vector3 = X * 0.72 + Z * lane
			for flank in [-1.0, 1.0]:
				g.shard(tip - X * 0.13 + Z * (flank * 0.065), tip, Z * 0.011, rim, pale)
		_shapes["wave_zone"] = g.bake()
	var axes := Geo.flat(forward).scaled_local(Vector3(length, 1.0, width))
	Geo.play(parent, _shapes["wave_zone"], &"TidalWaveBoundary", start + Y * 0.11, axes, duration + 0.12, 0.0, 0.78)


static func wave_profile(across: float, sweep: float) -> Vector2:
	var edge := 1.0 - pow(absf(across), 3.0)
	var pulse := 0.86 + 0.19 * sin(across * 8.6) + 0.09 * cos(across * 18.9)
	var setback := -sweep * across * across + edge * (0.18 * sin(across * 8.6) + 0.12 * cos(across * 15.7))
	return Vector2(setback, edge * pulse)


## 파도 앞부분에 포말을 붙여 진행 방향을 읽을 수 있게 한다.
static func foam(wave: MeshInstance3D, half_width: float, sweep: float, travel: float) -> void:
	var key := "foam_" + str(half_width) + "_" + str(sweep)
	if not _shapes.has(key):
		var p: Array = Contact.COLORS.water
		var g := Geo.new()
		for i in 57:
			var t := i / 56.0
			var s := 2.0 * t - 1.0
			var k := 1.0 - pow(absf(s), 3.0)
			var profile := wave_profile(s, sweep)
			var crest := X * (s * half_width) + Y * (profile.y * 2.64) + Z * (profile.x - 0.15)
			var cap := k * (0.32 + 0.68 * smoothstep(-0.22, 0.65, sin(25.0 * t + cos(t * 21.13))))
			g.rail(crest - Y * 0.49, crest + Y * 0.18, Color(p[1], 0), Color(p[2], cap), Color(p[3], cap), i == 0, 0.76)
		for i in 48:
			var s := (i + 0.5) / 24.0 - 1.0
			var profile := wave_profile(s, sweep)
			var pos := X * (s * half_width) + Y * (profile.y * 2.38) + Z * (profile.x - 0.25)
			var r := 0.18 + 0.10 * sin(i * 10.7)
			var lift := Y * (1.6 + 0.82 * sin(2.35 * i)) + X * s * 0.63 + Z * 0.91
			g.motion(0.04 + 0.065 * (i % 6), 0.63, lift, 2.04)
			g.shard(pos - Z * 0.27, pos + Y * (r * 1.35) + Z * 0.18, X * r, p[2], p[3])
		_shapes[key] = g.bake()
	Geo.play(wave, _shapes[key], &"SeaFoam", wave.global_position, wave.global_basis, travel + 0.24, 0.0, 0.64)


static func spiral(parent: Node, center: Vector3, radius: float, form: String, delay := 0.0) -> void:
	var funnel := form == "funnel"
	var water := form == "pool"
	if not _shapes.has(form):
		_shapes[form] = _spiral_mesh(funnel, water)
	var duration := 1.25 if water or funnel else 0.64
	var size := Vector3(radius, radius, radius)
	var mi := Geo.play(parent, _shapes[form], &"WaterSpiral" if water else &"WindSpiral",
			center + Y * 0.22, Basis.IDENTITY, duration, delay, 0.48)
	var tw := mi.create_tween()
	mi.scale = size * Vector3(0.68 if water else 0.22, 0.05, 0.68 if water else 0.22)
	if delay > 0:
		tw.tween_interval(delay)
	tw.tween_property(mi, "scale", size, duration * 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", size * Vector3(0.42, 0.45, 0.42) if water else size * Vector3(1.02, 1.15, 1.02), duration * 0.74)
	var spin := mi.create_tween()
	if delay > 0:
		spin.tween_interval(delay)
	spin.tween_property(mi, "rotation:y", -TAU * (1.46 if water else 1.8), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func _spiral_mesh(funnel: bool, water: bool) -> ArrayMesh:
	var p: Array = Contact.COLORS.water if water else Contact.COLORS.wind
	var g := Geo.new()
	if water:
		# 바깥 거품에서 안쪽으로 굽어드는 물살은 조금씩 높이를 달리한다.
		for i in 3:
			var a := i * TAU / 3
			g.arc(0.99, 0.085, a, 1.84, p[1], p[3], 0.055, 0.94, 0.02)
			g.arc(0.93, 0.25, a + 0.13, 3.6, p[0], p[1], 0.12, 0.27, 0.04)
			g.arc(0.92, 0.09, a + 0.2, 3.54, p[1], p[3], 0.13, 0.27, 0.05, true, 0.36)
			g.arc(0.71, 0.045, a + 0.44, 2.5, p[1], p[2], 0.07, 0.22, 0.09)
	elif funnel:
		for i in 3:
			var a := i * TAU / 3
			g.arc(0.11, 0.215, a, TAU * 1.26, Color(p[1], 0.56), Color(p[2], 0.9), 2.65, 0.98, 0.0, true, 1.24)
			g.arc(0.12, 0.06, a + 0.24, TAU * 1.17, p[1], p[3], 2.65, 1.0, 0.1, true, 1.16)
			g.arc(0.21, 0.16, a - 0.72, 4.85, p[1], p[2], 1.08, 0.71, 0.12, true, 0.4)
	else:
		for i in 4:
			var a := i * TAU / 4
			g.arc(1.0, 0.22, a, 2.36, p[1], p[3], 0.28, 0.39, 0.04)
			g.arc(0.91, 0.065, a, 2.45, p[1], p[2], 0.3, 0.62, 0.18)
	for i in 38:
		var a := 2.4 * i
		var d := X * cos(a) + Z * sin(a)
		var h := i / 38.0
		var r := 0.45 + 0.52 * h
		var pos := d * r + Y * (h * 2.25 if funnel else 0.15)
		g.motion(0.24 * sin(a) + 0.1, 0.64 + h * 0.24, Y * (0.22 + h * 0.34) - d * 0.09, 0.42 if water else 0.0)
		if water:
			g.glow(pos, d * 0.048, Y * 0.062, p[3])
		else:
			g.shard(pos, pos + d.cross(Y) * 0.17 + Y * 0.08, (d + Y) * 0.025, p[1], p[3])
	return g.bake()


static func geyser(parent: Node, pos: Vector3) -> void:
	if not _shapes.has("geyser"):
		var g := Geo.new()
		var p: Array = Contact.COLORS.water
		for j in 7:
			var a := TAU * j / 7
			var d := Vector3(cos(a), 0, sin(a))
			for i in 17:
				var t := i / 16.0
				var side := d.cross(Y)
				var core := d * (0.82 - sin(t * PI) * 0.38 + 1.26 * pow(t, 4)) + Y * (6.6 + cos(a * 2.0)) * sin(t * 1.86)
				var w := 0.62 * (1.0 - t * t)
				g.rail(core - side * w, core + side * w, Color(p[0], 0.12), p[2], Color(p[1], 0.78), i == 0, 0.34)
			for i in 4:
				var point := Y * 5.8 + d * (0.61 + 0.17 * i)
				g.motion(i * 0.06, 0.75, Y * (1.1 + i * 0.6) + d * (1.3 + 0.32 * i), 5.6)
				g.glow(point, d * 0.37, Y * 0.44, p[3])
			g.motion()
		# 수면에서는 바깥으로 번지고 물기둥에서는 위로 감기는 포말.
		for i in 2:
			var offset := i * PI
			g.arc(1.06, 0.52, offset, PI * 2.9, Color(p[1], 0.18), Color(p[3], 0.92), 5.86, 0.88, 0.16, true, 1.15)
			g.arc(1.02, 0.18, offset - 0.27, PI * 2.53, p[1], p[2], 5.64, 0.91, 0.06, true, 1.25)
			for j in 29:
				var t := j / 28.0
				var a := t * TAU + offset
				var radial := Vector3(cos(a), 0, sin(a))
				var center := radial * 0.96 + Y * 0.24
				var w := radial * 0.62 * sin(PI * t)
				g.motion(i * 0.27 - 0.04, 0.7, radial * 2.09)
				g.rail(center - w, center, Color(p[1], 0.0), p[2], p[3], j == 0, 0.85)
			g.motion()
		_shapes.geyser = g.bake()
	var mi := Geo.play(parent, _shapes.geyser, &"Geyser", pos, Basis.IDENTITY, 0.93, 0.0, 0.34)
	mi.scale = Vector3(0.7, 0.04, 0.7)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE, 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale", Vector3(1.45, 0.35, 1.45), 0.74)
	mi.create_tween().tween_property(mi, "rotation:y", 1.6, 0.9)


## 부채꼴 판정 안에 바람 결 또는 물줄기를 뻗는다.
static func fan(parent: Node, origin: Vector3, dir: Vector3, reach: float, angle: float, water: bool, travel: float) -> void:
	var key := "spray" if water else "gust"
	if not _shapes.has(key):
		var g := Geo.new()
		var p: Array = Contact.COLORS.water if water else Contact.COLORS.wind
		for j in 7:
			var t := (j - 3) / 3.0
			var edge := Z * t
			for i in 22:
				var u := i / 21.0
				var r := u * 0.92 + 0.08
				var at := X * (r - r * t * t * 0.16) + edge * r + Y * (0.12 + 0.14 * sin((u + t) * 4.4))
				var w := (Y + Z * (0.37 if j % 2 else -0.37)) * sin(PI * u) * 0.049
				g.rail(at - w, at + w, Color(p[1], 0), Color(p[3], 0.89), Color(p[1], 0.55), i == 0)
			for i in 5:
				var pos := (X + edge) * (0.14 + 0.08 * i) + Y * 0.18
				g.motion(i * 0.052 - 0.06, 0.76, (X + edge) * 0.44 + Y * (0.24 + 0.12 * cos(j * 1.32)), 0.41)
				g.shard(pos, pos + X * 0.12, Y * 0.024, p[1], p[3])
			g.motion()
		_shapes[key] = g.bake()
	var axes := Geo.flat(dir)
	var width := reach * sin(deg_to_rad(angle * 0.5))
	var size := Vector3(reach, reach, width)
	var mi := Geo.play(parent, _shapes[key], &"Spray" if water else &"Gust", origin + Y * 1.1, axes, travel + 0.33, 0.0, 0.28)
	mi.scale = size * Vector3(0.09, 0.34, 0.1)
	mi.create_tween().tween_property(mi, "scale", size, travel).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
