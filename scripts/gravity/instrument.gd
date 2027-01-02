extends Node3D
const Craft = preload("res://scripts/gravity/carving.gd")
const Y = Vector3.UP
const Z = Vector3.BACK
const X = Vector3.RIGHT
const O = Vector3.ZERO
const C = Vector3(0, 5.35, 0)
const IRON = Color("222339")
const BLUE = Color("434269")
const SHALE = Color("63657c")
const INLAY = Color("9b6b44")
const GOLD = Color("d89545")
const EDGE = Color("ffe2a0")
const JADE = Color("64ffeb")
var material: ShaderMaterial
var jewel: MeshInstance3D


func compose() -> void:
	var shader = Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_disabled, fog_disabled, specular_disabled;
uniform bool rupture=false;
uniform float t=0.0;
uniform float power=1.0;
uniform float dark=0.0;
void fragment() {
	vec3 albedo=COLOR.rgb;
	if(rupture && UV.x>0.4){albedo=vec3(albedo.g,albedo.r*0.39,albedo.b*0.59);}
	float k=UV.x;
	if (k<0.4) {
		// The stand is aged bronze and slate, lit like the city. Only the crystal glows.
		vec3 metal=pow(albedo,vec3(2.2));
		ALBEDO=mix(vec3(dot(metal,vec3(0.3,0.59,0.11))),metal,0.5)*mix(0.95,0.8,dark)+0.012;
		// The carving's winding is mixed, so the flat face normal is taken toward the eye.
		vec3 flat_normal=normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
		NORMAL=flat_normal*sign(dot(flat_normal,VIEW));
	} else if (k<1.5) {
		ALBEDO=vec3(0.0);
		EMISSION=albedo*mix(0.11,1.0+0.16*sin(t*3.2),power);
	} else {
		float pulse=0.65+0.35*cos(4.0*UV.y-1.7*t);
		float rim=pow(1.0-abs(dot(NORMAL,VIEW)),2.5);
		vec3 dim=vec3(0.025,0.042,0.082)+albedo*0.09;
		ALBEDO=vec3(0.0);
		EMISSION=mix(dim,albedo*(1.0+pulse*0.25)+vec3(0.02,0.13,0.11)*rim, power);
	}
}"""
	material = ShaderMaterial.new()
	material.shader = shader
	var body = Craft.new()
	body.lathe(O, 0.028, 2.28, 0.08, 1.91, 12, Color("151423"))
	var profile = [
		[0.06, 1.97, 0.36, 1.97, IRON],
		[0.36, 1.97, 0.51, 1.86, SHALE],
		[0.51, 1.86, 0.68, 1.86, GOLD],
		[0.68, 1.86, 0.87, 1.64, BLUE],
		[0.87, 1.64, 1.53, 1.39, IRON],
		[1.53, 1.39, 1.79, 1.51, INLAY],
		[1.79, 1.51, 1.88, 1.51, EDGE],
		[1.88, 1.51, 2.4, 1.13, BLUE],
		[2.4, 1.13, 2.68, 1.39, GOLD],
		[2.68, 1.39, 2.87, 1.47, IRON],
		[2.87, 1.47, 3.00, 1.53, EDGE],
		[3.00, 1.53, 3.10, 0.02, INLAY]
	]
	for r in profile:
		body.lathe(O, r[0], r[1], r[2], r[3], 8, r[4], PI / 8)
	for i in 8:
		var u = Craft.v(i * PI / 4)
		var w = Y.cross(u)
		var lower = u * 1.62 + Y * 0.83
		var upper = u * 1.29 + Y * 1.6
		body.tube(lower, upper, 0.18, 0.16, GOLD, 5)
		body.tube(upper, upper + Y * 0.22, 0.18, 0.12, EDGE, 5)
		if i % 2 == 0:
			body.tube(u * 1.67 + Y * 0.49, u * 1.42 + Y * 2.62, 0.23, 0.16, INLAY, 5)
		var o = u * 1.38 + Y * 2.03
		body.pigment = 1
		body.quad(o - Y * 0.21 + u * 0.1, o + w * 0.16, o + Y * 0.19 - u * 0.04, o - w * 0.16, JADE)
		body.pigment = 0
	for signum in [-1.0, 1.0]:
		var q = signum * X
		var ankle = Y * 2.52 + q * 1.16
		var elbow = Y * 3.58 + q * 1.96
		var joint = C + q * 2.04
		body.tube(ankle, elbow, 0.42, 0.29, IRON)
		body.tube(elbow, joint, 0.29, 0.17, GOLD)
		body.tube(ankle + Z * 0.29, elbow + Z * 0.24, 0.12, 0.08, EDGE)
		body.tube(joint - Z * 0.30, joint + Z * 0.21, 0.42, 0.38, INLAY, 8)
		body.tube(joint + Z * 0.21, joint + Z * 0.39, 0.35, 0.17, EDGE, 8)
		body.tube(joint, joint + Y * 0.98 - q * 0.18, 0.25, 0.0, GOLD)
		body.pigment = 1.0
		body.tube(joint + Z * 0.40, joint + Z * 0.49, 0.19, 0.0, JADE)
		body.pigment = 0
	body.orbit(C, X, Y, 2.04, 0.132, INLAY, 40)
	body.orbit(C + Z * 0.095, X, Y, 2.04, 0.052, EDGE, 40)
	body.orbit(C, X, (Z * 0.78 + Y * 0.63).normalized(), 1.77, 0.078, GOLD, 36)
	for i in range(-4, 5):
		var u = X * sin(i * PI / 12.0) + Y * cos(i * PI / 12.0)
		var v = C + u * 2.07
		body.tube(
			v,
			v + u * (0.68 if i == 0 else (0.34 if i % 2 == 0 else 0.18)),
			0.15 if i % 2 == 0 else 0.08,
			0.0,
			EDGE,
			4
		)
	body.pigment = 1
	body.lathe(O, 3.1, 1.0, 3.20, 0.55, 12, JADE)
	body.tube(C + Y * 2.36, C + Y * 2.77, 0.18, 0.015, JADE, 4)
	body.emit(self, "BronzeCradle", material)
	var orb = Craft.new()
	orb.pigment = 2
	orb.shaded = false
	var palette = ["182052", "24378a", "155886", "118daa", "36cbb5", "95f1e4", "e6ffff"]
	var value = [0, 1, 2, 4, 4, 5, 6]
	var tiers = [
		[-1.41, 0.02], [-1.09, 0.85], [-0.66, 1.27], [0.0, 1.42], [0.69, 1.20], [1.14, 0.80], [1.40, 0.02]
	]
	var n = 12
	for j in range(6):
		var a = tiers[j]
		var b = tiers[j + 1]
		for i in n:
			var f = (i + 0.5 * (j % 2)) * TAU / n
			var k = (i + 0.5 * ((j + 1) % 2)) * TAU / n
			var p = Craft.v(f) * a[1] + Y * a[0]
			var q = Craft.v(f + TAU / n) * a[1] + Y * a[0]
			var s = Craft.v(k) * b[1] + Y * b[0]
			var w = Craft.v(k + TAU / n) * b[1] + Y * b[0]
			var d = clampi(value[j] + ([0, 1, 0, -1, 0, 1][(i + j) % 6]), 0, 6)
			var e = clampi(value[j + 1] + ([0, -1, 1, 0, 0, -1][(i + 2 * j) % 6]), 0, 6)
			if j % 2 == 0:
				orb.tri(p, q, s, Color(palette[d]))
				orb.tri(q, w, s, Color(palette[e]))
			else:
				orb.tri(p, q, w, Color(palette[d]))
				orb.tri(p, w, s, Color(palette[e]))
	jewel = orb.emit(self, "CutCrystal", material)
	jewel.position = C


func pose(time: float, power: float, night: bool) -> void:
	material.set_shader_parameter("power", power)
	material.set_shader_parameter("dark", 1.0 if night else 0.0)
	material.set_shader_parameter("t", time)
	jewel.rotation.y = time * 0.24
	jewel.position = C + Y * (0.075 * sin(2.5 * time) * power - 0.44 * (1.0 - power))
