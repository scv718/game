extends RefCounted
## 전열 끊기 전용 지면 단면. 로컬 +Z가 전방이다. 바닥은 반경 1, 높이는 월드 단위.
## UV.x = 그늘/충격선/예고선/바위/파편, UV.y = 접촉 이후의 지연(초), COLOR.rg = 면 밝기/모서리.
static var _meshes := {}
const Y := Vector3.UP


static func fan(angle: float) -> ArrayMesh:
	if _meshes.has(angle):
		return _meshes[angle]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_arc := deg_to_rad(angle * 0.5)
	# 반달을 그리지 않는다. 세 자리만 짚고 중앙에서 두 갈래씩 금이 뻗는다.
	for sign_x: float in [-1.0, 1.0]:
		var edge := _ray(half_arc * sign_x)
		_strip(st, edge * 0.62, edge, 0.026, 0.035, 2, 0.0)
		_strip(st, edge, _ray(half_arc * sign_x * 0.81) * 0.94, 0.035, 0.01, 2, 0.0)
		_strip(st, Vector3.BACK * 0.56, Vector3(0.12 * sign_x, 0.0, 0.42), 0.028, 0.012, 2, 0.0)
	for k in 5:
		var u := (k - 2) / 2.0
		var v := _ray(u * half_arc)
		var side := Y.cross(v) * (1.0 if k % 2 == 0 else -1.0)
		var tip := v * (1.0 if k % 2 == 0 else 0.85)
		var path := [v * 0.12, v * 0.38 + side * 0.045, v * 0.48 - side * 0.032, v * 0.72 + side * 0.036, tip]
		for j in 4:
			var start := 0.008 * j + 0.007 * absf(u)
			_fault(st, path[j], path[j + 1], 0.061 - 0.006 * j, start)
		_fault(st, path[2], v * 0.65 - side * 0.155, 0.028, 0.024)
		if k == 0 or k == 4:
			_fault(st, v * 0.98, _ray(u * 0.73 * half_arc) * 0.89, 0.055, 0.03)
	# 각진 단층. 끝을 높이고, 간격과 높이를 조금씩 달리해 끊긴 지면으로 읽게 한다.
	for k in 7:
		var u := (k - 3) / 3.0
		var axis := _ray(half_arc * 0.89 * u)
		_slab(st, axis, 0.88 if k % 2 == 0 else 0.66, 1.34 + 0.48 * absf(u) - 0.52 * (k % 2), 0.018 + absf(u) * 0.045, k)
		if k % 3 == 0:
			for i in 3:
				_chip(st, _ray(half_arc * u + (i - 1) * 0.18), i, 0.035 + 0.018 * i + absf(u) * 0.028)
	var mesh := st.commit()
	mesh.custom_aabb = AABB(Vector3(-1.9, -0.3, -0.1), Vector3(3.8, 4.3, 2.1))
	_meshes[angle] = mesh
	return _meshes[angle]


static func _ray(rad: float) -> Vector3:
	return Vector3(sin(rad), 0.0, cos(rad))


static func _fault(st: SurfaceTool, a: Vector3, b: Vector3, width: float, delay: float) -> void:
	_strip(st, a, b, width * 1.6, width * 1.2, 0, delay)
	_strip(st, a, b, width, width * 0.55, 1, delay)


static func _strip(st: SurfaceTool, a: Vector3, b: Vector3, w0: float, w1: float, part: int, delay: float) -> void:
	var dir := (b - a).normalized()
	var cross := Y.cross(dir) * 0.5
	st.set_color(Color.WHITE)
	st.set_uv(Vector2(part, delay))
	var x := a - dir * 0.012
	for vertex: Vector3 in [x - cross * w0, x + cross * w0, b - cross * w1, b - cross * w1, x + cross * w0, b + cross * w1]:
		st.add_vertex(vertex)


static func _slab(st: SurfaceTool, axis: Vector3, dist: float, height: float, delay: float, k: int) -> void:
	var center := axis * dist
	var toe := PackedVector3Array()
	var rim := PackedVector3Array()
	for i in 5:
		var v := _ray(TAU * i / 5.0 + k * 0.95)
		var offset := Y.cross(axis) * v.x * 0.116 + axis * v.z * 0.131
		toe.append(center + offset)
		rim.append(center + axis * 0.08 + offset * 0.67 + Y * height * (0.89 + v.z * 0.14 + v.x * 0.09))
	st.set_uv(Vector2(3, delay))
	for i in 5:
		var j := (i + 1) % 5
		st.set_color(Color(0.11 + 0.18 * ((i + k) % 3), 0.0, 0.0))
		for vertex: Vector3 in [toe[i], toe[j], rim[i], rim[i], toe[j], rim[j]]:
			st.add_vertex(vertex)
		st.set_color(Color(0.62, 1.0, 0.0))
		st.add_vertex(rim[i])
		st.add_vertex(rim[j])
		st.set_color(Color(0.92, 0.19, 0.0))
		st.add_vertex(center + axis * 0.08 + Y * height)

## 4면체의 두 밝기로 바깥으로 날아간 조각의 회색 면과 빛 받은 날을 구분한다.
static func _chip(st: SurfaceTool, d: Vector3, i: int, delay: float) -> void:
	var center := d * (0.86 + i * 0.026) + Y * 0.79
	var side := Y.cross(d)
	var scale := 1.0 - i * 0.17
	var a := center + side * 0.080 * scale
	var b := center - side * 0.059 * scale
	var c := center - d * 0.085 * scale - Y * 0.24 * scale
	var tip := center + Y * 0.57 * scale + d * (0.06 - i * 0.044)
	st.set_uv(Vector2(4, delay))
	st.set_color(Color(0.32, 0.0, i * 0.5))
	for vertex: Vector3 in [a, b, c, a, c, tip]:
		st.add_vertex(vertex)
	st.set_color(Color(0.79, 0.61, i * 0.5))
	for vertex: Vector3 in [a, b, tip, b, c, tip]:
		st.add_vertex(vertex)
