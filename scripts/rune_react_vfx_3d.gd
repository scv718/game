extends RefCounted

## 스킬 반응 24가지와 새 룬 10종의 그림. 밤 전투와 던전 전투창이 함께 쓴다.
## 규칙(SPEC 4-3): 스킬 한 번에 그림 하나, 몸·번짐·아군 그림은 0.6초 안, 땅에 남는 것은 GROUND(ground가 그린다), 색은 스킬 색과 룬 원소 색 둘.
## 납작한 획은 카메라를 보게 놓지 않으면 옆면만 보여 사라진다(Geo.view). 몸에 묻히지 않게 카메라 쪽으로 당겨 그린다(_ahead).
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Lightning := preload("res://scripts/vfx/skill_lightning.gd")
const Marks := preload("res://scripts/rune_marks_3d.gd")
const Config := preload("res://scripts/rune_config_3d.gd")
const Echo := preload("res://scripts/vfx/skill_shadow_decoy.gd")
const MIRAGE := preload("res://shaders/rune_mirage.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
## 땅에 남는 그림. lay(밤)와 던전 무대가 ground를 부른다.
const GROUND := ["ef", "cloud", "storm", "typhoon", "lightning+a", "fire+a", "water+f", "water+e", "ice+a", "ice+e", "wind+f", "wind+e", "earth+f"]
const STONE := [Color("4a3d33"), Color("8b7355"), Color("c9a878"), Color("f0dcb4")]
const IRON := [Color("17161f"), Color("3a3748"), Color("8d7bd0"), Color("e6dcff")]
const STEAM := [Color("9fb4c4"), Color("d5e2ea"), Color("f2f8fb"), Color("ffffff")]
const DUST := [Color("8a6530"), Color("c79a50"), Color("ecca86"), Color("fff0c8")]
const MUD := [Color("3b2a1c"), Color("6b4c30"), Color("9a7650"), Color("cfae82")]
const GLOOM := [Color("23283a"), Color("414a62"), Color("6b7793"), Color("a8b4cc")]
const SNOW := [Color("8fb4d8"), Color("cfe4f6"), Color("f3faff"), Color("ffffff")]
const BLAST := [Color("c8481c"), Color("ff8a2c"), Color("ffd88a"), Color("ffffff")]
const ASH := [Color("120d12"), Color("2a1c22"), Color("5a2a2e"), Color("ff4a3a")]
static var _meshes := {}


static func seconds_of(id: String) -> float:
	var n: Dictionary = Config.RUNES[id] if Config.RUNES.has(id) else Config.REACTIONS[id]
	return float(n.sec)


static func _mesh(key: String, draw: Callable) -> ArrayMesh:
	if not _meshes.has(key):
		var g := Geo.new()
		draw.call(g)
		_meshes[key] = g.bake()
	return _meshes[key]


static func _tall(unit: Node3D) -> float:
	return Runes3D.Combat.Vfx._height(unit)


## 화면 자리는 그대로, 카메라 쪽으로 당긴 자리.
static func _ahead(parent: Node, at: Vector3, distance := 5.0) -> Vector3:
	return at + Geo.view(parent).z * distance


static func _ring(i: int, count: int) -> Vector3:
	var a := TAU * i / count
	return X * cos(a) + Z * sin(a)


## 한 번 부푸는 덩어리(폭발·김·먼지). flat이 작을수록 낮게 퍼진다.
static func _puff(parent: Node, at: Vector3, radius: float, key: String, p: Array, seconds: float, delay := 0.0, flat := 1.0) -> void:
	var mesh := _mesh("puff_" + key, func(g: Geo):
		for i in 22:
			var a := 2.4 * i
			var d := X * cos(a) + Y * sin(a)
			g.motion(-0.05 + 0.006 * i, 1.0, d * (0.55 + 0.02 * i))
			g.glow(d * 0.25, X * 0.34, Y * 0.34, Color(p[1 + i % 2], 0.8))
		for i in 12:
			var d := X * cos(i * 0.55) + Y * sin(i * 0.55)
			g.motion(-0.04, 0.7, d * 0.75)
			g.shard(d * 0.15, d * 0.5, d.cross(Z) * 0.05, p[1], p[3])
		g.motion(-0.1, 0.55)
		g.glow(O, X * 0.6, Y * 0.6, p[3]))
	var axes := Geo.view(parent).scaled_local(Vector3(radius, radius * flat, radius)) * 1.0
	Geo.play(parent, mesh, &"RunePuff", _ahead(parent, at + Y * radius * 0.45 * flat), axes, seconds, delay, 0.75)


## 바닥의 웅덩이. colors = 가장자리, 속, 가운데, 밝은 결.
static func _pool(parent: Node, at: Vector3, radius: float, key: String, p: Array, seconds: float, alpha := 0.85, bubbles := true) -> void:
	var mesh := _mesh("pool_%s_%.1f" % [key, seconds], func(g: Geo):
		for i in 36:
			var a := TAU * i / 36.0
			var b := TAU * (i + 1) / 36.0
			var ra := (0.94 + 0.05 * sin(a * 5.0)) * (X * cos(a) + Z * sin(a))
			var rb := (0.94 + 0.05 * sin(b * 5.0)) * (X * cos(b) + Z * sin(b))
			g.quad(O, ra * 0.8, rb * 0.8, O, Color(p[2], alpha), Color(p[1], alpha), Color(p[1], alpha), Color(p[2], alpha))
			g.quad(ra * 0.8, ra, rb, rb * 0.8, Color(p[1], alpha), Color(p[0], 0.0), Color(p[0], 0.0), Color(p[1], alpha))
		for i in 3:
			g.arc(0.3 + 0.2 * i, 0.07, i * 2.1, 4.4, p[1], p[3], 0.0, -1.0, 0.02))
	var pool := Geo.play(parent, mesh, &"RunePool", at + Y * 0.17, Geo.flat(Geo.view(parent).x).scaled(Vector3.ONE * radius), seconds, 0.0, 0.85)
	var full := pool.scale
	pool.scale = full * Vector3(0.3, 1, 0.3)
	pool.create_tween().tween_property(pool, "scale", full, 0.2)
	if bubbles:
		_spray(parent, at, radius, key, p, seconds, 1.0)


## 땅에서 계속 튀어 오르는 방울.
static func _spray(parent: Node, at: Vector3, radius: float, key: String, p: Array, seconds: float, height: float, falling := true) -> void:
	var life := 0.45 / seconds
	var mesh := _mesh("spray_%s_%.1f_%.1f" % [key, seconds, height], func(g: Geo):
		for i in int(16 * seconds):
			var side := sin(i * 2.4)
			var base := X * side * 0.85 + Y * 0.3 * cos(i * 1.7)
			g.motion((1.0 - life) * i / (16.0 * seconds), life, Y * height * (0.7 + 0.3 * cos(i)) + X * side * 0.12, height * 0.8 if falling else 0.0)
			g.glow(base, X * 0.15, Y * 0.17, p[2])
			g.shard(base - Y * 0.1, base + Y * 0.14, X * 0.08, p[1], p[3]))
	Geo.play(parent, mesh, &"RuneSpray", _ahead(parent, at), Geo.view(parent).scaled(Vector3.ONE * radius), seconds, 0.0, 0.9)


## 서서 도는 회오리. wide가 크면 낮고 넓다.
static func _whirl(parent: Node, at: Vector3, radius: float, height: float, key: String, p: Array, seconds: float, bits: Array, foot := 0.35) -> Node3D:
	var mesh := _mesh("whirl_" + key, func(g: Geo):
		for i in 4:
			var a := i * TAU / 4.0
			g.arc(foot, 0.2, a, TAU * 1.15, Color(p[1], 0.6), Color(p[2], 0.9), 1.0, 1.0, 0.0, true, 1.1)
			g.arc(foot + 0.05, 0.07, a + 0.3, TAU * 1.05, p[1], p[3], 1.0, 1.0, 0.03, true, 1.1)
		for i in 26:
			var h := i / 26.0
			var d := _ring(i * 7, 26)
			var r := lerpf(foot, 1.0, h) * 1.02
			g.shard(d * r + Y * h, d * r + d.cross(Y) * 0.3 + Y * (h + 0.05), (d * 0.5 + Y) * 0.05, bits[0], bits[1]))
	var storm := Geo.play(parent, mesh, &"RuneWhirl", at + Y * 0.2, Basis.IDENTITY.scaled(Vector3(radius, height, radius)), seconds, 0.0, 0.88)
	var full := storm.scale
	storm.scale = full * Vector3(0.3, 0.1, 0.3)
	storm.create_tween().tween_property(storm, "scale", full, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	storm.create_tween().tween_property(storm, "rotation:y", -TAU * seconds * 1.1, seconds)
	return storm


## 떠 있는 구름. rain이면 비가 내린다.
static func _cloud(parent: Node, at: Vector3, radius: float, up: float, key: String, p: Array, seconds: float, rain: bool) -> void:
	var mesh := _mesh("cloud_" + key, func(g: Geo):
		# 뭉게구름 덩이 일곱: 어두운 배, 그 위에 밝은 등
		var lumps := [[-0.82, 0.0, 0.3], [0.86, -0.02, 0.28], [-0.46, 0.17, 0.4], [0.52, 0.14, 0.38], [0.02, 0.3, 0.48], [-0.24, -0.02, 0.42], [0.28, -0.03, 0.42]]
		for layer in 3:
			for l in lumps:
				var spot: Vector3 = X * l[0] + Y * l[1]
				for k in 3 if layer == 0 else 2:
					g.glow(spot + Y * l[2] * [0.0, 0.2, 0.42][layer] - X * l[2] * 0.12 * layer, X * l[2] * [1.25, 0.85, 0.5][layer], Y * l[2] * [0.95, 0.62, 0.34][layer], Color(p[layer], 0.95)))
	var top := _ahead(parent, at + Y * up, 7.0)
	var cloud := Geo.play(parent, mesh, &"RuneCloud", top, Geo.view(parent).scaled(Vector3.ONE * radius), seconds, 0.0, 0.88)
	var drift := cloud.create_tween().set_loops()
	drift.tween_property(cloud, "position:y", cloud.position.y + 0.35, 0.9).set_trans(Tween.TRANS_SINE)
	drift.tween_property(cloud, "position:y", cloud.position.y, 0.9).set_trans(Tween.TRANS_SINE)
	var shade := _mesh("shade", func(g: Geo):
		for i in 28:
			var a := _ring(i, 28)
			var b := _ring(i + 1, 28)
			g.quad(O, a * 0.7, b * 0.7, O, Color(0.04, 0.05, 0.12, 0.5), Color(0.04, 0.05, 0.12, 0.42), Color(0.04, 0.05, 0.12, 0.42), Color(0.04, 0.05, 0.12, 0.5))
			g.quad(a * 0.7, a, b, b * 0.7, Color(0.04, 0.05, 0.12, 0.42), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0.04, 0.05, 0.12, 0.42)))
	Geo.play(parent, shade, &"RuneShade", at + Y * 0.14, Basis.IDENTITY.scaled(Vector3(radius, 1, radius)), seconds, 0.0, 0.88)
	if rain:
		_rain(parent, at, radius, up, seconds, 34)


static func _rain(parent: Node, at: Vector3, radius: float, up: float, seconds: float, per_second: int) -> void:
	var life := 0.32 / seconds
	var p: Array = Contact.COLORS.water
	var mesh := _mesh("rain_%.1f_%d" % [seconds, per_second], func(g: Geo):
		for i in int(per_second * seconds):
			var side := sin(i * 2.4) * 0.9
			g.motion((1.0 - life) * i / (per_second * seconds) - 0.01, life, -Y * (0.85 + 0.15 * cos(i)))
			g.shard(X * side + Y * 0.02, X * side + Y * 0.2, X * 0.012, p[2], p[3], 0.3))
	var view := Geo.view(parent)
	Geo.play(parent, mesh, &"RuneRain", _ahead(parent, at + Y * up, 6.0), Basis(view.x * radius, view.y * up, view.z), seconds, 0.0, 0.9)


## 땅을 훑고 가는 물결 하나(물, 젖은 흙, 눈).
static func _wave(parent: Node, from: Vector3, dir: Vector3, length: float, width: float, height: float, key: String, p: Array, seconds: float, delay := 0.0) -> void:
	var mesh := _mesh("wave_" + key, func(g: Geo):
		for layer in 3:
			for i in 21:
				var t := i / 10.0 - 1.0
				var k := cos(t * PI * 0.5)
				var base := Z * t * 0.5 - X * (0.12 * t * t + 0.09 * layer)
				g.rail(base, base + Y * k * (1.0 - 0.22 * layer) + X * 0.12 * k, Color(p[layer % 2], 0.95), p[1 + layer % 2], p[3], i == 0, 0.6)
		for i in 26:
			var t := sin(i * 2.4)
			g.motion(0.028 * i, 0.3, X * 0.25 + Y * 0.5, 0.5)
			g.glow(Z * t * 0.45 + Y * 0.7, X * 0.1, Y * 0.13, p[3])
			g.shard(Z * t * 0.45 + Y * 0.6, Z * t * 0.45 + Y * 0.95, Z * 0.05, p[2], p[3]))
	var axes := Geo.flat(dir).scaled_local(Vector3(height, height, width))
	var crest := Geo.play(parent, mesh, &"RuneWave", from + Y * 0.15, axes, seconds, delay, 0.75)
	var tw := crest.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(crest, "global_position", from + dir * length + Y * 0.15, seconds).set_trans(Tween.TRANS_SINE)


## 몸을 타고 도는 짧은 획(회복·바람).
static func _rise(unit: Node3D, key: String, p: Array, seconds: float) -> void:
	var mesh := _mesh("rise_" + key, func(g: Geo):
		for i in 18:
			var side := sin(i * 2.4) * 1.7
			g.motion(0.03 * i - 0.05, 0.5, Y * 3.0)
			g.glow(X * side + Y * (0.4 + 0.12 * i), X * 0.5, Y * 0.6, Color(p[2], 0.85))
			g.shard(X * side + Y * (0.2 + 0.12 * i), X * side + Y * (1.0 + 0.12 * i), X * 0.16, p[1], p[3], 0.35)
		for i in 8:
			g.motion(0.04 * i, 0.7, Y * 2.4 + X * sin(i * 1.9) * 0.6)
			g.glow(X * sin(i * 2.4) * 1.3 + Y * 1.2, X * 0.9, Y * 1.0, Color(STEAM[2], 0.3)))
	Geo.play(unit, mesh, &"RuneRise", _ahead(unit, unit.global_position, 3.0), Geo.view(unit).scaled(Vector3.ONE * _tall(unit) / 6.0), seconds, 0.0, 0.8)


## 뾰족한 덩어리들이 솟았다가 꺼진다(얼음 가시).
static func _spikes(parent: Node, at: Vector3, radius: float, count: int, tall: float, seconds: float) -> void:
	var root := Node3D.new()
	root.name = "RuneSpikes"
	parent.add_child(root)
	root.global_position = at
	for i in count:
		var r := radius * sqrt((i + 0.5) / count)
		var spot := Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * r
		var h := tall * (0.6 + 0.4 * absf(sin(i * 1.9)))
		Marks._chunk(root, "ice%d" % (i % 2), Color("9fe6ff") if i % 2 else Color("5fb4f0"), 0.42, h, 0.0, 5, spot + Y * h * 0.45, Vector3(spot.z * 0.06, i, -spot.x * 0.06), 0.55)
	root.scale = Vector3(1, 0.02, 1)
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(0.05, seconds - 0.4))
	tw.tween_property(root, "scale", Vector3(1, 0.02, 1), 0.24)
	tw.tween_callback(root.queue_free)


