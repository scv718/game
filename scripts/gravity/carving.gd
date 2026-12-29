extends RefCounted
var vertex := PackedVector3Array()
var color := PackedColorArray()
var info := PackedVector2Array()
var pigment := 0.0
var shaded := true
const TA = TAU
const Y = Vector3.UP
const Z = Vector3.BACK
const X = Vector3.RIGHT


static func v(angle: float) -> Vector3:
	return Vector3(cos(angle), 0, sin(angle))


func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var paint := col.srgb_to_linear()
	if shaded:
		var n := (b - a).cross(c - a).normalized()
		var light := absf(n.dot(Vector3(-0.42, 0.78, 0.46).normalized()))
		var mult := 0.55 + 0.65 * light
		paint = Color(paint.r * mult, paint.g * mult, paint.b * mult, col.a)
	for p in [a, b, c]:
		vertex.append(p)
		color.append(paint)
		info.append(Vector2(pigment, p.y))


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	tri(a, b, c, col)
	tri(a, c, d, col)


func lathe(o: Vector3, y1: float, r1: float, y2: float, r2: float, n: int, tint: Color, start := 0.0) -> void:
	for i in n:
		var u := v(start + i * TA / n)
		var w := v(start + (i + 1) * TA / n)
		quad(o + u * r1 + Y * y1, o + w * r1 + Y * y1, o + w * r2 + Y * y2, o + u * r2 + Y * y2, tint)


func tube(a: Vector3, b: Vector3, ra: float, rb: float, tint: Color, n := 6) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Y if absf(axis.y) < 0.9 else Z).normalized()
	var w := axis.cross(u)
	for i in n:
		var h := TA * i / n
		var k := TA * (i + 1) / n
		var m := u * cos(h) + w * sin(h)
		var q := u * cos(k) + w * sin(k)
		quad(a + ra * m, a + ra * q, b + rb * q, b + rb * m, tint)
		if rb > 0:
			tri(b + rb * q, b + rb * m, b, tint)


func orbit(
	o: Vector3, u: Vector3, w: Vector3, r: float, t: float, c: Color, n := 32, start := 0.0, finish := TAU
) -> void:
	for i in n:
		var a := lerpf(start, finish, float(i) / n)
		var b := lerpf(start, finish, float(i + 1) / n)
		var x := u * cos(a) + w * sin(a)
		var z := u * cos(b) + w * sin(b)
		var s := u.cross(w).normalized() * t * 0.70
		var p := o + x * r
		var q := o + z * r
		quad(p - x * t + s, q - z * t + s, q + z * t + s, p + x * t + s, c)
		quad(p - x * t - s, p + x * t - s, q + z * t - s, q - z * t - s, c)
		quad(p - x * t + s, p - x * t - s, q - z * t - s, q - z * t + s, c.darkened(0.21))
		quad(p + x * t + s, p + x * t - s, q + z * t - s, q + z * t + s, c.lightened(0.14))


func ring(o: Vector3, r: float, width: float, col: Color, a: float, b: float, n: int) -> void:
	for i in n:
		var u := v(lerpf(a, b, float(i) / n))
		var w := v(lerpf(a, b, float(i + 1) / n))
		quad(
			o + u * (r - width / 2), o + w * (r - width / 2), o + w * (r + width / 2), o + u * (r + width / 2), col
		)


func slash(a: Vector3, b: Vector3, width: float, col: Color) -> void:
	var off := (b - a).cross(Y).normalized() * width / 2
	quad(a - off, b - off, b + off, a + off, col)


func emit(to: Node3D, label: String, mat: Material) -> MeshInstance3D:
	if vertex.is_empty():
		return null
	var batch := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vertex
	arr[Mesh.ARRAY_COLOR] = color
	arr[Mesh.ARRAY_TEX_UV] = info
	batch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	batch.surface_set_material(0, mat)
	var inst := MeshInstance3D.new()
	inst.name = label
	inst.mesh = batch
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	to.add_child(inst)
	return inst
