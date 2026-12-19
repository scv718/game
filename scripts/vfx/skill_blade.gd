extends RefCounted

const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
static var _cuts := {}
static var _thrusts := {}
static var _crescents := {}
static var _impacts := {}
static var _ribbon: StandardMaterial3D


## 직전 약 0.12초의 실제 무기 끝과 칼등 사이를 잇는다. 손목이 멈추면 자연스럽게 폭이 0이 된다.
## 캐릭터 스킨과 스켈레톤 복제 없이 공격 한 번에 작은 메시 하나만 갱신한다.
class Trail extends MeshInstance3D:
	var model: Node3D
	var colors: Array
	var seconds: float
	var elapsed := 0.0
	var history: Array[Vector3] = []
	var blade: Array[Vector3] = []
	var times: Array[float] = []
	var surface := ImmediateMesh.new()

	func _ready() -> void:
		mesh = surface
		RenderingServer.frame_pre_draw.connect(_sample)

	func _process(delta: float) -> void:
		elapsed += delta
		if elapsed > seconds + 0.14 or not is_instance_valid(model) or not model.is_inside_tree():
			queue_free()

	func _exit_tree() -> void:
		if RenderingServer.frame_pre_draw.is_connected(_sample):
			RenderingServer.frame_pre_draw.disconnect(_sample)

	func _sample() -> void:
		if not can_process() or not is_instance_valid(model) or not model.is_inside_tree():
			return
		if not times.is_empty() and elapsed <= times.back():
			return
		var grip := model.get("weapon_hand") as Node3D
		if elapsed <= seconds and is_instance_valid(grip) and grip.is_visible_in_tree():
			var tip := Contact.tip(model)
			# 순간이동·무기 집어넣기가 긴 선을 긋지 않게 한다.
			if not history.is_empty() and history.back().distance_squared_to(tip) > 100.0:
				times.clear()
				history.clear()
				blade.clear()
			times.append(elapsed)
			history.append(tip)
			blade.append(grip.global_position.lerp(tip, 0.5))
		while not times.is_empty() and (times.size() > 15 or elapsed - times.front() > 0.12):
			times.pop_front()
			history.pop_front()
			blade.pop_front()
		surface.clear_surfaces()
		if history.size() < 2 or history.front().distance_squared_to(history.back()) < 0.025:
			return
		for edge in 2:
			surface.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			for i in times.size():
				var k := clampf(1.0 - (elapsed - times[i]) / 0.12, 0.0, 1.0)
				var tip := history[i]
				var mid := tip.lerp(blade[i], 0.14 * k)
				if edge == 0:
					surface.surface_set_color(Color(colors[1], 0))
					surface.surface_add_vertex(to_local(tip.lerp(blade[i], k)))
					surface.surface_set_color(Color(colors[2], 0.64 * k))
					surface.surface_add_vertex(to_local(mid))
				else:
					surface.surface_set_color(Color(colors[3], k))
					surface.surface_add_vertex(to_local(mid))
					surface.surface_set_color(Color(colors[1], 0.8 * k))
					surface.surface_add_vertex(to_local(tip))
			surface.surface_end()


static func trace(caster: Node3D, seconds: float) -> void:
	if not is_instance_valid(caster) or not caster.is_inside_tree():
		return
	var model := caster.get("_model3d") as Node3D
	if model == null or model.get("weapon_hand") == null:
		return
	var old := model.get_node_or_null("BladeTrail") as Trail
	if old and not old.is_queued_for_deletion():
		old.seconds = maxf(old.seconds, old.elapsed + seconds)
		return
	if _ribbon == null:
		_ribbon = StandardMaterial3D.new()
		_ribbon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ribbon.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ribbon.vertex_color_use_as_albedo = true
		_ribbon.vertex_color_is_srgb = true
		_ribbon.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ribbon.render_priority = 12
	var trail := Trail.new()
	trail.name = "BladeTrail"
	trail.model = model
	trail.colors = Contact.COLORS[Contact.steel_for(caster)]
	trail.seconds = seconds
	trail.material_override = _ribbon
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.top_level = true
	trail.position = caster.global_position
	model.add_child(trail)
	trail.add_to_group(&"skill_vfx_3d")