## 바닥을 따라 뻗는 가지(얼음, 갈라진 틈).
static func _branch(parent: Node, from: Vector3, to: Vector3, key: String, p: Array, seconds: float) -> void:
	var gap := (to - from).slide(Y)
	if gap.length() < 0.3:
		return
	var mesh := _mesh("branch_" + key, func(g: Geo):
		var last := O
		for i in 9:
			var t := (i + 1) / 9.0
			var next := X * t + Z * (0.09 * sin(i * 2.7) if i < 8 else 0.0)
			g.motion(0.35 * t - 0.12, 1.6)
			g.shard(last - X * 0.02, next + X * 0.03, (next - last).cross(Y).normalized() * 0.06, p[1], p[3])
			if i % 2 == 0:
				var twig := next + X * 0.12 + Z * (0.2 if i % 4 == 0 else -0.2)
				g.shard(next, twig, (twig - next).cross(Y).normalized() * 0.035, p[1], p[3])
			last = next)
	Geo.play(parent, mesh, &"RuneBranch", from + Y * 0.25, Geo.flat(gap).scaled(Vector3(gap.length(), 1, gap.length())), seconds, 0.0, 0.7)


## 불기둥 하나.
static func _jet(parent: Node, at: Vector3, width: float, height: float, seconds: float, delay := 0.0, p: Array = Contact.COLORS.fire) -> void:
	var mesh := _mesh("jet_" + str(p[1]), func(g: Geo):
		for i in 34:
			var side := sin(i * 2.4)
			g.motion(0.02 * i - 0.05, 0.36, Y * (1.0 + 0.3 * cos(i)) + X * side * 0.3, 0.95)   # 솟았다가 도로 떨어진다
			g.glow(X * side * 0.35 + Y * 0.1, X * 0.42, Y * 0.3, Color(p[1 + i % 2], 0.9))
			g.shard(X * side * 0.3, X * side * 0.36 + Y * 0.42, X * 0.12, p[1], p[3], 0.35))
	var view := Geo.view(parent)
	Geo.play(parent, mesh, &"RuneJet", _ahead(parent, at), Basis(view.x * width, view.y * height, view.z), seconds, delay, 0.75)


