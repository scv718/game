extends Node3D
const Craft = preload("res://scripts/gravity/carving.gd")
const O = Vector3.ZERO
const Y = Vector3.UP
const DEEP = Color("083245")
const COOL = Color("92ffeb")
const BLADE = Color("e3fffa")
const AMBER = Color("ffce74")
const CORAL = Color("ff9166")
const DIM = Color("a5acbc")
const GLOW = Color("6bdddc")
var mat: ShaderMaterial
var body: MeshInstance3D
var r: float
var scale_per_px: float
var night := false
var focus: Vector3


func material() -> ShaderMaterial:
	var shader = Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
uniform float t=0.0;
uniform float reveal=1.0;
uniform float pulse=0.0;
void fragment(){
	float turn=atan(VERTEX.y,VERTEX.x);
	float breath=sin(t*2.6+turn*0.5);
	ALBEDO=COLOR.rgb*(1.0+UV.x*(0.05*breath+0.38*pulse));
	ALPHA=COLOR.a*reveal;
}"""
	var m = ShaderMaterial.new()
	m.shader = shader
	return m


func build(
	g: Node3D,
	origin: Vector3,
	radius: float,
	meters_per_px: float,
	battle: bool,
	mode := "good",
	bad_cells: Callable = Callable()
):
	focus = origin
	r = radius
	night = battle
	scale_per_px = clampf(meters_per_px, 0.105, 0.41)
	global_transform = Transform3D(g.global_basis, origin + Y * 0.14)
	var a = Craft.new()
	a.shaded = false
	var tint = COOL if mode == "good" else (CORAL if mode == "risk" else (DIM if mode == "sleep" else AMBER))
	var w := scale_per_px * (1.25 if night else 1.60)
	var wash := Color(tint, 0.90 if night else 0.97)
	var line := Color(DEEP, 0.66 if night else 0.84)
	if mode == "sleep":
		wash.a = 0.60
	var gap := 0.038 if not night else 0.085
	for j in 8:
		var angle := j * TAU / 8
		var start := angle + gap
		var stop := angle + TAU / 8 - gap
		if night:
			if j in [1, 5]:
				stop -= 0.24
			if j in [2, 6]:
				start += 0.24
		if mode == "sleep":
			start += 0.15
			stop -= 0.15
		a.pigment = 0
		a.ring(O, r, w * 1.88, line, start - 0.015, stop + 0.015, 10)
		a.pigment = 1
		if bad_cells.is_valid():
			for n in 10:
				var u := lerpf(start, stop, float(n) / 10.0)
				var v := lerpf(start, stop, float(n + 1) / 10.0)
				var bad: bool = bad_cells.call(origin + g.global_basis * (Craft.v((u + v) / 2.0) * r))
				a.ring(Y * 0.009, r, w, Color(CORAL, 0.92) if bad else wash, u, v, 1)
		else:
			a.ring(Y * 0.009, r, w, wash, start, stop, 10)
	for side in [-1, 1]:
		var q: Vector3 = Vector3.RIGHT * side
		var w0 := Vector3.BACK * scale_per_px
		var tip := q * (r - 0.27)
		var h := q * (r + scale_per_px * 4.2)
		var middle := q * (r + scale_per_px * 1.5)
		a.pigment = 0
		a.quad(tip - q * scale_per_px, middle - w0 * 3.35, h + q * scale_per_px, middle + w0 * 3.35, DEEP)
		a.pigment = 1
		a.quad(tip, middle - w0 * 2.4, h, middle + w0 * 2.4, BLADE if night else AMBER)
		if not night:
			a.quad(middle - q * scale_per_px, middle - w0, middle + q * scale_per_px, middle + w0, DEEP)
		for ang in [-0.35, 0.35]:
			var arm := q.rotated(Y, ang)
			a.slash(arm * (r + 0.13), arm * (r + 0.13 + scale_per_px * (2.0 if night else 3.3)), w * 0.8, wash)
	if not night and mode != "sleep":
		for i in [1, 3, 5, 7]:
			var dir := Craft.v(i * TAU / 8)
			var b := dir.cross(Y)
			var p := dir * (r + scale_per_px * 1.25)
			a.tri(p - b * scale_per_px * 1.45, p + dir * scale_per_px * 2.9, p + b * scale_per_px * 1.45, AMBER)
	if bad_cells.is_valid() and not night:
		for i in range(-9, 10):
			for j in range(-9, 10):
				var p := Vector3(i * 0.95, 0, j * 0.95)
				if p.length() > r - 0.5:
					continue
				if bad_cells.call(origin + g.global_basis * p):
					var u := Vector3(0.29, 0, -0.29)
					a.slash(p - u, p + u, 0.19, Color(CORAL, 0.84))
	mat = material()
	body = a.emit(self, "Footprint", mat)


func pose(t: float, fade := 1.0, pulse := 0.0):
	mat.set_shader_parameter("t", t)
	mat.set_shader_parameter("reveal", fade)
	mat.set_shader_parameter("pulse", pulse)
