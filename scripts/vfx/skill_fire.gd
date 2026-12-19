extends RefCounted

const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
static var _meshes := {}


## 불꽃마다 넓이와 높이를 달리한다. 중심을 채우지 않고 지면·적의 이동을 보여 준다.
static func flames(parent: Node, pos: Vector3, radius: float, duration: float, wall := false) -> void:
	var key := "wall" if wall else "burn"
	if not _meshes.has(key):
		var g := Geo.new()
		var count := 21 if wall else 7
		var p: Array = Contact.COLORS.fire
		var rng := RandomNumberGenerator.new()
		rng.seed = 472
		for i in count:
			var angle := TAU * i / count
			var d := Vector3(cos(angle), 0, sin(angle))
			var side := d.cross(Y)
			var base := d * rng.randf_range(0.68, 0.92)
			var h := rng.randf_range(0.4, 0.95) if wall else rng.randf_range(1.1, 2.05)
			for j in 3:
				var w := rng.randf_range(0.09, 0.22) * (1.0 if wall else 2.6)
				var start := j * 0.29 + rng.randf_range(-0.14, 0.1)
				g.motion(start, 0.48, (side * 0.14 + Y * 0.25) * h)
				for k in 11:
					var t := k * 0.1
					var pivot := base + Y * h * t + side * sin(t * 7.1 + i) * 0.12 * h + d * (0.05 - 0.24 * t)
					var width := w * sin(0.6 + 2.54 * pow(t, 0.85))
					var mid: Color = p[3].lerp(p[1], t)
					g.rail(pivot - side * width, pivot + side * width, Color(p[0], 0.08), mid, Color(p[1], 0.5), k == 0)
				var ember := base + Y * h * 0.6
				g.motion(start + 0.04, 0.34, (side * rng.randf_range(-0.35, 0.35) + Y) * h)
				g.shard(ember, ember + Y * 0.14 * h, side * h * 0.03, p[1], p[3])
		_meshes[key] = g.bake()
	for i in ceili(duration / 1.08):
		var axes := Basis(Y, 0.73 * i).scaled(Vector3.ONE * radius)
		Geo.play(parent, _meshes[key], &"FireWall" if wall else &"Burn", pos + Y * 0.21,
				axes, minf(1.27, duration - 1.08 * i), 1.08 * i, 0.85)


## 옆에서 비스듬히 들어오는 메테오와 바로 위에서 떨어지는 낙석. 중심은 기존 지연 시간에 지면에 닿는다.
static func fall(parent: Node, center: Vector3, radius: float, delay: float, fire: bool) -> void:
	var key := "meteor" if fire else "rock"
	if not _meshes.has(key):
		_meshes[key] = _stone(fire)
	var cb := Geo.view(parent)
	var offset := Y * (20.0 if fire else 12.0) + cb.x * (8.0 if fire else 1.2)
	var size := radius * (0.33 if fire else 0.48)
	var axes := Geo.along(-offset, cb).scaled(Vector3.ONE * size)
	var finish := center + Y * size * 0.39
	var mi := Geo.make(parent, _meshes[key], &"Meteor" if fire else &"Rockfall", finish + offset, axes)
	var tw := mi.create_tween()
	tw.tween_property(mi, "global_position", finish, delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)
	Contact.burst(parent, finish, "fire" if fire else "earth", size * 1.08, delay)


static func _stone(fire: bool) -> ArrayMesh:
	var p: Array = Contact.COLORS.fire if fire else Contact.COLORS.earth
	var g := Geo.new()
	if fire:
		g.glow(-X * 0.77, X * 3.0, Y * 2.42, Color(p[1], 0.54))
		for i in 7:
			var strand := (i - 3) / 3.0
			for j in 15:
				var u := j / 14.0
				var at := -X * (1.0 - u) * (4.8 + 1.5 * sin(i * 3.6)) + Y * (strand + sin(u * 8.4 + i) * (1.0 - u) * 0.52) * (1.84 - u)
				var side := Y * (0.38 * u + 0.29 * sin(PI * u))
				g.rail(at - side, at + side, Color(p[0], 0.0), Color(p[3] if i % 2 else p[2], u), Color(p[1], u * 0.85), j == 0)
		for i in 22:
			var at := -X * (i / 4.4) + Y * (sin(i * 13.8) * 1.45)
			g.shard(at - X * (0.3 + i * 0.055), at, Y * 0.049, p[1], p[3])
	# 서로 다른 기울기의 용암 균열과 굳은 바위 조각.
	var hub := Vector3(0.32, -0.08, 0.64)
	var count := 11
	for i in count:
		var a := TAU * i / count
		var b := TAU * (i + 1) / count
		var v := (X * cos(a) + Y * sin(a)) * (0.97 + sin(5.0 * a) * 0.12)
		var w := (X * cos(b) + Y * sin(b)) * (0.97 + sin(5.0 * b) * 0.12)
		var rim: Color = p[2] if fire else p[1]
		g.quad(hub, v, w, hub, p[1], rim, p[3], p[1])
		var d := v.lerp(w, 0.5)
		var shade := Color("401e29") if fire else Color("4b3741")
		var m := shade.lerp(p[0], 0.15 + 0.57 * absf(sin(2.4 * i)))
		g.quad(hub.lerp(d, 0.14), v.lerp(d, 0.07) * 0.89, w.lerp(d, 0.07) * 0.89, hub.lerp(w, 0.46), shade, m, p[0], m)
	return g.bake()