## 포물선으로 튀는 덩이.
static func _lob(parent: Node, from: Vector3, to: Vector3, seconds: float, p: Array) -> void:
	var mesh := _mesh("lob_" + str(p[1]), func(g: Geo):
		g.glow(O, X * 1.0, Y * 1.0, p[1])
		g.glow(O, X * 0.55, Y * 0.55, p[3])
		for i in 6:
			var d := X * cos(i * 1.05) + Y * sin(i * 1.05)
			g.shard(d * 0.3, d * 1.1, d.cross(Z) * 0.16, p[1], p[2]))
	var ball := Geo.play(parent, mesh, &"RuneLob", from, Geo.view(parent), seconds, 0.0, 0.95)
	ball.create_tween().tween_method(func(t: float):
		ball.global_position = from.lerp(to, t) + Y * 6.0 * 4.0 * t * (1.0 - t), 0.0, 1.0, seconds)


## 하늘에서 내리꽂히는 번개.
static func _bolt(parent: Node, foot: Vector3, n: int, delay := 0.0) -> void:
	var at := _ahead(parent, foot + Y * 1.5)
	Lightning.arc(parent, at + Geo.view(parent).y * 11.0 + Geo.view(parent).x * (1.5 - n), at, n, delay, 1.0, 0.36)
	Contact.burst(parent, at, "lightning", 0.9, delay)


