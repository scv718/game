extends RefCounted
## 한 겹의 해일. 마루가 바닥에 닿으면 같은 단면의 등과 밑면이 순서대로 낮아지고,
## 같은 곡률의 얕은 물결로 이어진다. 달림과 마지막 접촉의 on_step이 실제 피해 시점이다.
const WASH := preload("res://shaders/skill_tidal_wash.gdshader")
const SHADER := preload("res://shaders/skill_tsunami.gdshader")
const P := preload("res://scripts/vfx/skill_pro.gd")

# 단면 (앞으로 z, 위로 y), 파도 높이 단위. 점 순서는 네 자세가 같다: 뒷발 → 뒷벽 → 꼭대기 → 입술 끝(8) → 꺾인 밑면 → 앞벽 → 앞발.
const BODY := [
	[Vector2(-0.45, 0.0), Vector2(-0.32, 0.25), Vector2(-0.24, 0.55), Vector2(-0.18, 0.8), Vector2(-0.12, 0.95), Vector2(0.0, 1.0),
		Vector2(0.08, 0.98), Vector2(0.14, 0.93), Vector2(0.16, 0.86), Vector2(0.12, 0.82), Vector2(0.08, 0.8), Vector2(0.05, 0.75),
		Vector2(0.06, 0.6), Vector2(0.06, 0.4), Vector2(0.07, 0.2), Vector2(0.1, 0.0)],
	[Vector2(-0.45, 0.0), Vector2(-0.3, 0.25), Vector2(-0.24, 0.55), Vector2(-0.2, 0.85), Vector2(-0.1, 1.02), Vector2(0.15, 1.08),
		Vector2(0.45, 1.05), Vector2(0.68, 0.98), Vector2(0.8, 0.86), Vector2(0.7, 0.79), Vector2(0.45, 0.81), Vector2(0.2, 0.77),
		Vector2(0.08, 0.6), Vector2(0.04, 0.4), Vector2(0.04, 0.2), Vector2(0.08, 0.0)],
	[Vector2(-0.39, 0.0), Vector2(-0.22, 0.22), Vector2(-0.12, 0.45), Vector2(0.03, 0.60), Vector2(0.20, 0.68), Vector2(0.41, 0.69),
		Vector2(0.67, 0.59), Vector2(0.91, 0.36), Vector2(1.06, 0.13), Vector2(1.10, 0.005), Vector2(0.94, 0.045), Vector2(0.70, 0.22),
		Vector2(0.44, 0.30), Vector2(0.26, 0.25), Vector2(0.16, 0.11), Vector2(0.12, 0.0)],
	[Vector2(0.30, 0.0), Vector2(0.44, 0.02), Vector2(0.57, 0.045), Vector2(0.69, 0.053), Vector2(0.84, 0.06), Vector2(0.99, 0.08),
		Vector2(1.10, 0.095), Vector2(1.21, 0.074), Vector2(1.26, 0.035), Vector2(1.28, 0.0), Vector2(1.20, 0.008), Vector2(1.09, 0.024),
		Vector2(1.0, 0.028), Vector2(0.9, 0.022), Vector2(0.78, 0.014), Vector2(0.68, 0.0)],
]
const TIP_Z := [0.16, 0.8, 1.1, 1.28]   # 자세별 입술 끝 z(그림자 길이)
const TAPER := 0.39  # 양 끝에서 마루의 앞뒤 길이가 줄어드는 비율
const ROWS := 56
const COLS := 64
static var _meshes := {}
static var _water: ShaderMaterial
static var _shore: ShaderMaterial
static var _plane: PlaneMesh


