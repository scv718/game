extends RefCounted
## 두 문의 도시 성벽·문의 파손 모양. 온전한 모델의 높이를 들쭉날쭉한 선까지 눌러 무너진 모양을 만든다.
## 성벽은 게임 중에(무너질 때 한 번), 문은 굽기(tools/city/bake_city.gd) 때 쓴다.

const STONE_ID := 0.0   # surface.gdshader의 석재 번호


static func _noise(x: float, z: float) -> float:
	return sin(x * 1.13 + 0.7) * 0.5 + sin(x * 2.71 + z * 0.83) * 0.3 + sin(z * 3.1 + x * 0.37) * 0.2


## 꼭짓점 높이를 limit(로컬 점)까지 낮춘 사본. 눌린 면은 위를 보게 한다.
static func crushed(a: Array, limit: Callable) -> Array:
	var out := a.duplicate()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX].duplicate()
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL].duplicate()
	for i in v.size():
		var h: float = limit.call(v[i])
		if v[i].y > h:
			v[i].y = h + (v[i].y - h) * 0.02
			n[i] = (n[i] * 0.35 + Vector3.UP + Vector3(_noise(v[i].z, v[i].x), 0, _noise(v[i].x, v[i].z)) * 0.5).normalized()
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	return out


## 성벽 한 구간. ratio = 남은 체력 비율(0 = 무너짐).
static func wall(a: Array, length: float, ratio: float) -> Array:
	if ratio > 0.0:
		var bite := 3.0 * (1.0 - ratio)
		return crushed(a, func(p: Vector3): return 10.9 - bite * smoothstep(0.1, 0.7, _noise(p.x * 0.7 + length, p.z * 0.2)) * 1.6)
	var out := crushed(a, func(p: Vector3):
		var edge := smoothstep(length * 0.5 - 2.6, length * 0.5, absf(p.x))
		return 1.5 + 0.8 * _noise(p.x, p.z) + edge * edge * 5.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(length * 100.0)
	for i in 16:
		var side := 1.0 if i % 2 == 0 else -1.0
		var at := Vector3(rng.randf_range(-0.42, 0.42) * length, 0.3, side * rng.randf_range(3.2, 6.6))
		_rock(out, at, rng.randf_range(0.6, 1.5), rng)
	# 돌더미가 채우지 않는 배열(접선·추가 값)도 꼭짓점 수에 맞춘다. 길이가 다르면 표면이 만들어지지 않는다.
	var before: int = a[Mesh.ARRAY_VERTEX].size()
	for k in [Mesh.ARRAY_TANGENT, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3]:
		if out[k] != null:
			out[k] = out[k].duplicate()
			out[k].resize(a[k].size() / before * out[Mesh.ARRAY_VERTEX].size())
	return out


static func tint_of(a: Array) -> Color:
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	return c[c.size() / 3] if not c.is_empty() else Color(0.35, 0.33, 0.3)


static func _rock(a: Array, at: Vector3, size: float, rng: RandomNumberGenerator) -> void:
	var basis := Basis.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)))
	var half := Vector3(size * 0.62, size * 0.42, size * 0.5)
	var tint := Color(0.30, 0.285, 0.26) * rng.randf_range(0.75, 1.15)
	for axis in 3:
		for s in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var w := n.cross(u)
			_quad(a, [at + basis * ((n - u - w) * half), at + basis * ((n + u - w) * half), at + basis * ((n + u + w) * half), at + basis * ((n - u + w) * half)], basis * n, tint)


static func _quad(a: Array, p: Array, n: Vector3, tint: Color) -> void:
	var base: int = a[Mesh.ARRAY_VERTEX].size()
	if (p[1] - p[0]).cross(p[2] - p[0]).dot(n) > 0.0:   # Godot 앞면 = 시계 방향
		p = [p[0], p[3], p[2], p[1]]
	for k in 4:
		a[Mesh.ARRAY_VERTEX].append(p[k])
		a[Mesh.ARRAY_NORMAL].append(n)
		a[Mesh.ARRAY_COLOR].append(tint)
		a[Mesh.ARRAY_TEX_UV].append(Vector2(p[k].x + p[k].z, p[k].y))
		a[Mesh.ARRAY_TEX_UV2].append(Vector2(STONE_ID, 1.0))
	a[Mesh.ARRAY_INDEX].append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))