## 검은 심에 붉은 테를 두른 줄기.
static func _black_bolt(parent: Node, foot: Vector3) -> void:
	var mesh := _mesh("blackbolt", func(g: Geo):
		var pts: Array = []
		for i in 11:
			pts.append(Y * (1.0 - i / 10.0) + X * (0.0 if i == 10 else 0.075 * sin(i * 2.6) * (1.0 if i % 2 else -1.4)))
		for layer in 3:
			for i in pts.size():
				var w: float = [0.115, 0.07, 0.042][layer]
				g.motion(-0.03 + i * 0.006, 1.0)
				var rim: Color = [Color("ff2a2a", 0.0), Color("ff5a44"), Color("0a0508")][layer]
				var core: Color = [Color("ff2a2a", 0.55), Color("ffb0a0"), Color("0a0508")][layer]
				g.rail(pts[i] - X * w, pts[i] + X * w, rim, core, rim, i == 0)
		for i in 4:
			var from: Vector3 = pts[2 + i * 2]
			var s := 1.0 if i % 2 else -1.0
			g.motion(0.05, 0.8)
			g.shard(from, from + X * 0.2 * s - Y * 0.13, Y * 0.018 + X * 0.012, Color("ff3a30"), Color("0a0508")))
	var view := Geo.view(parent)
	Geo.play(parent, mesh, &"RuneBlackBolt", _ahead(parent, foot, 6.0), Basis(view.x * 13.0, view.y * 13.0, view.z), 0.55, 0.05, 0.7)


