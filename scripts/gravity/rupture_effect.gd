extends Node3D
const Craft = preload("res://scripts/gravity/carving.gd")
const O = Vector3.ZERO
const U = Vector3.UP
const WHITE = Color("fff8c6")
const GOLD = Color("ffbe49")
const HOT = Color("ff4557")
const WINE = Color("670f46")
var ring
var crown
var bolt
var shock
var sparks
var tether
var caster: Vector3
var age := -1.0


func mat():
	var m = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func glyph():
	var a = Craft.new()
	a.shaded = false
	return a


func build(p):
	caster = p
	var a = glyph()
	for i in 8:
		var mid = TAU * i / 8.0
		a.ring(O, 3.7, 0.73, WINE, mid - 0.35, mid + 0.35, 9)
		a.ring(U * 0.025, 3.7, 0.35, HOT, mid - 0.35, mid + 0.35, 9)
		a.ring(U * 0.045, 3.52, 0.11, WHITE, mid - 0.32, mid + 0.32, 9)
		var v = Craft.v(mid)
		var s = v.cross(U)
		var r = 4.3 if i % 2 else 5.1
		a.tri(v * r + 0.06 * U, v * 3.15 + s * 0.55 + 0.06 * U, v * 3.15 - s * 0.55 + 0.06 * U, GOLD)
	ring = a.emit(self, "Focus", mat())
	ring.position = U * 0.28
	a = glyph()
	for i in 4:
		var v = Craft.v(i * PI / 2)
		a.tube(v * 1.45 + U * 1.3, v * 0.5 - U * 0.3, 0.2, 0.04, GOLD)
	a.lathe(O, -1.8, 0.015, 0, 0.87, 6, HOT)
	a.lathe(O, 0, 0.87, 1.45, 0.015, 6, WHITE)
	a.ring(O, 2.0, 0.13, GOLD, 0, TAU, 40)
	crown = a.emit(self, "Sigil", mat())
	a = glyph()
	a.tube(O, U, 0.06, 0.12, GOLD)
	tether = a.emit(self, "Arc", mat())
	a = glyph()
	a.lathe(O, 0, 1.4, 28, 0.2, 8, Color("ff32796a"))
	a.lathe(O, 0, 0.66, 30, 0.03, 8, WHITE)
	for i in 7:
		var v = Craft.v(i * TAU / 7)
		a.tube(v * 1.7, v * 1.15 + U * (10 + i), 0.17, 0.025, GOLD)
	bolt = a.emit(self, "Fall", mat())
	a = glyph()
	a.ring(O, 3.8, 0.26, GOLD, 0, TAU, 56)
	a.ring(O, 3.4, 0.54, HOT, 0, TAU, 56)
	shock = a.emit(self, "Wave", mat())
	a = glyph()
	for i in 30:
		var v = Craft.v(i * 2.40) * (1.8 + float(i % 7) * 0.63) + U * (2 + i % 8)
		a.tube(v * 0.76, v, 0.15, 0.01, WHITE if i % 2 else HOT)
	sparks = a.emit(self, "Shards", mat())
	hide()


func mark(p, t):
	show()
	global_position = p
	ring.show()
	ring.rotation.y = t * 1.5
	ring.scale = Vector3.ONE * (1.0 + 0.33 * (1 - t))
	crown.show()
	crown.position = U * (12.6 - 3.4 * t)
	crown.rotation.y = t * 4
	tether.show()
	tether.position = caster - p
	var delta = crown.position - tether.position
	tether.basis = Basis(Quaternion(U, delta.normalized())).scaled_local(Vector3(1, delta.length(), 1))
	bolt.hide()
	shock.hide()
	sparks.hide()


func burst(p):
	age = 0.0
	global_position = p
	crown.hide()
	tether.hide()
	shock.position = U * 0.42


func update_burst(dt):
	if age < 0:
		return
	var t = age
	ring.visible = t < 0.08
	bolt.visible = t < 0.32
	bolt.scale = Vector3.ONE * maxf(0.001, 1.0 - t * 3.1)
	shock.visible = t < 0.48
	shock.scale = Vector3.ONE * (0.36 + 1.3 * sqrt(t))
	sparks.visible = t < 0.62
	sparks.scale = Vector3.ONE * (0.18 + 1.2 * sqrt(t))
	sparks.position = U * (0.6 - t * t * 19.0)
	for item in [shock, sparks]:
		item.mesh.surface_get_material(0).albedo_color = Color(1, 1, 1, clampf(1.3 - 2.2 * t, 0.0, 1.0))
	age += dt
	if age > 0.65:
		age = -1
		hide()