static func _spline(ctrl: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for j in ROWS:
		var t := float(j) / (ROWS - 1) * (ctrl.size() - 1)
		var i := mini(int(t), ctrl.size() - 2)
		var f := t - i
		var p0: Vector2 = ctrl[maxi(i - 1, 0)]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[mini(i + 2, ctrl.size() - 1)]
		out.append(0.5 * (2.0 * p1 + (p2 - p0) * f + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * f * f + (3.0 * p1 - p0 - 3.0 * p2 + p3) * f * f * f))
	return out


## 가로 끝은 판정과 같은 곡률로 휜다.
## facing: 카메라가 앞쪽(달려오는 쪽)에 있으면 면 순서를 바꾼다(깊이를 쓰지 않는 반투명이라 그리는 순서 = 앞뒤, v4 2차).
static func _mesh(facing: bool) -> ArrayMesh:
	if _meshes.has(facing):
		return _meshes[facing]
	var prof: Array = []
	for p in BODY:
		prof.append(_spline(p))
	var bow_k := P.WAVE_BOW
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i in COLS:
		var u := float(i) / (COLS - 1)
		var x := u * 2.0 - 1.0
		var ax := absf(x)
		var h := pow(maxf(0.0, 1.0 - pow(ax, 2.2)), 0.8)
		var taper := 1.0 - TAPER * ax * ax * ax
		var bow := -bow_k * ax * ax   # 초승달 앞선(판정 wave_lag와 같다)
		for j in ROWS:
			var q: Array[Vector2] = []
			for k in 4:
				var p: Vector2 = prof[k][j]
				q.append(Vector2(p.x * taper + bow, p.y * maxf(h, 0.05)))
			st.set_uv(Vector2(u, float(j) / (ROWS - 1)))
			st.set_custom(0, Color(q[1].x, q[1].y, q[2].x, q[2].y))
			st.set_custom(1, Color(q[3].x, q[3].y, 0.0, 0.0))
			st.add_vertex(Vector3(x, q[0].y, q[0].x))
	# 먼 면부터: 뒤에서 볼 때 앞벽 → 밑면 → 뒷벽 → 꼭대기 / 앞에서 볼 때 뒷벽 → 밑면 → 앞벽 → 꼭대기
	var bands := [[0.77, 1.01], [0.57, 0.77], [0.0, 0.25], [0.25, 0.57]]
	if facing:
		bands = [[0.0, 0.25], [0.57, 0.77], [0.77, 1.01], [0.25, 0.57]]
	var order: Array = range(ROWS - 1) if facing else range(ROWS - 2, -1, -1)
	for band in bands:
		for j in order:
			var s := float(j) / (ROWS - 1)
			if s < band[0] or s >= band[1]:
				continue
			for i in COLS - 1:
				var a: int = i * ROWS + j
				var b: int = a + ROWS
				for k in [a, b, a + 1, a + 1, b, b + 1]:
					st.add_index(k)
	var m := st.commit()
	m.custom_aabb = AABB(Vector3(-1.2, -0.2, -0.6), Vector3(2.4, 1.5, 3.0))   # 셰이더가 모양을 바꾸므로 넉넉히
	_meshes[facing] = m
	return m


static func _material() -> ShaderMaterial:
	if _water == null:
		_water = ShaderMaterial.new()
		_water.shader = SHADER
		_water.set_shader_parameter(&"noise", load(P.DIR + "noise_flow.png"))
		_water.render_priority = 9
	return _water


## 양 끝의 짧은 밀물 자국과 착지 후의 잔물결을 같은 바닥에서 그린다.
static func _wash(parent: Node, start: Vector3, forward: Vector3, across: Vector3, half: float, depth: float, wait: float, travel: float) -> void:
	if _shore == null:
		_shore = ShaderMaterial.new()
		_shore.shader = WASH
		_shore.set_shader_parameter(&"noise", load(P.DIR + "noise_flow.png"))
		_shore.render_priority = 7
		_plane = PlaneMesh.new()
	var mi := MeshInstance3D.new()
	mi.name = &"ProTidalWash"
	mi.mesh = _plane
	mi.material_override = _shore
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.add_to_group(&"skill_vfx_3d")
	var length := depth * 1.18
	mi.global_transform = Transform3D(Basis(across * half, Vector3.UP, forward * length * 0.5),
			start + forward * length * 0.5 + Vector3.UP * 0.065)
	mi.set_instance_shader_parameter(&"bow", P.wave_lag(1.0, depth) / depth)
	mi.set_instance_shader_parameter(&"taper", P.WAVE_REACH * TAPER * P.wave_height(depth) / depth)
	mi.set_instance_shader_parameter(&"aim", wait)
	mi.set_instance_shader_parameter(&"impact", wait + travel)
	var tw := mi.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var life := wait + travel + 0.74
	tw.tween_method(func(t: float): mi.set_instance_shader_parameter(&"age", t), 0.0, life, life)
	tw.tween_callback(mi.queue_free)


static func _apply(mi: MeshInstance3D, pose: float, white: float, flow: float, fade: float, shade_k: float) -> void:
	mi.set_instance_shader_parameter(&"pose", pose)
	mi.set_instance_shader_parameter(&"white", white)
	mi.set_instance_shader_parameter(&"flow", flow)
	mi.set_instance_shader_parameter(&"fade", fade)
	mi.set_instance_shader_parameter(&"shade_k", shade_k)


static func run(parent: Node, start: Vector3, forward: Vector3, size: Vector2, wait: float, travel: float, on_step: Callable) -> void:
	var y := Vector3.UP
	var across := y.cross(forward).normalized()
	var half := size.y
	var depth := size.x
	var height := P.wave_height(depth)
	var reach := P.WAVE_REACH * height
	var run_end := maxf(depth - reach, depth * 0.4)
	var run_t := maxf(travel - P.WAVE_HANG - P.WAVE_SLAM, travel * 0.5)
	var hang := (travel - run_t) * P.WAVE_HANG / (P.WAVE_HANG + P.WAVE_SLAM)
	var slam := travel - run_t - hang
	# 카메라에 따라 높이와 그늘만 강조한다. 앞선이 닿는 지점은 고정한다.
	var toward := 0.0
	var cam := parent.get_viewport().get_camera_3d() if parent.is_inside_tree() else null
	if cam:
		var d := cam.global_position - start
		d.y = 0.0
		if d.length() > 0.01:
			toward = maxf(0.0, forward.dot(d.normalized()))
	var facing := toward > 0.3
	_wash(parent, start, forward, across, half, depth, wait, travel)
	var shade_k := 1.0 + 0.6 * toward
	var look_h := height * (1.0 + 0.15 * toward)
	var mat := _material()
	var waves: Array[MeshInstance3D] = []
	for layer in P.WAVE_LAYERS:
		var w := MeshInstance3D.new()
		w.name = &"ProTidalWave" if waves.is_empty() else &"ProTidalWaveBack"
		w.mesh = _mesh(facing)
		w.material_override = mat
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.extra_cull_margin = 8.0
		parent.add_child(w)
		w.add_to_group(&"skill_vfx_3d")
		w.set_instance_shader_parameter(&"across_repeat", half * 0.5)
		w.set_instance_shader_parameter(&"phase", float(layer[2]))
		waves.append(w)
	var shadow := P._wave_shadow(parent)
	var wake := P._wave_wake(parent, half)
	var place := func(front: float, rise: float, t: float, pose: float, white: float, speed: float, fade: float):
		var k := clampf(front / run_end, 0.0, 1.0)
		for i in waves.size():
			var layer: Array = P.WAVE_LAYERS[i]
			var H := look_h * float(layer[0])
			var r := clampf((rise - float(layer[3])) / (1.0 - float(layer[3])), 0.0, 1.3)
			var lag := float(layer[1]) * (height / P.WAVE_H) * (1.0 - 0.6 * k)
			var w := waves[i]
			w.global_basis = Basis(across * half * (1.0 - 0.06 * i), y * H * maxf(r, 0.02), forward * height)
			w.global_position = start + forward * (front - lag)
			_apply(w, pose, white, t, fade, shade_k)
		var seg := clampi(int(pose), 0, 2)
		var tip: float = lerpf(TIP_Z[seg], TIP_Z[seg + 1], clampf(pose - seg, 0.0, 1.0))
		var sh_len := (tip * height + 1.0) * clampf(rise, 0.0, 1.0) * (1.0 + 0.4 * toward)
		shadow.global_transform = Transform3D(Basis(across * half * 2.0, y, forward * sh_len) * Basis(Vector3.RIGHT, -PI / 2),
				start + forward * (front + sh_len * 0.5) + y * 0.04)
		# 그림자의 각진 끝이 내려오는 마루 위로 비치기 전에 걷는다.
		shadow.set_instance_shader_parameter(&"fade", clampf(rise, 0.0, 1.0) * fade * (1.0 - white) * (1.0 - smoothstep(1.18, 1.55, pose)))
		var tail := 3.0 + 14.0 * clampf(speed, 0.0, 0.25) / 0.25
		var crest := start + forward * (front + 0.2 * look_h) + y * look_h * clampf(rise, 0.0, 1.2) * 0.95
		wake.global_transform = Transform3D(Basis(across * half * 2.0, forward * tail + y * 0.12 * tail, across.cross(forward)), crest - forward * tail * 0.5)
		wake.set_instance_shader_parameter(&"bow", P.WAVE_BOW * height / tail)
		wake.set_instance_shader_parameter(&"flow", t)
		wake.set_instance_shader_parameter(&"aspect", tail / (half * 2.0))
		wake.set_instance_shader_parameter(&"fade", clampf(speed / 0.12, 0.0, 1.0) * fade * clampf((1.6 - pose) / 0.4, 0.0, 1.0))
	place.call(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0)
	# 빨려 들어감: 달려갈 자리의 물이 물벽 밑동으로 끌려온다(바닥 속도선) + 솟는 물안개
	P.emitter(parent, "speedline", Transform3D(P._dir_basis(across, -forward + y * 0.1), start + forward * 4.0 + y * 0.2), Vector3(half * 0.85, 0.0, 2.0), 40, 0.35, Vector2(0.5, 0.9), Vector2(8.0, 12.0), 0.0, 6.0, wait * 0.7)
	P.emitter(parent, "trail", Transform3D(P._dir_basis(across, y + forward * 0.1), start + y * 0.6), Vector3(half * 0.9, 0.0, 0.8), 40, 0.5, Vector2(2.0, 3.0), Vector2(7.0, 10.0), 6.0, 10.0, wait * 0.8, wait * 0.2)
	var tw := shadow.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	# 가. 솟음: 뒤로 살짝 빨려 들어가며 거의 수직인 물벽이 선다.
	tw.tween_method(func(v: float): place.call(-0.08 * height * sin(PI * v), v, v * wait, 0.0, 0.0, 0.0, 1.0), 0.0, 1.0, wait).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): P._wave_riders(parent, start, forward, across, half, run_end, run_t, height))
	# 나. 달림: 가속하며 처음 35% 동안 꼭대기가 앞으로 뻗어 ㄱ자가 된다.
	tw.tween_method(func(u: float):
		var front := run_end * P._wave_f(u)
		var speed := clampf(u / P.WAVE_ACCEL, 0.0, 1.0) * 0.2
		place.call(front, 1.0 + 0.5 * speed, wait + run_t * u, smoothstep(0.0, 0.35, u), 0.0, speed, 1.0)
		if on_step.is_valid():
			on_step.call(front), 0.0, 1.0, run_t)
	tw.tween_method(func(v: float): place.call(run_end, 1.1 + 0.08 * v, wait + run_t + v * hang, 1.0, 0.0, 0.2, 1.0), 0.0, 1.0, hang)
	# 다. 내려침: 꼭대기가 큰 호를 그리며 앞쪽 땅으로(가속, 12프레임).
	var t0 := wait + run_t + hang
	# 접촉 직전에는 입술만 거품이 난다. 첫 자국은 0.88 지점부터, 마지막 판정은 기존 종점에서.
	var slam_at := func(v: float): place.call(run_end, 1.18, t0 + v * slam, 1.0 + v * v, smoothstep(0.62, 1.0, v) * 0.14, 0.2, 1.0)
	tw.tween_method(slam_at, 0.0, 0.88, slam * 0.88)
	var contact := start + forward * depth
	tw.tween_callback(func(): _impact(parent, contact, forward, across, half, height))
	tw.tween_method(slam_at, 0.88, 1.0, slam * 0.12)
	tw.tween_callback(func():
		if on_step.is_valid():
			on_step.call(depth))
	tw.tween_method(func(v: float):
		var collapse := 1.0 - (1.0 - v) * (1.0 - v)
		place.call(run_end, 1.18, t0 + slam + v * 0.3, 2.0 + collapse, lerpf(0.14, 1.0, v),
				0.0, 1.0 - smoothstep(0.6, 1.0, v)), 0.0, 1.0, 0.3)
	tw.tween_callback(func():
		for w in waves:
			w.queue_free()
		wake.queue_free()
		shadow.queue_free())