## 잘린 구간의 양 끝을 돌로 막는다(옆 구간이 무너졌을 때 속이 비어 보이지 않게).
static func cap(a: Array, length: float) -> void:
	for s in [-1.0, 1.0]:
		var x: float = s * (length * 0.5 - 0.03)
		_quad(a, [Vector3(x, 0, -3.7), Vector3(x, 0, 3.7), Vector3(x, 9.7, 3.7), Vector3(x, 9.7, -3.7)], Vector3(s, 0, 0), Color(0.30, 0.285, 0.26))


static func gatehouse(piers: Array, arch: Array, stage: int, width: float) -> Array:
	var bake = load("res://tools/city/bake_city.gd")
	if stage == 100:
		return bake.joined_arrays([piers, arch])
	var half := width * 0.5
	var top: float = {70: 0.9, 30: 0.68, 0: 0.34}[stage]
	var high := 0.0
	var front := 0.0   # 문루 바깥면(-Z)
	for p in piers[Mesh.ARRAY_VERTEX]:
		high = maxf(high, p.y)
		front = minf(front, p.z)
	var broken := crushed(piers, func(p: Vector3): return high * top * (1.0 + 0.16 * _noise(p.x * 0.6, p.z * 0.6)))
	var rng := RandomNumberGenerator.new()
	rng.seed = stage + int(width)
	if stage > 0:
		var bite := 1.2 if stage == 70 else 3.0
		var span := crushed(arch, func(p: Vector3): return 13.9 - bite * maxf(0.0, 0.6 + _noise(p.x * 0.8, 1.0)))
		var out: Array = bake.joined_arrays([broken, span])
		for i in (4 if stage == 70 else 9):
			_rock(out, Vector3((half + rng.randf_range(0.6, 5.0)) * (1.0 if i % 2 else -1.0), 0.3, front - rng.randf_range(0.0, 4.0)), rng.randf_range(0.6, 1.4), rng)
		return out
	# 무너짐: 아치는 사라지고 통로 양옆에 돌더미가 남는다. 통로는 비운다.
	var out: Array = bake.joined_arrays([broken])
	for i in 34:
		var s := 1.0 if i % 2 == 0 else -1.0
		var r := rng.randf_range(0.0, 1.0)
		_rock(out, Vector3(s * (half - 0.4 + r * r * 6.0), 0.35 + (1.0 - r) * 0.5, front + rng.randf_range(-3.0, 10.5)), rng.randf_range(0.8, 1.9), rng)
	return out


static func keep(a: Array, test: Callable, v: PackedVector3Array) -> Array:
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var map := {}
	var order := PackedInt32Array()
	var idx := PackedInt32Array()
	for t in range(0, ix.size(), 3):
		if not test.call((v[ix[t]] + v[ix[t + 1]] + v[ix[t + 2]]) / 3.0):
			continue
		for k in 3:
			var i := ix[t + k]
			if not map.has(i):
				map[i] = order.size()
				order.append(i)
			idx.append(map[i])
	for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		var col = a[k].duplicate()
		col.resize(order.size())
		for i in order.size():
			col[i] = a[k][order[i]]
		out[k] = col
	out[Mesh.ARRAY_INDEX] = idx
	return out


## 상한 문짝: 널 몇 장이 떨어져 나간 구멍.
static func leaf(a: Array, stage: int) -> Array:
	if stage == 100:
		return a
	var holes := [[0.32, 0.72, 0.9]] if stage == 70 else [[0.3, 0.7, 1.5], [0.68, 0.3, 1.3], [0.75, 0.85, 1.4]]
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var box := AABB(v[0], Vector3.ZERO)
	for p in v:
		box = box.expand(p)
	return keep(a, func(c: Vector3):
		for h in holes:
			var d := Vector2(c.x - box.position.x - box.size.x * h[0], (c.y - box.size.y * h[1]) * 0.55)
			if d.length() < h[2] + 0.35 * _noise(c.y * 2.0, c.x * 2.0):
				return false
		return true, v)