## 신기루 둘레의 아지랑이.
static func shimmer(parent: Node3D, seconds: float) -> void:
	_spray(parent, parent.global_position, 2.0, "heat", [DUST[0], Color(DUST[1], 0.7), Color(DUST[2], 0.5), Color(DUST[3], 0.8)], seconds, 1.6, false)
	for child in parent.get_children():
		if child is Echo:
			_haze(child)


static func _haze(echo: Echo) -> void:
	if echo._model != null:
		for mat in echo._model._mats:
			mat.shader = MIRAGE
	if echo._sprite_mat != null:
		echo._sprite_mat.shader = MIRAGE


## 던전: 용병 옆에 서는 가짜 모습.
static func _double(parent: Node, source: Node3D, look: String, seconds: float) -> void:
	var echo := Echo.new()
	parent.add_child(echo)
	echo.add_to_group(&"skill_vfx_3d")
	echo._origin = source.global_position
	echo._goal = source.global_position + Geo.view(parent).x * 2.2 - Geo.view(parent).z.slide(Y).normalized() * -1.5
	echo._duration = seconds
	echo._dress(look)
	_haze(echo)
	var last := [0.0]
	var tw := echo.create_tween()
	tw.tween_method(func(t: float):
		echo.advance(t, t - last[0])
		last[0] = t, 0.0, seconds, seconds)
	tw.tween_callback(echo.queue_free)


## 땅에 남는 그림. holder 자리에 그리고 holder가 사라지면 함께 사라진다.
static func ground(id: String, holder: Node3D, radius: float, seconds: float, source: Node3D) -> void:
	var at := holder.global_position
	match id:
		"ef":
			Runes3D.Combat.Vfx.lava(holder, at, radius)
		"cloud":
			_cloud(holder, at, radius, 7.5, "gloom", GLOOM, seconds, false)
		"storm":
			_cloud(holder, at, radius * 1.15, 10.0, "storm", [Color("1c1a33"), Color("3b3566"), Color("6d62a8"), Color("b9a8ff")], seconds, true)
		"typhoon":
			for i in 2:   # 넓게 도는 구름 띠 둘과 빈 가운데
				_whirl(holder, at + Y * (0.3 + 1.6 * i), radius * (1.05 - 0.15 * i), 2.6, "typhoon", [Color("4f8f9a"), Color("9fcfd4"), Color("dff2f2"), Color("ffffff")], seconds, [Color("5aa9c0"), Color("e8ffff")], 0.62)
			_rain(holder, at, radius, 7.0, seconds, 14)
		"lightning+a":
			_orb(holder, at, seconds)
		"fire+a":
			_whirl(holder, _ahead(holder, at, 3.0), radius * 0.8, 8.0, "firewhirl", Contact.COLORS.fire, seconds, [Color("ff7a1e"), Color("fff0b0")], 0.22)
			_spray(holder, at, radius * 0.8, "ember", Contact.COLORS.fire, seconds, 2.2, false)
		"water+f":
			_pool(holder, at, radius, "boil", [Color("8a4a3a"), Color("2f8fc8"), Color("8fdcf2"), Color("fff3e0")], seconds)
			_spray(holder, at, radius, "boilsteam", [STEAM[0], Color(STEAM[1], 0.5), Color(STEAM[2], 0.35), Color(STEAM[3], 0.5)], seconds, 1.7, false)
		"water+e":
			_pool(holder, at, radius, "quicksand", [MUD[0], MUD[1], Color("4d6f86"), MUD[3]], seconds, 0.95, false)
			var swirl := _mesh("sinkhole", func(g: Geo):
				for i in 4:
					g.arc(0.95, 0.1, i * TAU / 4.0, 3.6, MUD[0], MUD[3], 0.0, 0.15, 0.03))
			var hole := Geo.play(holder, swirl, &"RuneSink", at + Y * 0.24, Basis.IDENTITY.scaled(Vector3(radius, 1, radius)), seconds, 0.0, 0.85)
			hole.create_tween().tween_property(hole, "rotation:y", -4.0, seconds)
		"ice+a":
			_blizzard(holder, at, radius, seconds)
		"ice+e":
			_spikes(holder, at, radius, 26, 2.9, seconds)
		"wind+f":
			_trail(holder, source.global_position, at * 2.0 - source.global_position, seconds)
		"wind+e":
			_whirl(holder, at, radius, 2.2, "grit", [Color("5b7a5e"), Color("9ccaa0"), Color("d8f0c8"), DUST[3]], seconds, [STONE[1], STONE[3]], 0.7)
			var stones := Node3D.new()
			holder.add_child(stones)
			stones.global_position = at
			for i in 12:
				Marks._chunk(stones, "stone%d" % (i % 2), Color("a7a39a") if i % 2 else Color("7c7a78"), 0.42, 0.75, 0.55, 4, _ring(i, 12) * radius * (0.6 + 0.32 * (i % 3) * 0.5) + Y * (0.6 + 0.5 * (i % 4)), Vector3(i, i * 2, i))
			stones.create_tween().tween_property(stones, "rotation:y", -TAU * seconds * 1.3, seconds)
			stones.create_tween().tween_callback(stones.hide).set_delay(seconds)
		"earth+f":
			for i in 5:
				_branch(holder, at, at + _ring(i, 5) * radius * 0.95, "crack", [Color("5a1a10"), Color("ff5a1e"), Color("ffb347"), Color("ffe9a8")], seconds + 0.4)
			for i in 2:
				for k in 4:
					_jet(holder, at + (_ring(k * 2 + i, 8) * radius * 0.5 if k else O), 1.6, 5.0 if k else 6.5, 0.5, 0.6 * (i + 1) - 0.08)


