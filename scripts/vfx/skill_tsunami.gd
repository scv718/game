extends RefCounted
## 2026-12-24 해일 v6(검토: v5는 바닥에 깔린 천처럼 보이다 한 번에 사라졌고, 넘어지는 동작과 충격이 약했다).
## 몸통 = 메시 하나에 단면 네 자세를 저장하고 이어 바꾼다: 0 솟음(거의 수직 벽) → 1 ㄱ자(등 수직, 꼭대기가 높이의 0.78배 앞으로,
## 밑은 비고 짙은 그늘) → 2 내려침(꼭대기가 큰 호로 앞쪽 땅에 꽂힘, 0.2초 = 12프레임) → 3 무너짐(뒷벽이 앞으로 무너져 들어가며
## 닿은 선부터 흰 물살로, 0.3초). 충돌 = 같은 셰이더의 둥글게 말린 물살 띠 하나(파도 폭 전체, 파도 높이만큼 솟아 앞으로 구른다) + 물보라.
## 판정·시점·수치는 그대로: 달림 동안 on_step(앞발), 꼭대기가 땅에 닿는 순간(시전 + delay + travel) on_step(depth).
## 확인 도구와 결과: D:/game-art/skill-wave-20261223/v6/README.md

const SHADER := preload("res://shaders/skill_tsunami.gdshader")
const P := preload("res://scripts/vfx/skill_pro.gd")
const VOL := preload("res://scripts/vfx/skill_pro_vol.gd")

# 단면 (앞으로 z, 위로 y), 파도 높이 단위. 점 순서는 네 자세가 같다: 뒷발 → 뒷벽 → 꼭대기 → 입술 끝(8) → 꺾인 밑면 → 앞벽 → 앞발.
const BODY := [
	[Vector2(-0.45, 0.0), Vector2(-0.32, 0.25), Vector2(-0.24, 0.55), Vector2(-0.18, 0.8), Vector2(-0.12, 0.95), Vector2(0.0, 1.0),
		Vector2(0.08, 0.98), Vector2(0.14, 0.93), Vector2(0.16, 0.86), Vector2(0.12, 0.82), Vector2(0.08, 0.8), Vector2(0.05, 0.75),
		Vector2(0.06, 0.6), Vector2(0.06, 0.4), Vector2(0.07, 0.2), Vector2(0.1, 0.0)],
	[Vector2(-0.45, 0.0), Vector2(-0.3, 0.25), Vector2(-0.24, 0.55), Vector2(-0.2, 0.85), Vector2(-0.1, 1.02), Vector2(0.15, 1.08),
		Vector2(0.45, 1.05), Vector2(0.68, 0.98), Vector2(0.8, 0.86), Vector2(0.7, 0.79), Vector2(0.45, 0.81), Vector2(0.2, 0.77),
		Vector2(0.08, 0.6), Vector2(0.04, 0.4), Vector2(0.04, 0.2), Vector2(0.08, 0.0)],
	[Vector2(-0.45, 0.0), Vector2(-0.3, 0.25), Vector2(-0.22, 0.5), Vector2(-0.12, 0.75), Vector2(0.05, 0.9), Vector2(0.35, 0.93),
		Vector2(0.65, 0.82), Vector2(0.9, 0.56), Vector2(1.06, 0.26), Vector2(1.1, 0.02), Vector2(0.95, 0.1), Vector2(0.7, 0.3),
		Vector2(0.4, 0.42), Vector2(0.15, 0.38), Vector2(0.08, 0.2), Vector2(0.1, 0.0)],
	[Vector2(-0.1, 0.0), Vector2(0.05, 0.15), Vector2(0.2, 0.3), Vector2(0.38, 0.42), Vector2(0.6, 0.5), Vector2(0.85, 0.5),
		Vector2(1.05, 0.42), Vector2(1.2, 0.3), Vector2(1.28, 0.15), Vector2(1.3, 0.02), Vector2(1.2, 0.06), Vector2(1.05, 0.14),
		Vector2(0.85, 0.2), Vector2(0.6, 0.2), Vector2(0.4, 0.12), Vector2(0.3, 0.0)],
]
# 충돌 물살 띠(닿은 선 = z 0): 0 막 터짐 → 1 파도 높이만큼 솟아 앞으로 말린 흰 물벽 → 2 앞으로 구름 → 3 더 앞으로 구르며 낮아짐(말린 모양 유지: 낮고 넓게 펴면 위에서 흰 담요였다, a3)
const ROLL := [
	[Vector2(-0.3, 0.0), Vector2(-0.25, 0.1), Vector2(-0.2, 0.2), Vector2(-0.12, 0.28), Vector2(-0.04, 0.33), Vector2(0.05, 0.34),
		Vector2(0.12, 0.3), Vector2(0.18, 0.24), Vector2(0.2, 0.16), Vector2(0.17, 0.1), Vector2(0.12, 0.1), Vector2(0.07, 0.12),
		Vector2(0.04, 0.1), Vector2(0.04, 0.06), Vector2(0.05, 0.03), Vector2(0.08, 0.0)],
	[Vector2(-0.4, 0.0), Vector2(-0.38, 0.3), Vector2(-0.32, 0.6), Vector2(-0.22, 0.88), Vector2(-0.05, 1.02), Vector2(0.18, 1.05),
		Vector2(0.38, 0.95), Vector2(0.5, 0.78), Vector2(0.52, 0.6), Vector2(0.42, 0.55), Vector2(0.3, 0.6), Vector2(0.18, 0.55),
		Vector2(0.1, 0.4), Vector2(0.06, 0.25), Vector2(0.06, 0.1), Vector2(0.1, 0.0)],
	[Vector2(0.2, 0.0), Vector2(0.15, 0.25), Vector2(0.2, 0.5), Vector2(0.35, 0.72), Vector2(0.6, 0.85), Vector2(0.9, 0.85),
		Vector2(1.15, 0.7), Vector2(1.3, 0.48), Vector2(1.32, 0.25), Vector2(1.2, 0.12), Vector2(1.05, 0.2), Vector2(0.9, 0.3),
		Vector2(0.75, 0.25), Vector2(0.65, 0.12), Vector2(0.62, 0.04), Vector2(0.7, 0.0)],
	[Vector2(0.65, 0.0), Vector2(0.6, 0.18), Vector2(0.65, 0.35), Vector2(0.8, 0.5), Vector2(1.05, 0.6), Vector2(1.35, 0.6),
		Vector2(1.6, 0.49), Vector2(1.75, 0.34), Vector2(1.77, 0.18), Vector2(1.65, 0.08), Vector2(1.5, 0.14), Vector2(1.35, 0.21),
		Vector2(1.2, 0.18), Vector2(1.1, 0.08), Vector2(1.07, 0.03), Vector2(1.15, 0.0)],
]
const TIP_Z := [0.16, 0.8, 1.1, 1.3]   # 자세별 입술 끝 z(그림자 길이)
const ROWS := 56
const COLS := 64
static var _meshes := {}
static var _mats := {}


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


