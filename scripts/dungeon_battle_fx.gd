extends RefCounted

## 던전 전투창의 상태·특수 행동 그림. 색을 빼도 모양과 움직임으로 구분되고, 얼굴과 몸은 비워 둔다.
## 화상=등 뒤에서 솟는 불꽃과 불티 · 기절=머리 위를 도는 별 · 느려짐=발밑 얼음 결정과 가라앉는 고리
## 태양 심판=뒤에 꽂히는 빛기둥과 바닥 균열 · 흡혈=사제에게 흘러가는 줄기 · 대신 맞기=앞을 막는 방패 막
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Fire := preload("res://scripts/vfx/skill_fire.gd")
const Frost := preload("res://scripts/vfx/skill_frost_trace.gd")
const Currents := preload("res://scripts/vfx/skill_currents.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const BURN_CYCLE := 0.95
const STARS := 3
## 맞는 순간의 파편 종류. 없는 속성은 강철 불꽃.
const HITS := {"arcane": "sun", "void": "rose"}

static var _meshes := {}


## 맞는 순간: 몸 가운데가 아니라 맞은 쪽 옆구리에서 작게 튄다.
static func hit(actor: Node3D, element: String, direction: Vector3) -> void:
	Contact.burst(actor, Contact.body(actor, 2.6) - direction * 1.7, HITS.get(element, element), 0.5)


## 불꽃 한 번(BURN_CYCLE초). 화상이 남아 있는 동안 되풀이해 부른다.
static func burn(actor: Node3D) -> void:
	var cb := Geo.view(actor)
	Fire.flames(actor, actor.global_position + cb.y * 0.7 - cb.z * 3.1, 2.7, 1.08)
	if not _meshes.has("sparks"):
		var g := Geo.new()
		for i in 14:
			var side := -1.0 if i % 2 else 1.0
			var x := side * (1.15 + 0.23 * (i % 4))
			var p := X * x + Y * (0.5 + 0.55 * (i % 5))
			g.motion(0.055 * i - 0.04, 0.3, X * side * 0.5 + Y * (2.3 + 0.5 * (i % 3)))
			g.shard(p, p + Y * 0.5 + X * side * 0.12, X * 0.15, Color("ff541f"), Color("ffe693"))
		_meshes["sparks"] = g.bake()
	Geo.play(actor, _meshes["sparks"], &"BurnSparks", actor.global_position + cb.z * 1.5, cb, 1.08, 0.0, 0.9)


## 머리 위를 도는 별. 돌리는 것은 spin.
static func stars(actor: Node3D) -> Node3D:
	if not _meshes.has("star"):
		var g := Geo.new()
		for layer in [[1.0, Color("4a2a12")], [0.72, Color("ffd34d")], [0.34, Color("fffbe0")]]:
			for i in 5:
				var a := PI / 2 + TAU * i / 5
				var tip := (X * cos(a) + Y * sin(a)) * 0.78 * float(layer[0])
				var left := (X * cos(a + PI / 5) + Y * sin(a + PI / 5)) * 0.36 * float(layer[0])
				var right := (X * cos(a - PI / 5) + Y * sin(a - PI / 5)) * 0.36 * float(layer[0])
				var lift := Z * (1.0 - float(layer[0])) * 0.2
				g.quad(lift, right + lift, tip + lift, left + lift, layer[1], layer[1], layer[1], layer[1])
		_meshes["star"] = g.bake()
	var root := Node3D.new()
	root.name = &"StunStars"
	actor.add_child(root)
	for i in STARS:
		Geo.make(root, _meshes["star"], &"Star", root.global_position, Geo.view(actor))
	return root


static func spin(root: Node3D, height: float, time: float) -> void:
	var cb := Geo.view(root)
	for i in root.get_child_count():
		var a := time * 4.2 + TAU * i / STARS
		var star := root.get_child(i) as Node3D
		# 뒤로 돌 때는 머리 뒤로 숨고 조금 작아진다.
		star.global_transform = Transform3D(cb.rotated(cb.z, sin(a * 2.0) * 0.25).scaled(Vector3.ONE * (0.9 + 0.2 * sin(a))),
				root.global_position + Y * height + cb.x * cos(a) * 1.9 - cb.y * sin(a) * 0.45 + cb.z * sin(a) * 1.8)


## 발밑에 얼어붙은 결정과, 무릎에서 바닥으로 되풀이해 가라앉는 고리.
static func frost(actor: Node3D) -> Node3D:
	if not _meshes.has("weight"):
		var g := Geo.new()
		g.arc(1.0, 0.16, 0.0, TAU, Color("1d518c"), Color("d8f6ff"), 0.0, -1.0, 0.0, false, 1.2)
		_meshes["weight"] = g.bake()
	var root := Node3D.new()
	root.name = &"SlowFrost"
	actor.add_child(root)
	var rime := Geo.make(root, Frost._mesh(&"rime"), &"Rime", root.global_position + Y * 0.1, Basis.IDENTITY.scaled(Vector3(2.7, 5.2, 2.7)))
	rime.scale.y = 0.1
	rime.create_tween().tween_property(rime, "scale:y", 5.2, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Geo.make(root, _meshes["weight"], &"Weight", root.global_position, Basis.IDENTITY)
	return root


static func sink(root: Node3D, time: float) -> void:
	var ring := root.get_node(^"Weight") as MeshInstance3D
	var t := fmod(time * 0.8, 1.0)
	ring.position.y = lerpf(2.3, 0.15, t * t)
	ring.scale = Vector3(1, 1, 1) * lerpf(1.8, 2.5, t)
	ring.set_instance_shader_parameter(&"opacity", smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.85, 1.0, t)))


