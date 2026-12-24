extends RefCounted

## 번개 채널은 길이만 늘리고 두께는 유지한다. 본줄기와 갈라지는 잔가지가 한 메시다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Chain := preload("res://scripts/vfx/skill_chain.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
static var _bolts := {}


static func arc(parent: Node, from: Vector3, to: Vector3, variant := 0, delay := 0.0, width := 1.0, seconds := 0.34) -> void:
	var span := to - from
	var length := span.length()
	if length < 0.01:
		return
	var key := posmod(variant, 7)
	if not _bolts.has(key):
		_bolts[key] = _shape(key)
	var spread := clampf(length / 8.0, 0.48, 1.0) * width
	var axes := Geo.along(span, Geo.view(parent)).scaled_local(Vector3(length, spread, spread))
	Geo.play(parent, _bolts[key], &"ForkLightning", from, axes, seconds, delay, 0.92)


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
	# 2026-12-23: 굵은 보라 관처럼 보이지 않게 하얀 심 + 연보라 엷은 번짐. 심이 먼저 길을 따라 그어진다.
	for i in [3, 6, 9]:
		var start: Vector3 = pts[i]
		var s := 1.0 if start.y > 0.0 else -1.0
		for j in 5:
			var t := j / 4.0
			var point := start + X * (0.22 * t) + Y * (s * t * (1.17 + 0.25 * sin(j * 4.3)))
			var half := Y * 0.075 * (1.0 - t)
			g.motion(0.04 + i * 0.006, 0.6)
			g.rail(point - half, point + half, Color(p[2], 0.5), p[3], Color(p[2], 0.5), j == 0)
	for j in 3:
		for i in pts.size():
			var at: Vector3 = pts[i]
			var half: Vector3 = Y * [0.95, 0.42, 0.2][j] * (0.86 + 0.16 * cos(3.5 * i))
			g.motion(-0.04 + i * 0.008 + j * 0.01, 1.0 - j * 0.12)
			var edge: Color = [Color(p[2], 0.0), Color(p[2], 0.0), Color(p[3], 0.9)][j]
			var core: Color = [Color(p[2], 0.3), Color(p[3], 0.85), p[3]][j]
			g.rail(at - half, at + half, edge, core, edge, i == 0)
	# 첫 섬광이 사그라들 때 가는 잔류 전류가 같은 경로를 따른다.
	for i in pts.size():
		var at: Vector3 = pts[i]
		g.motion(0.48, 0.41)
		g.rail(at - Y * 0.09, at + Y * 0.09, Color(p[2], 0.2), p[3], Color(p[2], 0.2), i == 0)
	return g.bake()


## 적에서 적으로 차례로 건너간다. 피해는 시전 순간 그대로이고 보이는 것만 HOP 간격으로 늦춘다.
const HOP := 0.06


static func chain(parent: Node, from: Vector3, targets: Array, caster: Node3D = null) -> void:
	if not ElementSkills3D.PRO.legacy:  # 2026-12-25 한 명씩 튀는 굵은 번개(skill_chain.gd)
		Chain.play(parent, from, targets, caster)
		return
	# 인접한 두 적이 겹쳐도 잇는 줄기를 볼 수 있도록 몸통 표면에서 조금 띄운다.
	for i in targets.size():
		var at := Contact.impact(targets[i], 3.0, 1.38)
		var delay := i * HOP
		var width := 1.0 if i == 0 else 1.18
		arc(parent, from, at, i, delay, width, 0.42)
		# 같은 자리에 다른 모양으로 한 번 더 내리쳐 깜빡이는 전류처럼 보이게 한다.
		arc(parent, from, at, i + 3, delay + 0.08, width * 0.75, 0.26)
		Contact.burst(parent, at, "lightning", 0.85, delay)
		_crackle(parent, at, i, delay + 0.1)
		if i > 0:  # 첫 적은 스킬 정의의 light가 이미 밝힌다.
			_flash(parent, at, delay)
		from = at


## 맞은 몸에 0.3초쯤 남는 짧은 전기 두 가닥.
static func _crackle(parent: Node, at: Vector3, n: int, delay: float) -> void:
	var view := Geo.view(parent)
	for k in 2:
		var a := TAU * (0.13 + 0.37 * k + 0.21 * n)
		var reach := (view.x * cos(a) + view.y * sin(a)) * (1.3 + 0.3 * k)
		arc(parent, at - reach * 0.35, at + reach, n + 5 + k, delay + k * 0.07, 0.42, 0.3)


## 맞는 순간 땅과 몸을 잠깐 물들이는 작은 빛. 여럿이 겹쳐도 화면이 하얗게 덮이지 않을 만큼만.
static func _flash(parent: Node, at: Vector3, delay: float) -> void:
	var light := OmniLight3D.new()
	light.name = &"ChainFlash"
	light.light_color = Color("c9b2ff")
	light.omni_range = 4.5
	light.light_energy = 0.0
	light.shadow_enabled = false
	parent.add_child(light)
	light.global_position = at
	var tw := light.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(light, "light_energy", 2.6, 0.03)
	tw.tween_property(light, "light_energy", 0.0, 0.2)
	tw.tween_callback(light.queue_free)