## 물마루와 같은 초승달의 접선에서 앞쪽으로 짧게 부서진다.
static func _impact(parent: Node, contact: Vector3, forward: Vector3, across: Vector3, half: float, height: float) -> void:
	var y := Vector3.UP
	for k in 9:
		var o := (k - 4) * 0.21
		var at := contact + across * half * o - forward * ((P.WAVE_BOW + P.WAVE_REACH * TAPER * absf(o)) * height * o * o)
		var spread := forward + across * (o * 0.4)
		var j := 0.5 + 0.5 * sin(k * 3.63 + 0.43)
		var dl := 0.014 + 0.075 * absf(o) + 0.018 * j
		var span := Vector3(half * 0.12, 0.15, 0.44)
		P.emitter(parent, "spray", Transform3D(P._dir_basis(across, y + spread * 0.72), at + y * 0.56),
				span, 6 + k % 3, 0.29, Vector2(1.30, 2.5 + 0.4 * j), Vector2(6.0, 10.4 + 2.9 * j), 32.0, 18.0, 0.025, dl, 0.86)
		P.emitter(parent, "foam", Transform3D(P._dir_basis(across, spread + y * 0.13), at + y * 0.18),
				span, 5, 0.35, Vector2(0.9, 1.7), Vector2(3.2, 6.6 + 1.5 * j), 3.0, 9.0, 0.04, dl, 0.82)
		P.emitter(parent, "spray_drop", Transform3D(P._dir_basis(across, y + spread * 0.54), at + y * 0.38),
				span, 18, 0.43, Vector2(0.15, 0.31), Vector2(7.0, 13.0 + 2.0 * j), 38.0, 31.0, 0.045, dl, 0.95)
	P.flash(parent, contact + y * 1.0, Color("8fd7f7"), 2.0, half, 0.05, 0.28)
	if Time.get_ticks_msec() >= P._shake_until_ms:  # 여러 명이 동시에 써도 흔들림은 한 번
		P._shake_until_ms = Time.get_ticks_msec() + 500
		ElementSkills3D._shake(parent, 0.3, 0.45)