## 빛기둥은 몸 뒤에 꽂히고, 발밑 바닥이 갈라진다.
static func judgment(parent: Node, at: Vector3) -> void:
	if not _meshes.has("pillar"):
		var g := Geo.new()
		for side in [-1.0, 1.0]:
			var edge: Vector3 = X * side * 2.3
			g.motion(-0.02, 0.95)
			g.quad(O, edge, edge * 0.55 + Y * 24, Y * 24, Color("ffe08aa0"), Color("ff9a3000"), Color("ff9a3000"), Color("fff3c0cc"))
			g.motion(0.0, 0.8)
			g.quad(edge * 0.95, edge * 1.01, edge * 0.5 + Y * 24, edge * 0.44 + Y * 24, Color("ffb72688"), Color("fff6c5"), Color("fff6c5"), Color("ffb726"))
		# 위에서 아래로 내리꽂는 빛살.
		for i in 9:
			var x := X * (-1.9 + 0.475 * i)
			g.motion(-0.03 + 0.035 * (i * 4 % 9), 0.42, -Y * 7.5)
			g.shard(x * 0.8 + Y * 22, x + Y * (14 + i % 3), X * 0.17, Color("ff9a30"), Color("fff9d8"), 0.8)
		_meshes["pillar"] = g.bake()
		g = Geo.new()
		for i in 7:
			var a := TAU * i / 7 + 0.35 * sin(i * 3.1)
			var d := X * cos(a) + Z * sin(a)
			var side := d.cross(Y)
			for pass_index in 2:
				for k in 7:
					var t := k / 6.0
					var p := d * (0.5 + (2.9 + 0.6 * (i % 2)) * t) + side * sin(i * 1.9 + k * 2.56) * 0.3 * t + Y * (0.02 + 0.03 * pass_index)
					var w := side * (0.25 if pass_index == 0 else 0.09) * (1.0 - t * 0.85)
					var ink := Color("2a1210") if pass_index == 0 else Color("ffc44d")
					g.rail(p - w, p + w, ink, ink, ink, k == 0)
		_meshes["cracks"] = g.bake()
		g = Geo.new()
		Currents._fissures(g, Contact.COLORS.sun, 3.08)   # 세 갈래를 한 바퀴로 벌린다
		_meshes["rubble"] = g.bake()
	var cb := Geo.view(parent)
	# 화면 자리는 그대로 두고 깊이만 뒤로 보내, 맞은 용병도 뒷줄 용병도 덮지 않는다.
	Geo.play(parent, _meshes["pillar"], &"SunPillar", at - cb.z * 7.0, Basis(cb.x, Y, cb.x.cross(Y)), 0.7, 0.0, 0.55)
	Geo.play(parent, _meshes["cracks"], &"FloorCracks", at + Y * 0.12, Basis.IDENTITY, 1.7, 0.0, 0.6)
	Geo.play(parent, _meshes["rubble"], &"FloorRubble", at + Y * 0.12, Basis.IDENTITY.scaled(Vector3(3.4, 1.0, 3.4)), 0.7)


