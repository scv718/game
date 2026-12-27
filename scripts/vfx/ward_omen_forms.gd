extends RefCounted
## 화면을 덮는 판 대신, 끊어질 두 호와 착용 소품을 실제 두께가 있는 면으로 만든다.
## 모든 치수는 던전 용병 키의 비율이다. 공유 메시나 리그 재질은 건드리지 않는다.

const BRONZE := Color("c57c40")
const EDGE := Color("ffdf86")
const LIGHT := Color("fff6d9")
const INK := Color("41221c")
const CUT := Color("421d16")
const COPPER := Color("edab50")
const SILVER := Color("e0d7cd")


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _mesh(st: SurfaceTool, label: String) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = st.commit()
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return part


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color.srgb_to_linear())
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(st, a, b, c, color)
	_tri(st, c, d, a, color)


## 정면 능선과 양쪽 절삭면이 있는 청동 띠. 가운데 접점 양편은 서로 다른 메시다.
static func half_arc(top: bool) -> MeshInstance3D:
	var st := _begin()
	var sign_y := 1.0 if top else -1.0
	var span := 1.36 if top else 1.10
	var colors := [CUT, BRONZE, COPPER, LIGHT, EDGE, CUT]
	var prev: Array[Vector3] = []
	for i in 23:
		var t := i / 22.0
		var angle := sign_y * span * t
		var n := Vector3(cos(angle), sin(angle), 0.0)
		var taper := lerpf(1.0, 0.60, t) * (1.0 - smoothstep(0.88, 1.03, t))
		var barb := maxf(0.0, 1.0 - absf(t - 0.78) * 13.0)
		var r := 0.47 + 0.024 * (1.0 - smoothstep(0.0, 0.12, t))
		var row: Array[Vector3] = []
		for p in [Vector2(-0.060,0.0), Vector2(-0.038,0.004), Vector2(-0.018,0.014),
				Vector2(-0.004,0.021), Vector2(0.014,0.014), Vector2(0.032,0.005), Vector2(0.054,0.0)]:
			row.append(n * (r + p.x * taper - maxf(0.0, -p.x) * barb) + Vector3.BACK * p.y)
		if not prev.is_empty():
			for j in colors.size():
				_quad(st, prev[j], prev[j+1], row[j+1], row[j], colors[j])
		prev = row
	return _mesh(st, "UpperSeal" if top else "LowerSeal")


static func flare() -> MeshInstance3D:
	var st := _begin()
	for i in 7:
		var angle := i * TAU / 7.0 + 0.32
		var dir := Vector3(cos(angle), sin(angle), 0.0)
		var edge := Vector3(-dir.y, dir.x, 0.0) * (0.034 if i%2==0 else 0.018)
		var tip := dir * (0.22 if i%2==0 else 0.13)
		var back := Vector3.FORWARD * 0.006
		_tri(st, back-edge*1.50, back+tip*1.18, back+edge*1.50, INK)
		_tri(st, -edge, tip, edge, LIGHT if i%2==0 else COPPER)
	return _mesh(st, "Contact")


static func _shaft(st: SurfaceTool, base: Vector3, end: Vector3, a: float, b: float, tint: Color) -> void:
	var along := base.direction_to(end)
	var side := along.cross(Vector3.BACK).normalized()
	var normal := side.cross(along)
	var shades := [0.40, 0.14, 0.0, 0.29, 0.52, 0.58]
	for i in 6:
		var u := i * TAU / 6.0
		var v := (i + 1) * TAU / 6.0
		var x := side * cos(u) + normal * sin(u)
		var y := side * cos(v) + normal * sin(v)
		_quad(st,base + x*a, base + y*a, end + y*b, end + x*b, tint.darkened(shades[i]))


static func _crystal(st: SurfaceTool, at: Vector3, size: Vector3) -> void:
	var rim := [Vector3.UP * size.y,Vector3.RIGHT * size.x,Vector3.DOWN * size.y,Vector3.LEFT * size.x]
	for i in 4:
		_tri(st, at+rim[i], at+rim[(i+1)%4], at+Vector3.BACK*size.z, [LIGHT,SILVER,Color("827078"),Color("b9aaa0")][i])
		_tri(st, at+rim[i], at+rim[(i+1)%4], at+Vector3.FORWARD*size.z, INK)


static func staff() -> MeshInstance3D:
	var st := _begin()
	_shaft(st, Vector3.DOWN*0.36, Vector3.UP*0.245, 0.022, 0.026, Color("986544"))
	for y in [-0.35, -0.32, 0.13, 0.21, 0.245]:
		_shaft(st,Vector3.UP*y,Vector3.UP*(y+0.028),0.034,0.037,COPPER)
	for i in 4:
		_shaft(st,Vector3.UP*(-0.28+0.047*i),Vector3.UP*(-0.26+0.047*i),0.024,0.024,INK)
	for side in [-1,1]:
		var elbow := Vector3(side * 0.103,0.345,0.0)
		_shaft(st,Vector3.UP*0.252,elbow,0.039,0.032,BRONZE)
		_shaft(st,elbow,Vector3(side*0.072,0.447,0.0),0.034,0.003,COPPER)
	_shaft(st,Vector3.UP*0.24,Vector3.UP*0.342,0.033,0.021,INK)
	_crystal(st,Vector3.UP*0.386,Vector3(0.053,0.093,0.045))
	return _mesh(st,"ForkedStaff")


static func token() -> MeshInstance3D:
	var st := _begin()
	_shaft(st,Vector3.UP*0.022,Vector3.DOWN*0.055,0.012,0.012,BRONZE)
	for pair in [[0.066,INK],[0.053,SILVER],[0.041,Color("756662")]]:
		var w: float = pair[0]
		var z := 0.066 - w
		var v := Vector3(0.0,-0.117,z)
		_quad(st,v+Vector3(-w,w,0),v+Vector3(w,w,0),v+Vector3(w,-w,0),v+Vector3(-w,-w,0),pair[1])
	for side in [-1,1]:
		var a := Vector3(0.024*side,-0.108,0.03)
		_shaft(st,a,Vector3(0.024*side,-0.149,0.03),0.007,0.007,EDGE)
		_shaft(st,a,Vector3(0,-0.089,0.03),0.007,0.007,EDGE)
	return _mesh(st,"GateToken")
