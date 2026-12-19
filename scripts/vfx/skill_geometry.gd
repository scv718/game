extends RefCounted

## 얇은 검광·마력의 띠와 날아가는 파편을 같은 정점 형식으로 묶는다.
## 시간은 월드의 Tween이 공급한다. 셰이더 TIME과 달리 정지·배속·장면 종료를 따른다.
const STROKE := preload("res://shaders/skill_stroke.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO

static var _material: ShaderMaterial
var _vertices := PackedVector3Array()
var _colors := PackedColorArray()
var _times := PackedVector2Array()
var _soft := PackedVector2Array()
var _motion := PackedFloat32Array()
var _indices := PackedInt32Array()
var _time := Vector2.ZERO
var _travel := O
var _fall := 0.0


## 시작·수명은 전체 재생 시간의 비율. 수명 0은 이동·페이드 없는 고정 부분.
func motion(start := 0.0, life := 0.0, travel := O, fall := 0.0) -> void:
	_time = Vector2(start, life)
	_travel = travel
	_fall = fall


func _point(p: Vector3, c: Color, uv := Vector2.ZERO) -> void:
	_vertices.append(p)
	_colors.append(c)
	_times.append(_time)
	_soft.append(uv)
	_motion.append(_travel.x)
	_motion.append(_travel.y)
	_motion.append(_travel.z)
	_motion.append(_fall)


func _join(a: int, b: int, c: int, d: int) -> void:
	_indices.append(a)
	_indices.append(b)
	_indices.append(c)
	_indices.append(a)
	_indices.append(c)
	_indices.append(d)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	var i := _vertices.size()
	_point(a, ca)
	_point(b, cb)
	_point(c, cc)
	_point(d, cd)
	_join(i, i + 1, i + 2, i + 3)


func glow(p: Vector3, x: Vector3, y: Vector3, tint: Color) -> void:
	var i := _vertices.size()
	_point(p - x - y, tint, Vector2(-1, -1))
	_point(p + x - y, tint, Vector2(1, -1))
	_point(p + x + y, tint, Vector2(1, 1))
	_point(p - x + y, tint, Vector2(-1, 1))
	_join(i, i + 1, i + 2, i + 3)


## 양 끝이 뾰족하고, 가운데 날에서 바깥쪽으로 색이 바뀌는 파편.
func shard(tail: Vector3, head: Vector3, side: Vector3, rim: Color, core: Color, peak := 0.56) -> void:
	var mid := tail.lerp(head, peak)
	var i := _vertices.size()
	_point(tail, Color(rim, 0.03))
	_point(mid - side, rim)
	_point(head, core)
	_point(mid + side, rim)
	_point(mid, core)
	for j in 4:
		_indices.append(i + j)
		_indices.append(i + (j + 1) % 4)
		_indices.append(i + 4)


## 하나의 연속된 띠. 단면의 빛나는 능선은 peak(0..1) 지점에 둔다.
func rail(a: Vector3, b: Vector3, ca: Color, core: Color, cb: Color, start: bool, peak := 0.5) -> void:
	var i := _vertices.size()
	_point(a, ca)
	_point(a.lerp(b, peak), core)
	_point(b, cb)
	if not start:
		_join(i - 3, i - 2, i + 1, i)
		_join(i - 2, i - 1, i + 2, i + 1)


## 원형, 부채꼴, 나선형의 획. XZ 평면에서 회전하며 Y축으로 솟는다.
func arc(radius: float, width: float, start: float, sweep: float, rim: Color, core: Color,
		rise := 0.0, end_radius := -1.0, y := 0.0, taper := true, tilt := 0.0) -> void:
	var n := clampi(ceili(absf(sweep) * 9.0), 8, 128)
	for i in n + 1:
		var t := float(i) / n
		var angle := start + sweep * t
		var radial := Vector3(cos(angle), 0, sin(angle))
		var r := lerpf(radius, end_radius, t) if end_radius > 0.0 else radius
		var base := radial * r + Y * (y + rise * t)
		var k := sin(PI * t) if taper else 1.0
		var w := width * k
		var side := radial * cos(tilt) + Y * sin(tilt)
		rail(base - side * w, base + side * w * 0.15, Color(rim, 0), core, rim, i == 0, 0.79)


func bake() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _times
	arrays[Mesh.ARRAY_TEX_UV2] = _soft
	arrays[Mesh.ARRAY_CUSTOM0] = _motion
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = STROKE
		_material.render_priority = 12  # PixelView 외곽선 뒤에, 지형과 유닛의 깊이는 유지한다.
	mesh.surface_set_material(0, _material)
	return mesh


static func view(parent: Node) -> Basis:
	var camera := parent.get_viewport().get_camera_3d()
	return camera.global_basis.orthonormalized() if camera else Basis.IDENTITY


## 로컬 X가 비행 방향, Y가 카메라에서 보이는 폭. 수직 사격도 0벡터가 되지 않게 한다.
static func along(direction: Vector3, camera: Basis) -> Basis:
	var x := direction.normalized() if not direction.is_zero_approx() else camera.x
	var y := camera.z.cross(x)
	if y.length_squared() < 0.0001:
		y = camera.y.slide(x)
	y = y.normalized()
	return Basis(x, y, x.cross(y))


static func flat(direction: Vector3) -> Basis:
	var forward := Vector3(direction.x, 0.0, direction.z).normalized()
	if forward.is_zero_approx():
		forward = X
	return Basis(forward, Y, forward.cross(Y))


static func make(parent: Node, mesh: Mesh, label: StringName, pos: Vector3, axes: Basis) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 12.0
	parent.add_child(mi)
	mi.global_transform = Transform3D(axes, pos)
	mi.add_to_group(&"skill_vfx_3d")
	return mi


## 셰이더 인스턴스 값만 갱신한다. 같은 형태의 모든 투사체와 입자가 메시와 재질을 공유한다.
static func play(parent: Node, mesh: Mesh, label: StringName, pos: Vector3, axes: Basis,
		seconds: float, delay := 0.0, fade_at := 0.6) -> MeshInstance3D:
	var mi := make(parent, mesh, label, pos, axes)
	mi.visible = delay <= 0.0
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(mi.show)
	tw.tween_method(_advance.bind(mi, fade_at), 0.0, 1.0, maxf(seconds, 0.001))
	tw.tween_callback(mi.queue_free)
	return mi


static func _advance(t: float, mi: MeshInstance3D, fade_at: float) -> void:
	mi.set_instance_shader_parameter(&"phase", t)
	if t > fade_at:
		mi.set_instance_shader_parameter(&"opacity", 1.0 - smoothstep(fade_at, 1.0, t))