static func _orb(holder: Node3D, at: Vector3, seconds: float) -> void:
	var mesh := _mesh("orb", func(g: Geo):
		var p: Array = Contact.COLORS.lightning
		g.glow(O, X * 1.9, Y * 1.9, Color(p[1], 0.75))
		g.glow(O, X * 1.0, Y * 1.0, p[3])
		for i in 9:
			var d := X * cos(i * 0.7) + Y * sin(i * 0.7)
			g.shard(d * 0.5, d * (1.3 + 0.3 * sin(i * 2.0)) + d.cross(Z) * 0.35, d.cross(Z) * 0.07, Color("7be8b0"), p[3]))
	var orb := Geo.play(holder, mesh, &"RuneOrb", _ahead(holder, at + Y * 5.0), Geo.view(holder), seconds, 0.0, 0.92)
	orb.create_tween().tween_method(func(t: float):
		orb.global_basis = Geo.view(holder) * Basis(Z, t * 9.0) * Basis.IDENTITY.scaled(Vector3.ONE * (1.0 + 0.16 * sin(t * 40.0))), 0.0, seconds, seconds)


static func _blizzard(holder: Node3D, at: Vector3, radius: float, seconds: float) -> void:
	var life := 0.42 / seconds
	var mesh := _mesh("blizzard_%.1f" % seconds, func(g: Geo):
		for i in int(48 * seconds):
			var up := 0.5 + 0.5 * sin(i * 2.4)
			g.motion((1.0 - life) * i / (48.0 * seconds) - 0.01, life, X * 1.7 - Y * 0.18)
			var from := X * (-0.95 + 0.2 * sin(i * 1.3)) + Y * (up * 1.05 - 0.15)
			if i % 3:
				g.shard(from, from + X * 0.3 - Y * 0.03, Y * 0.022, SNOW[1], SNOW[3])
			else:
				g.glow(from, X * 0.09, Y * 0.09, SNOW[3])
		g.motion()
		for i in 9:
			g.glow(X * sin(i * 2.4) * 0.7 + Y * (0.1 + 0.09 * i), X * 0.6, Y * 0.24, Color(SNOW[1], 0.3)))
	Geo.play(holder, mesh, &"RuneBlizzard", _ahead(holder, at, 6.0), Geo.view(holder).scaled(Vector3(radius, radius * 1.25, radius)), seconds, 0.0, 0.88)


## 지나간 자리를 따라 달리는 불.
static func _trail(holder: Node3D, from: Vector3, to: Vector3, seconds: float) -> void:
	var gap := (to - from).slide(Y)
	var count := clampi(roundi(gap.length() / 1.3), 2, 14)
	for i in count:
		var at := from + gap * ((i + 1.0) / count)
		var flame := _mesh("trailfire_%.1f" % seconds, func(g: Geo):
			var p: Array = Contact.COLORS.fire
			for k in int(14 * seconds):
				var side := sin(k * 2.4)
				g.motion((1.0 - 0.2) * k / (14.0 * seconds), 0.2, Y * 1.5 + X * 0.6)
				g.glow(X * side * 0.7 + Y * 0.2, X * 0.5, Y * 0.6, Color(p[1 + k % 2], 0.85))
				g.shard(X * side * 0.7, X * side * 0.7 + Y * 1.2 + X * 0.3, X * 0.2, p[1], p[3], 0.3))
		Geo.play(holder, flame, &"RuneTrail", _ahead(holder, at, 2.5), Geo.view(holder), seconds - 0.04 * i * 0.5, 0.03 * i, 0.85)