## 표적을 가르는 검광. 검을 휘두르는 궤적과 달리 카메라를 향해 세워 어느 방위에서든 읽힌다.
static func cut(parent: Node, at: Vector3, kind: String, angle: float, size: float, after := 0.0) -> void:
	if not _cuts.has(kind):
		var g := Geo.new()
		var p: Array = Contact.COLORS[kind]
		g.motion(-0.05, 0.82)
		g.glow(O, X * 2.9, Y * 0.92, Color(p[1], 0.53))
		for j in 3:
			for i in 33:
				var u := i / 32.0
				var t := 2.0 * u - 1.0
				var k := sin(u * PI)
				var w := k * (0.54 if j == 0 else 0.068)
				var edge: Vector3 = X * (t * (3.15 - 0.18 * j) - 0.22 * j) + Y * (0.48 * t * t + [0.0, -0.67, 0.15][j] * k)
				g.motion(0.21 * u - 0.09, 0.63 + 0.18 * u)
				g.rail(edge - Y * w, edge + Y * w * 0.32, Color(p[0], 0), p[3] if j == 0 else p[2], p[1], i == 0, 0.71)
		_cuts[kind] = g.bake()
	var axes := Geo.view(parent) * Basis(Z, angle)
	Geo.play(parent, _cuts[kind], &"BladeMark", at, axes.scaled(Vector3.ONE * size), 0.31, after, 0.95)


## 창과 레이피어는 찌른 방향의 연장선에 좁은 칼끝과 두 줄의 잔광을 남긴다.
static func thrust(parent: Node, at: Vector3, kind: String, direction: Vector3, size: float) -> void:
	if not _thrusts.has(kind):
		var p: Array = Contact.COLORS[kind]
		var g := Geo.new()
		g.motion(-0.02, 0.76, X * 1.3)
		g.glow(-X * 0.72, X * 3.2, Y * 0.86, Color(p[1], 0.56))
		g.shard(-X * 3.45, X * 1.89, Y * 0.32, p[1], p[3], 0.66)
		for s in [-1.0, 1.0]:
			g.motion(-0.03, 0.79, X * 1.27 + Y * s * 0.26)
			g.shard(-X * 2.5 + Y * s * 0.4, X * 1.54, Y * 0.075, p[1], p[2])
			g.motion(0.0, 0.85, X * 0.42 + Y * s * 0.58)
			g.shard(-X * 0.23, X * 0.28 + Y * s * 0.74, X * 0.084, p[2], p[3])
		_thrusts[kind] = g.bake()
	var cb := Geo.view(parent)
	var angle := atan2(direction.dot(cb.y), direction.dot(cb.x))
	var axes := (cb * Basis(Z, angle)).scaled(Vector3.ONE * size)
	Geo.play(parent, _thrusts[kind], &"BladeMark", at, axes, 0.29, 0.0, 0.87)


static func strike(parent: Node, target: Node3D, art: String, kind: String, direction: Vector3) -> void:
	var low := art == "hamstring"
	var point := Contact.body(target, 1.1 if low else 2.85)
	var cb := Geo.view(parent)
	var sign_x := -1.0 if direction.dot(cb.x) < 0 else 1.0
	var angle := -0.56 * sign_x
	var size := 0.78
	match art:
		"finisher":
			cut(parent, point, kind, -0.82, 1.32)
			cut(parent, point, kind, 0.86, 1.26, 0.048)
			size = 1.22
		"lunge", "pierce":
			# 돌진 종료 때 검사가 표적과 포개진다. 정사영 화면의 명중 위치를 유지하고
			# 찌르기 섬광만 카메라 쪽으로 당겨 몸 뒤에 통째로 가려지지 않게 한다.
			point += cb.z * 2.6
			angle = atan2(direction.dot(cb.y), direction.dot(cb.x))
			size = 1.05 if art == "lunge" else 0.82
			thrust(parent, point, kind, direction, 1.18 if art == "lunge" else 1.07)
		"shield_bash":
			point += cb.z * 2.3
			_bash(parent, point, kind, direction)
			size = 1.07
		"shield_push", "hold_line":
			point += cb.z * 1.8
			size = 0.97
		"pommel":
			size = 0.97
		"heavy_cut":
			angle = -1.12 * sign_x
			cut(parent, point, kind, angle, 1.22)
			size = 1.2
		_:
			if low or art in ["sweep", "round_cut"]:
				angle = 0.15 * sign_x
			cut(parent, point, kind, angle, 0.93)
	Contact.burst(parent, point, kind, size, 0.0, angle)