## 네 자세를 담은 판. x -1~1. roll: 충돌 물살(양 끝까지 높이를 거의 유지).
## facing: 카메라가 앞쪽(달려오는 쪽)에 있으면 면 순서를 바꾼다(깊이를 쓰지 않는 반투명이라 그리는 순서 = 앞뒤, v4 2차).
static func mesh(roll: bool, facing: bool) -> ArrayMesh:
	var key := "%s|%s" % [roll, facing]
	if _meshes.has(key):
		return _meshes[key]
	var src: Array = ROLL if roll else BODY
	var prof: Array = []
	for p in src:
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
		var h := pow(maxf(0.0, 1.0 - pow(ax, 2.6 if roll else 2.2)), 0.6 if roll else 0.8)   # v7: 물살 양 끝도 낮아져 네모난 끝이 없다
		var zs := lerpf(1.0, 0.8 if roll else 0.45, ax * ax)
		var bow := -bow_k * ax * ax   # 초승달 앞선(판정 wave_lag와 같다)
		for j in ROWS:
			var q: Array[Vector2] = []
			for k in 4:
				var p: Vector2 = prof[k][j]
				q.append(Vector2(p.x * zs + bow, p.y * maxf(h, 0.05)))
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
	_meshes[key] = m
	return m


## roll: 충돌 물살은 흰 물이 앞쪽 거의 전부를 덮고(far_z 짧게) 뒤·밑만 물빛이 남는다.
static func _material(half: float, roll := false) -> ShaderMaterial:
	var m: ShaderMaterial = _mats.get(roll)
	if m == null:
		m = ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter(&"noise", load(P.DIR + "noise_flow.png"))
		if roll:   # 흰 물벽, 몸통보다 앞에 그린다(둘 다 적 공격 예고 11보다 아래)
			m.set_shader_parameter(&"roll_break", 1.0)   # v7: v6의 매끈한 연하늘 통(roll_white)은 천·판처럼 보였다 → 늘 부서진 백파
			m.set_shader_parameter(&"far_z", 100.0)   # white는 끝에서 찢겨 사라지는 데만 쓴다(닿은 선부터 희어지는 건 몸통만)
			m.render_priority = 10
		else:
			m.render_priority = 9
		_mats[roll] = m
	m.set_shader_parameter(&"across_repeat", half * 0.5)
	return m