## 한 번 나오는 그림. units[0]은 대개 맞은 적. at은 자리.
static func play(key: String, source: Node3D, at: Vector3, radius: float, units: Array) -> void:
	if not is_instance_valid(source) or not source.is_inside_tree() or units.is_empty() or key in GROUND:
		return
	units = units.filter(func(u): return is_instance_valid(u) and u.is_inside_tree())
	if units.is_empty():
		return
	var parent: Node = source.get_parent()
	var first: Node3D = units[0]
	var dir := (at - source.global_position).slide(Y).normalized()
	if dir.is_zero_approx():
		dir = (first.global_position - source.global_position).slide(Y).normalized()
	if dir.is_zero_approx():
		dir = X
	match key:
		"lightning+f":
			_puff(parent, at, radius * 1.15, "thunder", BLAST, 0.4, 0.18)
			Contact.burst(parent, _ahead(parent, at + Y * 1.8), "sun", 2.0, 0.18)
		"lightning+w":
			_pool(parent, at, radius * 1.2, "wet", [Color("1552b3"), Color("2f9fe8"), Color("7fd8ff"), Color("f0fbff")], 0.6, 0.6, false)
			for i in 7:   # 바닥의 전기 그물
				var a := _ring(i, 7) * radius
				Lightning.arc(parent, at + Y * 0.5 + a * 0.15, at + Y * 0.5 + a, i, 0.02, 0.55, 0.5)
				Lightning.arc(parent, at + Y * 0.5 + a * 0.7, at + Y * 0.5 + _ring(i + 1, 7) * radius * 0.7, i + 2, 0.08, 0.4, 0.42)
			for foe: Node3D in units:
				Contact.burst(parent, Contact.impact(foe), "lightning", 0.9, 0.04)
		"orb_bolt":
			var orb := _ahead(parent, at + Y * 5.0)
			for foe: Node3D in units:
				Lightning.arc(parent, orb, Contact.impact(foe), randi() % 7, 0.0, 0.8, 0.28)
				Contact.burst(parent, Contact.impact(foe), "lightning", 0.6)
		"lightning+e":
			var pull := _mesh("magnet", func(g: Geo):
				for i in 30:
					var d := X * cos(i * 2.4) + Y * sin(i * 2.4)
					var far := 0.75 + 0.25 * sin(i * 1.7)
					g.motion(0.008 * i - 0.03, 0.75, -d * far * 0.85)
					g.shard(d * far, d * (far + 0.17), d.cross(Z) * 0.07, IRON[1], IRON[0], 0.4)
					g.shard(d * (far + 0.04), d * (far + 0.32), d.cross(Z) * 0.014, IRON[2], IRON[3], 0.8))
			Geo.play(parent, pull, &"RuneMagnet", _ahead(parent, at + Y * 2.2), Geo.view(parent).scaled(Vector3.ONE * radius), 0.6, 0.0, 0.85)
			for foe: Node3D in units.slice(1):
				Lightning.arc(parent, Contact.impact(foe), _ahead(parent, at + Y * 2.2), randi() % 7, 0.0, 0.4, 0.4)
			_clump(first, 0.6)
		"fire+f":
			Runes3D.Combat.Vfx.flames(first, 1.0, true)
		"fire+w":
			_puff(parent, at, radius * 1.35, "steam", STEAM, 0.6)
			Contact.burst(parent, _ahead(parent, at + Y), "fire", 1.2)
		"fire+e":
			Contact.burst(parent, Contact.impact(first), "fire", 1.0)
		"clay_break":
			_puff(parent, at, radius * 0.8, "clay", [Color("7a2a16"), Color("c4562c"), Color("e89a5c"), Color("fff0c8")], 0.45)
			_scatter(parent, at, radius, "clay", Color("b4552f"), 12)
		"water+w":
			var across := (at - source.global_position).slide(Y).normalized() if at.distance_to(source.global_position) > 0.5 else dir
			_wave(parent, at - across * radius * 1.1, across, radius * 2.2, radius * 2.2, 3.4, "sea", Contact.COLORS.water, 0.6, 0.45)
		"water+a":
			Contact.burst(parent, Contact.impact(first), "water", 1.2)
		"ice+f":
			Contact.burst(parent, Contact.impact(first), "fire", 0.9)
		"ice+w":
			for foe: Node3D in units.slice(1):
				_branch(parent, at, foe.global_position, "frost", Contact.COLORS.ice, 0.6)
			for i in 5:
				_branch(parent, at, at + _ring(i, 5) * radius * 0.7, "frost", Contact.COLORS.ice, 0.6)
			Contact.burst(parent, Contact.impact(first), "ice", 1.0)
		"wind+w":
			for ally: Node3D in units:
				_rain(ally, ally.global_position, 2.4, _tall(ally) * 1.25, 0.6, 34)
				_rise(ally, "rain", Contact.COLORS.water, 0.6)
		"wind+a":
			for ally: Node3D in units:
				_tailwind(ally, dir)
		"earth+w":
			_wave(parent, at - dir * 1.8, dir, 4.4, 4.2, 2.6, "slump", MUD, 0.55)
			Contact.burst(parent, Contact.impact(first), "water", 0.8)
		"earth+a":
			_puff(parent, at, radius * 1.5, "dust", DUST, 0.6, 0.0, 0.5)
		"earth+e":
			for ally: Node3D in units:
				_slabs(ally, 0.6)
		"heal+f", "heal+w", "heal+a", "heal+e":
			_rise(first, key, Contact.COLORS[{"f": "fire", "w": "water", "a": "wind", "e": "earth"}[key[-1]]], 0.55)
		"spring":
			for ally: Node3D in units:
				_rise(ally, "spring", [Color("d99a30"), Color("ffc85a"), Color("ffe6a0"), Color("fffbe6")], 1.0)
		"volt":
			var from := Contact.impact(first)
			for i in range(1, units.size()):
				var to := Contact.impact(units[i])
				Lightning.arc(parent, from, to, i, 0.05 * i, 1.0, 0.36)
				Contact.burst(parent, to, "lightning", 0.75, 0.05 * i)
				from = to
		"storm_bolt":
			for i in units.size():
				_bolt(parent, units[i].global_position, i, 0.07 * i)
		"eruption":
			for i in 6:
				_branch(parent, at, at + _ring(i, 6) * radius, "crack", [Color("5a1a10"), Color("ff5a1e"), Color("ffb347"), Color("ffe9a8")], 1.0)
			_jet(parent, at, 3.4, 11.0, 0.85)
			_puff(parent, at, radius * 1.2, "thunder", BLAST, 0.45)
			_scatter(parent, at, radius * 1.3, "basalt", Color("4a3230"), 12)
			for foe: Node3D in units.slice(1):
				_lob(parent, _ahead(parent, at + Y * 5.0), Contact.impact(foe), 0.55, Contact.COLORS.fire)
				Contact.burst(parent, Contact.impact(foe), "fire", 1.2, 0.53)
		"blackbolt":
			_cloud(parent, at, 4.2, 11.0, "ash", ASH, 0.9, false)
			_black_bolt(parent, at)
			_puff(parent, at, 2.8, "blackburst", [Color("5a0a14"), Color("d8202c"), Color("1a0a10"), Color("ff8a78")], 0.5, 0.08)
		"avalanche":
			for i in 3:
				_wave(parent, source.global_position + dir * (0.8 - 1.0 * i), dir, 10.5, 5.6 - 0.5 * i, 3.0 - 0.6 * i, "snow", SNOW, 0.75, 0.07 * i)
			for i in 5:
				_puff(parent, source.global_position + dir * (2.0 + 2.0 * i), 2.6, "snow", SNOW, 0.5, 0.12 * i + 0.1, 0.6)
		"glass":
			var shards := _mesh("glass", func(g: Geo):
				for i in 34:
					var d := X * cos(i * 2.4) + Y * sin(i * 2.4)
					g.motion(-0.05 + 0.003 * i, 0.8, d * (0.75 + 0.25 * sin(i * 3.1)), 0.12)
					g.shard(d * 0.22, d * (0.38 + 0.12 * (i % 3)), d.cross(Z) * (0.05 + 0.03 * (i % 2)), Color("7fd8d4"), Color("ffffff"), 0.4))
			Geo.play(parent, shards, &"RuneGlass", _ahead(parent, source.global_position + Y * _tall(source) * 0.5), Geo.view(parent).scaled(Vector3.ONE * 5.0), 0.5, 0.0, 0.8)
			for foe: Node3D in units:
				Contact.burst(parent, Contact.impact(foe), "silver", 0.8, 0.06)
		"mirage":
			if source.has_meta("look"):
				_double(parent, source, str(source.get_meta("look")), seconds_of("mirage"))