## 방패의 가장자리를 따라 작은 반원이 앞쪽으로 두 번 퍼진다.
static func _bash(parent: Node, point: Vector3, kind: String, dir: Vector3) -> void:
	if not _impacts.has(kind):
		var g := Geo.new()
		var p: Array = Contact.COLORS[kind]
		for j in 2:
			for i in 29:
				var t := i / 28.0
				var a := (2.0 * t - 1.0) * 1.77
				var n := 0.73 * X * cos(a) + Y * sin(a)
				var w := n * (0.54 - 0.17 * j) * sin(t * PI)
				var pos := n * 0.72 - X * 0.52
				g.motion(0.16 * j, 0.78, n * 1.63 + X * 0.91)
				g.rail(pos - w, pos, Color(p[1], 0), p[3], p[2], i == 0, 0.82)
		_impacts[kind] = g.bake()
	var cb := Geo.view(parent)
	var angle := atan2(dir.dot(cb.y), dir.dot(cb.x))
	Geo.play(parent, _impacts[kind], &"ShieldImpact", point, cb * Basis(Z, angle), 0.35)


## 방패 밀어내기는 수직으로 선 은빛 파면, 전열 끊기는 바닥을 타는 두 줄의 충격파.
## 부채꼴의 폭과 전진 거리는 실제 사거리와 각도에서 계산한다.
static func wave(parent: Node, origin: Vector3, dir: Vector3, reach: float, angle: float, after: float, kind: String, shield: bool) -> void:
	var key := [kind, angle, shield]
	if not _impacts.has(key):
		var g := Geo.new()
		var p: Array = Contact.COLORS[kind]
		var half := deg_to_rad(angle * 0.5)
		for j in 2:
			for i in 37:
				var t := i / 36.0
				var a := (2.0 * t - 1.0) * half
				var n := X * cos(a) + Z * sin(a)
				var k := sin(t * PI)
				var lip := n * 0.28 + Y * ((2.1 + 1.1 * k) if shield else 0.33)
				var w := (n * 0.074 + Y * 2.17 if shield else n * 0.21) * k
				g.motion(0.14 * j - 0.03, 0.86, n * 0.71)
				g.rail(lip - w, lip, Color(p[1], 0.0), Color(p[3], 0.93), p[2], i == 0, 0.88)
		for i in 12:
			var a := half * (i / 6.0 - 0.92)
			var n := X * cos(a) + Z * sin(a)
			var pos := n * 0.27 + Y * (1.4 if shield else 0.35)
			g.motion((i % 3) * 0.07, 0.81, n * 0.54 + Y * (1.5 + cos(4.0 * i)), 0.4)
			g.shard(pos, pos + n * 0.17 + Y * 0.31, Y * 0.097, p[1], p[3])
		_impacts[key] = g.bake()
	var basis := Geo.flat(dir).scaled_local(Vector3(reach, 1.0, reach))
	Geo.play(parent, _impacts[key], &"ShieldWave", origin + Geo.view(parent).z * 1.55, basis, 0.38, after)


## 공격 범위 안에 색이 다른 가는 평행선을 남기는 초승달.
static func crescent(radius: float, angle: float, width: float, kind: String) -> ArrayMesh:
	var key := [radius, angle, width, kind]
	if _crescents.has(key):
		return _crescents[key]
	var p: Array = Contact.COLORS[kind]
	var g := Geo.new()
	for j in 3:
		for i in 35:
			var t := i / 34.0
			var a := angle * (t * (1.0 - 0.09 * j) + j * 0.06)
			var v := Vector3(cos(a), 0, sin(a))
			var k := pow(1.0 - t, 1.15) * smoothstep(0.0, 0.23, t)
			var r: float = radius * (1.0 - [0.0, 0.04, 0.18][j] * k)
			var w := radius * (0.6 if j == 0 else 0.058) * width * k
			var edge := v * r + Y * ((j - 1) * 0.29 * k)
			g.rail(edge - v * w, edge, Color(p[1], 0), Color(p[2] if j == 0 else p[3], 1.0 - t * 0.6), p[3] if j == 0 else p[1], i == 0, 0.84)
	_crescents[key] = g.bake()
	return _crescents[key]