static func _apply(mi: MeshInstance3D, pose: float, white: float, flow: float, fade: float, reach_k := 1.0, shade_k := 1.0) -> void:
	mi.set_instance_shader_parameter(&"pose", pose)
	mi.set_instance_shader_parameter(&"white", white)
	mi.set_instance_shader_parameter(&"flow", flow)
	mi.set_instance_shader_parameter(&"fade", fade)
	mi.set_instance_shader_parameter(&"reach_k", reach_k)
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
	# 카메라 쪽(화면 아래)으로 달리면 위에서 내려다봐 ㄱ자가 납작하다 → 그 방향일수록 꼭대기를 더 앞으로, 밑 그늘과 땅 그림자를 키운다(판정과 무관).
	var toward := 0.0
	var cam := parent.get_viewport().get_camera_3d() if parent.is_inside_tree() else null
	if cam:
		var d := cam.global_position - start
		d.y = 0.0
		if d.length() > 0.01:
			toward = maxf(0.0, forward.dot(d.normalized()))
	var facing := toward > 0.3
	var reach_k := 1.0 + 0.35 * toward
	var shade_k := 1.0 + 0.6 * toward
	var look_h := height * (1.0 + 0.15 * toward)
	var mat := _material(half)
	var waves: Array[MeshInstance3D] = []
	for layer in P.WAVE_LAYERS:
		var w := MeshInstance3D.new()
		w.name = &"ProTidalWave" if waves.is_empty() else &"ProTidalWaveBack"
		w.mesh = mesh(false, facing)
		w.material_override = mat
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		w.extra_cull_margin = 8.0
		parent.add_child(w)
		w.add_to_group(&"skill_vfx_3d")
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
			w.global_basis = Basis(across * half * (1.0 - 0.06 * i), y * H * maxf(r, 0.02), forward * H)
			w.global_position = start + forward * (front - lag)
			_apply(w, pose, white, t, fade, reach_k, shade_k)
		var seg := clampi(int(pose), 0, 2)
		var tip: float = lerpf(TIP_Z[seg], TIP_Z[seg + 1], clampf(pose - seg, 0.0, 1.0))
		var sh_len := (tip * look_h * reach_k + 1.0) * clampf(rise, 0.0, 1.0) * (1.0 + 0.4 * toward)
		shadow.global_transform = Transform3D(Basis(across * half * 2.0, y, forward * sh_len) * Basis(Vector3.RIGHT, -PI / 2),
				start + forward * (front + sh_len * 0.5) + y * 0.04)
		# fix7: 닿는 프레임(f94)에 그림자·물꼬리 판이 반쯤 남아 반투명 회색 사다리꼴로 보였다 → 내려침 끝 무렵 먼저 사라진다
		shadow.set_instance_shader_parameter(&"fade", clampf(rise, 0.0, 1.0) * fade * (1.0 - white) * (1.0 - smoothstep(1.7, 1.95, pose)))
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
	# v7 검토 2: 닿는 프레임에 반투명 사다리꼴 → 꼭대기가 땅에 닿기 직전(마지막 12%)부터 쪼개지기 시작
	var slam_at := func(v: float): place.call(run_end, 1.18, t0 + v * slam, 1.0 + v * v, maxf(0.0, (v - 0.88) / 0.12) * 0.5, 0.2, 1.0)
	tw.tween_method(slam_at, 0.0, 0.88, slam * 0.88)
	var contact := start + forward * (run_end + TIP_Z[2] * look_h * reach_k * 0.95)
	tw.tween_callback(func(): _impact(parent, contact, forward, across, half, look_h, facing))
	tw.tween_method(slam_at, 0.88, 1.0, slam * 0.12)
	# 라. 닿는 순간 판정(시점 그대로) → 뒷벽이 0.3초에 걸쳐 앞으로 무너져 들어가며 닿은 선부터 흰 물살로 바뀌어 찢긴다.
	tw.tween_callback(func():
		if on_step.is_valid():
			on_step.call(depth))
	tw.tween_method(func(v: float): place.call(run_end, 1.18, t0 + slam + v * 0.3, 2.0 + v, minf(1.0, 0.5 + sqrt(v) * 0.7), 0.0, 1.0), 0.0, 1.0, 0.3)   # v7: 닿자마자 덩이로 쪼개지기 시작(0.25초 동안 무너짐은 그대로)
	tw.tween_callback(func():
		for w in waves:
			w.queue_free()
		wake.queue_free()
		shadow.queue_free())