## 몸에 달라붙는 검은 돌조각.
static func _clump(unit: Node3D, seconds: float) -> void:
	var root := Node3D.new()
	unit.add_child(root)
	root.global_position = _ahead(unit, unit.global_position, 2.0)
	var tall := _tall(unit)
	for i in 8:
		var side := _ring(i * 3, 8) * tall * 0.24
		Marks._chunk(root, "iron", Color("2b2936"), 0.4, 0.8, 0.5, 4, side + Y * tall * (0.2 + 0.08 * i), Vector3(i, i, i))
	root.create_tween().tween_callback(root.queue_free).set_delay(seconds)


static func _scatter(parent: Node, at: Vector3, radius: float, key: String, color: Color, count: int) -> void:
	for i in count:
		var root := Node3D.new()
		parent.add_child(root)
		root.global_position = at + Y * 1.5
		Marks._chunk(root, key, color, 0.35, 0.7, 0.5, 4, O, Vector3(i, i, i))
		var from := root.global_position
		var to := at + _ring(i, count) * radius * (0.7 + 0.3 * (i % 2)) + Y * 0.2
		var tw := root.create_tween()
		tw.tween_method(func(t: float):
			root.global_position = from.lerp(to, t) + Y * 7.0 * t * (1.0 - t)
			root.rotation = Vector3(t * 7.0, i, t * 5.0), 0.0, 1.0, 0.45)
		tw.tween_callback(root.queue_free)


## 등 뒤에서 앞으로 부는 바람 줄기.
static func _tailwind(unit: Node3D, dir: Vector3) -> void:
	var p: Array = Contact.COLORS.wind
	var mesh := _mesh("tailwind", func(g: Geo):
		for i in 11:
			var up := (i - 5) / 5.0
			g.motion(0.03 * (i % 4) - 0.05, 0.75, X * 3.4)
			g.shard(-X * 3.0 + Y * up * 2.0, X * (0.4 + 0.6 * (i % 3)) + Y * up * 1.9, Y * 0.14, p[1], p[3], 0.75))
	Geo.play(unit, mesh, &"RuneTailwind", _ahead(unit, unit.global_position + Y * _tall(unit) * 0.5, 3.0), Geo.along(dir, Geo.view(unit)), 0.55, 0.0, 0.8)


## 땅에서 솟아 몸 앞에 붙는 돌판.
static func _slabs(unit: Node3D, seconds: float) -> void:
	var root := Node3D.new()
	unit.add_child(root)
	root.global_position = _ahead(unit, unit.global_position, 2.2)
	var view := Geo.view(unit)
	for i in 3:
		Marks._chunk(root, "slab", Color("b89463"), 0.95, 2.6, 0.85, 4, view.x * (i - 1) * 1.5 + Y * (1.4 + 0.3 * (i % 2)), Vector3(0, 0.78, 0.1 * (i - 1)), 0.15)
	root.scale = Vector3(1, 0.02, 1)
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(seconds - 0.3)
	tw.tween_property(root, "scale", Vector3(1, 0.02, 1), 0.14)
	tw.tween_callback(root.queue_free)
