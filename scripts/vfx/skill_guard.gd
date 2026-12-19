extends RefCounted

## 발테르. 방패는 열린 은색 테두리, 불멸은 금빛 날개와 위로 갈라진 관으로 구분한다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
static var _guards := {}


static func aura(actor: Node3D, label: String, undying: bool, on: bool, strength: float) -> void:
	var mi := actor.get_node_or_null(label) as MeshInstance3D
	if not on:
		if mi:
			mi.hide()
		return
	var cb := Geo.view(actor)
	var pos := actor.global_position + cb.y * 3.94 + cb.z * (1.64 if undying else 0.34)
	var opening := undying and (not mi or not mi.visible)
	if not mi:
		var key := "sun" if undying else "silver"
		if not _guards.has(key):
			_guards[key] = _frame(key)
		mi = Geo.make(actor, _guards[key], label, pos, cb)
	mi.show()
	if opening:
		mi.set_meta(&"spread", 0.28)
		mi.create_tween().tween_method(_open.bind(mi), 0.28, 1.0, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if undying:
		cb = cb.scaled_local(Vector3(float(mi.get_meta(&"spread", 1.0)), 1.0, 1.0))
	mi.global_transform = Transform3D(cb, pos)
	mi.set_instance_shader_parameter(&"opacity", minf(1.0, strength * 1.22) if undying else strength)


static func _open(t: float, mi: MeshInstance3D) -> void:
	mi.set_meta(&"spread", t)


static func _frame(key: String) -> ArrayMesh:
	var p: Array = Contact.COLORS[key]
	var g := Geo.new()
	var gold := key == "sun"
	for s in [-1.0, 1.0]:
		var side: Vector3 = X * s
		if gold:
			# 날개 끝은 인접한 적의 어깨 위로 뺀다. 갑옷과 얼굴 앞은 비워 둔다.
			for j in 5:
				var root := side * 1.43 + Y * (-1.39 + 0.6 * j)
				var tip := side * (4.34 + 0.53 * j) + Y * (-0.5 + 1.39 * j)
				for i in 17:
					var u := i / 16.0
					var k := sin(u * PI)
					var center := root.lerp(tip, u) - Y * k * (0.32 + j * 0.11)
					var half := (Y - side * 0.26) * (k * (0.35 + 0.065 * j))
					g.rail(center - half, center + half, Color(p[1], 0.24), p[3], p[2], i == 0, 0.76)
				var shaft := tip - root
				g.glow(tip - shaft * 0.32, shaft * 0.57, shaft.normalized().cross(Z) * 0.78, Color(p[1], 0.37))
				g.shard(root - side * 0.14, tip - shaft * 0.34 - Y * 0.56, Y * 0.078, p[1], p[2])
			g.shard(Y * 4.52, Y * 5.82 + side * 1.43, side * 0.23, p[1], p[3])
			g.shard(Y * 4.65 + side * 0.52, Y * 5.01 + side * 2.1, Y * 0.093, p[2], p[3])
			g.glow(Y * 5.01 + side * 0.58, side * 1.54, Y * 1.46, Color(p[1], 0.39))
		else:
			for i in 37:
				var t := i / 36.0
				var a := t * 2.63
				var curve := side * 3.65 * sin(a) - Y * 4.1 * cos(a)
				var k := sin(PI * t)
				g.rail(curve * (1.0 - 0.27 * k), curve, Color(p[1], 0), Color(p[2], 0.3), Color(p[3], 0.78), i == 0, 0.91)
			var guard := side * 3.69 - Y * 0.33
			g.shard(guard - Y * 1.12, guard + Y * 0.69, X * 0.27, p[1], p[3])
			g.glow(guard, X * 0.61, Y * 1.51, Color(p[2], 0.36))
	var crest := Y * (4.95 if gold else -3.65)
	g.shard(crest - Y * 0.76, crest + Y * 0.76, X * 0.47, p[0], p[3])
	g.shard(crest - X * 1.21, crest + X * 1.21, Y * 0.13, p[1], p[3])
	return g.bake()


## 반격은 원형, 대지 분쇄는 전방 부채꼴. 가장자리는 판정 반경에 맞춘다.
static func shock(parent: Node, pos: Vector3, dir: Vector3, radius: float, angle: float, undying := false) -> void:
	var key := ("revenge_" if undying else "shock_") + str(angle)
	if not _guards.has(key):
		var g := Geo.new()
		var p: Array = Contact.COLORS.sun if undying else Contact.COLORS.silver
		var sweep := deg_to_rad(angle)
		var n := 16 if angle >= 360.0 else 9
		g.arc(0.96, 0.27, -sweep / 2.0, sweep, p[1], p[3], 0.0, -1.0, 0.03, false)
		g.arc(0.86, 0.08, -sweep / 2.0, sweep, p[1], p[2], 0.0, -1.0, 0.035, false)
		for i in n:
			var a := sweep * ((i + 0.5) / n - 0.5)
			var v := X * cos(a) + Z * sin(a)
			var h := (0.24 if angle >= 360.0 else 0.49) + 0.18 * absf(sin(14.12 * i))
			g.shard(v * 0.39, v * 0.94 + Y * h, v.cross(Y) * 0.069, Color(p[1], 0.32), p[3])
			g.shard(v * 0.6, v * 0.81 + Y * h * 1.38, v.cross(Y) * 0.041, p[1], p[2])
		_guards[key] = g.bake()
	var axes := Geo.flat(dir)
	var mi := Geo.play(parent, _guards[key], &"ShieldStrike", pos + Y * 0.26, axes, 0.55, 0.0, 0.3)
	mi.scale = Vector3.ONE * radius * 0.32
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * radius, 0.21).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "scale:y", radius * 0.17, 0.31)