## 충돌: 파도 폭 전체에 이어진 흰 물살 띠가 파도 높이만큼 솟아 앞으로 말려 구르며 퍼진다(몸통과 같은 셰이더 = 같은 색) + 물보라·물방울.
static func _impact(parent: Node, contact: Vector3, forward: Vector3, across: Vector3, half: float, H: float, facing: bool) -> void:
	var y := Vector3.UP
	var roll := MeshInstance3D.new()
	roll.name = &"ProTidalRoll"
	roll.mesh = mesh(true, facing)
	roll.material_override = _material(half, true)
	roll.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	roll.extra_cull_margin = 8.0
	parent.add_child(roll)
	roll.add_to_group(&"skill_vfx_3d")
	roll.global_transform = Transform3D(Basis(across * half * 1.02, y * H * 1.1, forward * H), contact)
	roll.set_instance_shader_parameter(&"phase", 2.3)
	var step := func(v: float):   # v 0~2 = 자세. v7: 0.35초 안에 구멍이 커져 물보라로 흩어진다(적이 다시 보이게)
		_apply(roll, v, clampf((v - 0.7) / 1.3, 0.0, 1.0), v * 0.6, 1.0)
	step.call(0.0)
	var tw := roll.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(step, 0.0, 1.0, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(step, 1.0, 2.0, 0.15)   # fix2: f103~ 공중에 남은 덩이 → 더 빨리 흩어진다(f96~102는 그대로)
	tw.tween_callback(roll.queue_free)
	# 물기둥: 닿은 선을 따라 파도 높이만큼 7개, 가운데부터 바깥으로 0.03초씩 어긋나며 솟는다
	for k in 7:
		var o := k - 3
		var at := contact + across * half * 0.27 * o + forward * (0.3 * sin(o * 2.1))
		var hk := H * (1.05 - 0.05 * absi(o) + 0.08 * sin(o * 3.7))
		var dl := 0.0   # fix2: 바깥 기둥이 늦게 시작해 파란 막대가 남았다 → 모두 함께 솟고 함께 사라진다
		VOL.shell(parent, VOL.tube(0.25, 0.7, 1.3), "water", Transform3D(Basis.IDENTITY.scaled(Vector3(1.7, hk, 1.7)), at), 0.16, dl, 0.4, Vector3(0.6, 0.05, 0.6), 0.08, 0.1, 1.8)   # 검토 2: 아래 파란 꼬리가 남았다 → 짧게, 처음부터 함께 사라진다
		VOL.shell(parent, VOL.tube(0.16, 0.45, 1.2), "water_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(1.1, hk * 1.08, 1.1)), at), 0.14, dl, -0.5, Vector3(0.5, 0.05, 0.5), 0.07, 0.1, 2.2)
		P.emitter(parent, "spray", Transform3D(P._dir_basis(across, y), at + y * hk * 0.8), 0.8, 6, 0.3, Vector2(1.6, 2.4), Vector2(1.0, 3.0), 40.0, 40.0, 0.0, dl + 0.1, 0.9)   # 검토 2: 공중에 떠 있었다 → 작게, 무겁게, 짧게
	# 뒷벽이 무너지며 큰 물 덩이로 쪼개져 앞으로 쏟아진다(v6: 회색 줄무늬 판)
	var line := P._dir_basis(across, y + forward * 0.35)
	var v0 := sqrt(2.0 * 9.0 * H)
	var wall := contact - forward * H * 0.9 + y * H * 0.75
	# b3: 폭 전체 상자 하나에서 뿜으면 위에서 네모난 구름 → 덩이 6개를 가운데부터 어긋나게, 크기·높이·앞뒤를 제각각
	for k in 6:
		var o := (k - 2.5) / 2.5
		var j := 0.5 + 0.5 * sin(k * 2.7 + 0.4)
		var w := half * (0.1 + 0.08 * j)
		var dl := 0.02 + 0.03 * absf(o) * 2.5
		var base := contact + across * half * 0.8 * o
		P.emitter(parent, "spray", Transform3D(P._dir_basis(across, forward + y * 0.2), wall + across * half * 0.8 * o + forward * (j - 0.5) * 2.0), Vector3(w, H * 0.15, 0.6), 4 + int(3 * j), 0.32, Vector2(2.0, 3.0 + 0.8 * j), Vector2(4.0, 7.0), 45.0, 25.0, 0.1, dl)
		P.emitter(parent, "spray", Transform3D(line, base + y * 1.5 + forward * (j - 0.5) * 2.5), Vector3(w, 0.4, 0.6), 8 + int(6 * j), 0.32 + 0.06 * j, Vector2(2.2, 3.2 + 0.8 * j), Vector2(v0 * (0.3 + 0.2 * j), v0 * (0.5 + 0.2 * j)), 40.0, 30.0, 0.0, dl, 0.9)
		P.emitter(parent, "foam", Transform3D(P._dir_basis(across, forward + y * 0.05), base + y * 0.3), Vector3(w, 0.0, 0.5), 4 + int(4 * j), 0.3 + 0.08 * j, Vector2(1.4, 2.4), Vector2(6.0 + 4.0 * j, 10.0 + 5.0 * j), 0.0, 20.0, 0.0, dl + 0.05, 0.8)
	P.emitter(parent, "spray_drop", Transform3D(P._dir_basis(across, forward + y * 0.1), wall), Vector3(half * 0.85, H * 0.2, 0.6), 80, 0.3, Vector2(0.18, 0.34), Vector2(3.0, 7.0), 50.0, 30.0, 0.15, 0.03)
	P.flash(parent, contact + y * 2.0, Color("bfe6ff"), 4.0, half * 1.4, 0.05, 0.35)
	P.emitter(parent, "spray_drop", Transform3D(line, contact + y * 1.0), Vector3(half * 0.9, 0.3, 0.6), 200, 0.38, Vector2(0.12, 0.24), Vector2(v0 * 0.45, v0 * 0.8), 50.0, 35.0, 0.0, 0.03, 0.9)
	P.emitter(parent, "rock", Transform3D(P._dir_basis(across, y), contact + y * 0.3), Vector3(half * 0.85, 0.2, 0.8), 80, 1.0, Vector2(0.45, 0.95), Vector2(8.0, 14.0), 18.0, 45.0, 0.0, 0.0, 1.0)
	P.emitter(parent, "rock", Transform3D(P._dir_basis(across, y + forward * 0.5), contact + y * 0.2), Vector3(half * 0.85, 0.1, 0.6), 60, 0.8, Vector2(0.2, 0.4), Vector2(5.0, 10.0), 18.0, 35.0, 0.0, 0.02, 1.0)
	# 갈라진 땅: 물이 빠진 뒤(약 0.4초)에도 1초 넘게 남는다
	P.ground(parent, "crack", contact + y * 0.07, Basis(across * half * 2.0, y, forward * H * 1.4), 2.2, 0.06, 0.25, 0.0,
			Color(0.05, 0.04, 0.035, 0.92), Color("5fc8ee"), Color("e8fbff"))
	# 젖은 자국: 짙은 물빛만 옅게(a6: 흰 거품 바닥 무늬가 위에서 흰 담요처럼 남았다)
	P.ground(parent, "wash", contact + forward * H * 0.6 + y * 0.06, Basis(across * half * 2.0, y, forward * H * 1.2), 1.4, 0.3, 0.5, 0.0,
			Color(0.03, 0.1, 0.18, 0.35), Color("3f8fb8"), Color("8fcfe8"))
	if Time.get_ticks_msec() >= P._shake_until_ms:  # 여러 명이 동시에 써도 흔들림은 한 번
		P._shake_until_ms = Time.get_ticks_msec() + 500
		ElementSkills3D._shake(parent, 0.3, 0.45)