## 맞은 용병에게서 사제 쪽으로 차례로 흘러가는 핏빛 줄기와 방울.
static func drain(parent: Node, from: Vector3, to: Vector3) -> void:
	if not _meshes.has("drain"):
		var g := Geo.new()
		for strand in 3:
			for k in 41:
				var t := k / 40.0
				var p := X * t + Y * (3.0 * sin(PI * t) + (0.75 - 0.35 * t) * sin(t * 13.0 + strand * TAU / 3.0) * sin(PI * t))
				var w := Y * (0.10 + 0.17 * sin(PI * t))
				g.motion(0.5 * t, 0.46)
				g.rail(p - w, p + w, Color("5b0f2e"), Color("ff6f8e"), Color("a3174a"), k == 0)
		for i in 9:
			var t := i / 9.0
			var p := X * t + Y * 3.0 * sin(PI * t)
			g.motion(0.5 * t, 0.4, X * 0.13 + Y * 3.0 * (sin(PI * minf(1.0, t + 0.13)) - sin(PI * t)))
			g.shard(p - X * 0.035, p + X * 0.012, Y * 0.42, Color("8d1239"), Color("ffd3dc"), 0.78)
		_meshes["drain"] = g.bake()
	var cb := Geo.view(parent)
	var axes := Geo.along(to - from, cb)
	axes.x *= from.distance_to(to)
	Geo.play(parent, _meshes["drain"], &"LifeStream", from + cb.z * 2.0, axes, 1.0, 0.0, 0.9)


## 방패지기 앞(용병 쪽)에 서는 휜 방패 막. 위는 넓고 아래는 뾰족하다.
static func ward(actor: Node3D) -> void:
	if not _meshes.has("ward"):
		var g := Geo.new()
		var pane := func(s: float, v: float) -> Vector3:
			var a := PI - s * 1.15
			var low := 0.5 + 2.9 * pow(absf(s), 1.6)
			return X * cos(a) * 3.3 + Z * sin(a) * 3.3 + Y * lerpf(low, 6.6 - 0.7 * s * s, v)
		var pale := Color("fffdf6")
		var gold := Color("ffcd5a")
		for i in 12:
			var s0 := -1.0 + i / 6.0
			var s1 := s0 + 1.0 / 6.0
			g.quad(pane.call(s0, 0.0), pane.call(s1, 0.0), pane.call(s1, 1.0), pane.call(s0, 1.0),
					Color(gold, 0.10), Color(gold, 0.10), Color(pale, 0.24), Color(pale, 0.24))
		for v in [0.0, 0.5, 1.0]:
			for i in 25:
				var s := -1.0 + i / 12.0
				var p: Vector3 = pane.call(s, v)
				var w := Y * (0.17 if v != 0.5 else 0.07)
				g.rail(p - w, p + w, gold, pale, gold, i == 0)
		for s in [-1.0, 0.0, 1.0]:
			for i in 9:
				var p: Vector3 = pane.call(s, i / 8.0)
				var w := (Z * 0.8 + X * 0.3) * (0.17 if s != 0.0 else 0.07)
				g.rail(p - w, p + w, gold, pale, gold, i == 0)
		_meshes["ward"] = g.bake()
	var mi := Geo.play(actor, _meshes["ward"], &"GuardWard", actor.global_position, Basis.IDENTITY.scaled(Vector3(1, 0.2, 1)), 0.75, 0.0, 0.6)
	mi.create_tween().tween_property(mi, "scale:y", 1.0, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
