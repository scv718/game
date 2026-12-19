extends RefCounted

## 번개 채널은 길이만 늘리고 두께는 유지한다. 본줄기와 갈라지는 잔가지가 한 메시다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
static var _bolts := {}


static func arc(parent: Node, from: Vector3, to: Vector3, variant := 0, delay := 0.0, width := 1.0) -> void:
	var span := to - from
	var length := span.length()
	if length < 0.01:
		return
	var key := posmod(variant, 7)
	if not _bolts.has(key):
		_bolts[key] = _shape(key)
	var spread := clampf(length / 8.0, 0.48, 1.0) * width
	var axes := Geo.along(span, Geo.view(parent)).scaled_local(Vector3(length, spread, spread))
	Geo.play(parent, _bolts[key], &"ForkLightning", from, axes, 0.34, delay, 0.92)


static func _shape(variant: int) -> ArrayMesh:
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 280 + 177 * variant
	var pts := [Vector3.ZERO]
	for i in range(1, 12):
		var t := i / 12.0
		var side := 1.0 if i % 2 == 0 else -1.0
		var bend := sin(t * TAU + variant) * 0.49 + side * rng.randf_range(0.09, 0.62)
		pts.append(Vector3(t + rng.randf_range(-0.034, 0.034), bend, rng.randf_range(-0.16, 0.16)))
	pts.append(X)
	var p: Array = Contact.COLORS.lightning
	for i in [3, 6, 9]:
		var start: Vector3 = pts[i]
		var s := 1.0 if start.y > 0.0 else -1.0
		for j in 5:
			var t := j / 4.0
			var point := start + X * (0.22 * t) + Y * (s * t * (1.17 + 0.25 * sin(j * 4.3)))
			var half := Y * 0.092 * (1.0 - t)
			g.motion(0.015, 0.64)
			g.rail(point - half, point + half, Color(p[1], 0.4), p[3], p[1], j == 0)
	for j in 3:
		for i in pts.size():
			var at: Vector3 = pts[i]
			var half: Vector3 = Y * [0.52, 0.24, 0.095][j] * (0.82 + 0.21 * cos(3.5 * i))
			g.motion(-0.06 + j * 0.013, 1.0 - j * 0.11)
			var edge := Color(p[1], 0.0) if j == 0 else Color(p[j], 0.95)
			var core := Color(p[1], 0.76) if j == 0 else Color(p[3])
			g.rail(at - half, at + half, edge, core, edge, i == 0)
	# 첫 섬광이 사그라들 때 짧은 잔류 전류가 같은 경로를 따른다.
	for i in pts.size():
		var at: Vector3 = pts[i]
		g.motion(0.48, 0.41)
		g.rail(at - Y * 0.063, at + Y * 0.063, p[1], p[3], p[1], i == 0)
	return g.bake()


static func chain(parent: Node, from: Vector3, targets: Array) -> void:
	# 인접한 두 적이 겹쳐도 잇는 줄기를 볼 수 있도록 몸통 표면에서 조금 띄운다.
	var bias := Geo.view(parent).z * 1.38
	for i in targets.size():
		var at := Contact.body(targets[i]) + bias
		arc(parent, from, at, i, i * 0.035, 1.0 if i == 0 else 1.18)
		Contact.burst(parent, at, "lightning", 0.75 if i == 0 else 0.55, i * 0.035)
		from = at
