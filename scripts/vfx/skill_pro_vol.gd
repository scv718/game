extends RefCounted

## 2026-12-24 v2(검토: "대부분 납작한 흰색이나 단색 띠 한 겹"): 상용 게임 이펙트의 기본 재료 = 부피 있는 메시 + 흐르는 무늬 + 녹아 사라짐.
## 깔때기·기둥·고리 벽·나선 판·바람 날·번개 가지를 같은 셰이더 하나로 그리고, 색은 세 단(어두운 테 → 속성색 몸통 → 밝은 심)으로 칠한다.
## 흰색은 무늬가 가장 짙은 곳(심)에만 나온다. 겹(shell)마다 크기·속도·무늬가 달라 부피가 생긴다.
const NOISE := preload("res://assets/vfx/pro/noise_flow.png")
const SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, %s;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 c_dark : source_color = vec4(0.0, 0.2, 0.3, 1.0);
uniform vec4 c_body : source_color = vec4(0.2, 0.7, 0.8, 1.0);
uniform vec4 c_core : source_color = vec4(1.0);
uniform float energy = 1.0;
uniform float opacity = 1.0;
uniform vec2 tile = vec2(3.0, 1.0);
uniform vec2 scroll = vec2(0.0, -1.0);
uniform float twist = 0.0;
uniform float v_in = 0.15;
uniform float v_out = 0.3;
uniform float soft = 0.6;
uniform float hot_from = 0.62;
uniform float streak = 0.0;
uniform float arms = 0.0;
uniform float arm_twist = 1.5;
instance uniform float t = 0.0;
instance uniform float age = 0.0;
instance uniform float fade = 1.0;
void fragment() {
	vec2 uv = vec2(UV.x * tile.x + UV.y * twist, UV.y * tile.y);
	float n = texture(noise, uv * vec2(1.0, 1.0 - streak * 0.8) + scroll * t).r;
	float n2 = texture(noise, uv * vec2(2.1, 1.7) + scroll * t * 1.6 + vec2(0.37, 0.11)).g;
	float m = clamp(n * 0.72 + n2 * 0.5 - 0.12, 0.0, 1.0);
	float arm = 0.0;
	if (arms > 0.0) {   // 소용돌이 나선 물결(물판이 돌면 안으로 감겨 드는 것처럼 보인다)
		float sp = fract(UV.x * arms + UV.y * arm_twist + (n - 0.5) * 0.3);
		arm = (1.0 - smoothstep(0.05, 0.2, abs(sp - 0.5))) * smoothstep(0.08, 0.35, UV.y);
		m = max(m, arm * 0.85);
	}
	float ends = smoothstep(0.0, v_in, UV.y) * smoothstep(1.0, 1.0 - v_out, UV.y);
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float sil = mix(1.0, smoothstep(0.0, 0.55, facing), soft);
	float th = age * 1.15 - 0.08;
	float er = smoothstep(th, th + 0.22, m);
	float hot = max(smoothstep(hot_from, hot_from + 0.26, m), arm * 0.8) * (1.0 - age * 0.8);
	vec3 col = mix(c_dark.rgb, c_body.rgb, smoothstep(0.15, 0.55, m));
	col = mix(col, c_core.rgb, hot);
	ALBEDO = col * energy;
	ALPHA = clamp(er * ends * sil * opacity * fade * (0.5 + 0.5 * m), 0.0, 1.0);
}
"""
## 이름: {blend, dark, body, core, energy, opacity, tile, scroll, twist, v_in, v_out, soft, hot, streak, over(몸 위로 비침)}
const LOOKS := {
	# 바람: 청록 몸통, 흰 심은 가장 짙은 결에만
	"wind": {"dark": Color(0.05, 0.32, 0.34), "body": Color(0.28, 0.82, 0.74), "core": Color(0.86, 1.0, 0.96), "opacity": 0.9, "soft": 0.35, "tile": Vector2(4, 1.5), "scroll": Vector2(-1.6, -0.6), "twist": 1.2, "streak": 0.6},
	"wind_glow": {"over": true, "blend": "add", "dark": Color(0.0, 0.18, 0.16), "body": Color(0.15, 0.6, 0.52), "core": Color(0.75, 1.0, 0.92), "energy": 1.3, "opacity": 0.9, "tile": Vector2(5, 1), "scroll": Vector2(-2.4, -0.4), "twist": 1.6, "streak": 0.8},
	"wind_shade": {"dark": Color(0.03, 0.12, 0.13), "body": Color(0.1, 0.3, 0.3), "core": Color(0.3, 0.6, 0.55), "opacity": 0.55, "tile": Vector2(3, 1), "scroll": Vector2(-1.2, -0.5), "twist": 0.8, "soft": 0.3},
	"dirt": {"dark": Color(0.2, 0.14, 0.08), "body": Color(0.48, 0.38, 0.25), "core": Color(0.72, 0.62, 0.45), "opacity": 0.9, "soft": 0.3, "tile": Vector2(4, 1.2), "scroll": Vector2(-1.4, -0.8), "twist": 1.0, "hot": 0.8},
	# 물: 짙은 남색 → 물빛 → 흰 거품
	"water": {"dark": Color(0.02, 0.14, 0.32), "body": Color(0.08, 0.45, 0.78), "core": Color(0.82, 0.96, 1.0), "opacity": 0.95, "tile": Vector2(4, 1.2), "scroll": Vector2(-0.8, -1.2), "twist": 0.6, "hot": 0.66, "soft": 0.25, "v_in": 0.05, "v_out": 0.45},
	"water_glow": {"blend": "add", "dark": Color(0.0, 0.05, 0.12), "body": Color(0.05, 0.35, 0.6), "core": Color(0.6, 0.92, 1.0), "energy": 1.4, "opacity": 0.9, "tile": Vector2(5, 1), "scroll": Vector2(-1.4, -1.6), "twist": 0.8},
	"water_deep": {"dark": Color(0.01, 0.06, 0.16), "body": Color(0.04, 0.24, 0.48), "core": Color(0.3, 0.7, 0.9), "opacity": 0.85, "tile": Vector2(3, 1), "scroll": Vector2(-0.6, -0.8), "twist": 0.8, "soft": 0.2, "hot": 0.75},
	# 불
	"fire": {"blend": "add", "dark": Color(0.35, 0.04, 0.0), "body": Color(1.0, 0.36, 0.05), "core": Color(1.0, 0.88, 0.5), "energy": 1.6, "opacity": 1.0, "tile": Vector2(4, 1), "scroll": Vector2(0.0, -2.2), "twist": 0.3, "v_in": 0.05, "v_out": 0.45, "streak": 0.5, "hot": 0.55},
	"fire_body": {"dark": Color(0.25, 0.03, 0.0), "body": Color(0.85, 0.25, 0.04), "core": Color(1.0, 0.7, 0.3), "opacity": 0.85, "tile": Vector2(5, 1), "scroll": Vector2(0.0, -2.0), "twist": 0.2, "v_in": 0.03, "v_out": 0.5, "streak": 0.5},
	"water_whirl": {"dark": Color(0.02, 0.16, 0.36), "body": Color(0.08, 0.45, 0.78), "core": Color(0.85, 0.97, 1.0), "opacity": 0.92, "tile": Vector2(4, 1.2), "scroll": Vector2(-0.6, -1.0), "twist": 0.8, "hot": 0.7, "soft": 0.2, "arms": 4.0, "arm_twist": 1.3},
	# 번개
	"spark": {"blend": "add", "dark": Color(0.15, 0.05, 0.4), "body": Color(0.55, 0.32, 1.0), "core": Color(0.95, 0.9, 1.0), "energy": 2.0, "opacity": 1.0, "tile": Vector2(1, 3), "scroll": Vector2(0.0, -6.0), "v_in": 0.02, "v_out": 0.12, "soft": 0.0, "hot": 0.45, "over": true},
	"spark_body": {"blend": "add", "dark": Color(0.12, 0.04, 0.3), "body": Color(0.5, 0.3, 1.0), "core": Color(0.92, 0.86, 1.0), "energy": 1.5, "opacity": 0.85, "tile": Vector2(5, 1), "scroll": Vector2(0.7, -4.0), "twist": 1.8, "v_in": 0.1, "v_out": 0.35, "soft": 0.5, "hot": 0.55, "streak": 0.8, "over": true},
	"spark_dome": {"blend": "add", "dark": Color(0.05, 0.02, 0.14), "body": Color(0.3, 0.16, 0.6), "core": Color(0.8, 0.7, 1.0), "energy": 1.0, "opacity": 0.55, "tile": Vector2(6, 2), "scroll": Vector2(0.3, -1.5), "twist": 0.6, "v_in": 0.05, "v_out": 0.4, "soft": 0.7, "hot": 0.7},
	# 흙·돌
	"dust": {"dark": Color(0.22, 0.16, 0.1), "body": Color(0.52, 0.42, 0.29), "core": Color(0.78, 0.68, 0.5), "opacity": 0.95, "soft": 0.2, "tile": Vector2(5, 1), "scroll": Vector2(-0.3, -0.6), "twist": 0.3, "hot": 0.78},
	"magma": {"blend": "add", "dark": Color(0.2, 0.03, 0.0), "body": Color(0.95, 0.35, 0.05), "core": Color(1.0, 0.85, 0.45), "energy": 1.5, "opacity": 1.0, "tile": Vector2(6, 1), "scroll": Vector2(0.0, -0.5), "v_in": 0.05, "v_out": 0.2, "soft": 0.0},
	"magma_crack": {"blend": "add", "dark": Color(0.4, 0.06, 0.0), "body": Color(1.0, 0.45, 0.08), "core": Color(1.0, 0.9, 0.55), "energy": 2.0, "opacity": 1.0, "tile": Vector2(1, 2), "scroll": Vector2(0.0, -1.5), "v_in": 0.02, "v_out": 0.15, "soft": 0.0, "hot": 0.5, "over": true},
	"dust_bright": {"dark": Color(0.36, 0.27, 0.17), "body": Color(0.7, 0.58, 0.4), "core": Color(1.0, 0.85, 0.6), "opacity": 1.0, "soft": 0.2, "tile": Vector2(5, 1), "scroll": Vector2(-0.3, -0.6), "twist": 0.3, "hot": 0.6},
	# 얼음
	"frost_glow": {"blend": "add", "dark": Color(0.02, 0.08, 0.16), "body": Color(0.25, 0.55, 0.85), "core": Color(0.85, 0.97, 1.0), "energy": 1.3, "opacity": 0.85, "tile": Vector2(5, 1), "scroll": Vector2(-0.4, -1.2), "twist": 0.4, "hot": 0.6},
	# 6묶음 전설: 황금(란·발테르 불멸), 강철(발테르), 흑철(카르딘: 검은 날에 붉은 달군 날끝)
	"gold": {"blend": "add", "dark": Color(0.3, 0.14, 0.0), "body": Color(1.0, 0.66, 0.12), "core": Color(1.0, 0.95, 0.7), "energy": 1.6, "opacity": 1.0, "tile": Vector2(5, 1), "scroll": Vector2(0.4, -2.0), "twist": 0.6, "v_in": 0.04, "v_out": 0.35, "streak": 0.6, "hot": 0.55, "over": true},
	"gold_body": {"dark": Color(0.28, 0.14, 0.02), "body": Color(0.86, 0.56, 0.12), "core": Color(1.0, 0.88, 0.5), "opacity": 0.85, "tile": Vector2(4, 1), "scroll": Vector2(-0.3, -1.4), "twist": 0.5, "v_in": 0.05, "v_out": 0.45, "soft": 0.3, "hot": 0.7},
	"steel": {"blend": "add", "dark": Color(0.06, 0.1, 0.18), "body": Color(0.5, 0.68, 0.92), "core": Color(0.95, 0.98, 1.0), "energy": 1.4, "opacity": 1.0, "tile": Vector2(1, 4), "scroll": Vector2(0.0, -3.0), "v_in": 0.02, "v_out": 0.2, "soft": 0.0, "hot": 0.5, "streak": 0.8, "over": true},
	"iron": {"dark": Color(0.08, 0.06, 0.08), "body": Color(0.32, 0.26, 0.32), "core": Color(1.0, 0.32, 0.16), "opacity": 0.95, "tile": Vector2(1, 3), "scroll": Vector2(0.0, -2.0), "v_in": 0.02, "v_out": 0.25, "soft": 0.1, "hot": 0.62, "streak": 0.7},
	"iron_glow": {"blend": "add", "dark": Color(0.12, 0.0, 0.0), "body": Color(0.7, 0.1, 0.05), "core": Color(1.0, 0.55, 0.35), "energy": 1.6, "opacity": 1.0, "tile": Vector2(1, 3), "scroll": Vector2(0.0, -3.0), "v_in": 0.02, "v_out": 0.2, "soft": 0.0, "hot": 0.55, "over": true},
	"frost": {"dark": Color(0.2, 0.42, 0.62), "body": Color(0.55, 0.82, 0.98), "core": Color(0.95, 1.0, 1.0), "opacity": 0.75, "tile": Vector2(5, 1), "scroll": Vector2(-0.4, -0.8), "twist": 0.3},
}
static var _mats := {}
static var _shaders := {}
static var _meshes := {}


static func material(look: String) -> ShaderMaterial:
	if _mats.has(look):
		return _mats[look]
	var lk: Dictionary = LOOKS[look]
	var add := str(lk.get("blend", "mix")) == "add"
	var mode := ("blend_add" if add else "blend_mix") + (", depth_test_disabled" if lk.get("over", false) else "")
	# 같은 그리기 방식이면 셰이더 하나를 같이 쓴다: 겉모습마다 새로 만들면 처음 쓸 때 하나당 약 16ms씩 메인 스레드에서 컴파일했다(HITCH.md)
	var sh: Shader = _shaders.get(mode)
	if sh == null:
		sh = Shader.new()
		sh.code = SHADER % mode
		_shaders[mode] = sh
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 10   # 적 공격 예고(11) 아래
	m.set_shader_parameter(&"noise", NOISE)
	m.set_shader_parameter(&"c_dark", lk.dark)
	m.set_shader_parameter(&"c_body", lk.body)
	m.set_shader_parameter(&"c_core", lk.core)
	m.set_shader_parameter(&"energy", lk.get("energy", 1.0))
	m.set_shader_parameter(&"opacity", lk.get("opacity", 1.0))
	m.set_shader_parameter(&"tile", lk.get("tile", Vector2(3, 1)))
	m.set_shader_parameter(&"scroll", lk.get("scroll", Vector2(0, -1)))
	m.set_shader_parameter(&"twist", lk.get("twist", 0.0))
	m.set_shader_parameter(&"v_in", lk.get("v_in", 0.15))
	m.set_shader_parameter(&"v_out", lk.get("v_out", 0.3))
	m.set_shader_parameter(&"soft", lk.get("soft", 0.6))
	m.set_shader_parameter(&"hot_from", lk.get("hot", 0.62))
	m.set_shader_parameter(&"streak", lk.get("streak", 0.0))
	m.set_shader_parameter(&"arms", lk.get("arms", 0.0))
	m.set_shader_parameter(&"arm_twist", lk.get("arm_twist", 1.5))
	_mats[look] = m
	return m


## 겹 하나를 띄워 life초 동안 움직인다. 일시정지·배속을 따른다(물리 틱 트윈).
## base: 놓을 자리(크기 포함). spin: 초당 바퀴(로컬 Y축). grow_from: 처음 크기 배율 → grow초에 1로.
## erode: 수명 중 이 비율부터 무늬가 녹아 사라진다. rise: 처음에 땅 밑에서 올라오는 높이(m, 0이면 없음).
static func shell(parent: Node, mesh: Mesh, look: String, base: Transform3D, life: float, delay := 0.0, spin := 0.0,
		grow_from := Vector3.ONE, grow := 0.2, erode := 0.55, scroll_speed := 1.0, rise := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = &"ProVol_" + look
	mi.mesh = mesh
	mi.material_override = material(look)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	mi.visible = delay <= 0.0
	parent.add_child(mi)
	mi.add_to_group(&"skill_vfx_3d")
	var put := func(v: float):
		var g := 1.0 - pow(1.0 - clampf(v * life / maxf(grow, 0.01), 0.0, 1.0), 3.0)
		var s := grow_from.lerp(Vector3.ONE, g)
		var up := -rise * (1.0 - g)
		mi.global_transform = Transform3D(base.basis * Basis(Vector3.UP, -TAU * spin * v * life) * Basis.from_scale(s), base.origin + Vector3.UP * up)
		mi.set_instance_shader_parameter(&"t", v * life * scroll_speed)
		mi.set_instance_shader_parameter(&"age", maxf(0.0, (v - erode) / (1.0 - erode)))
		mi.set_instance_shader_parameter(&"fade", minf(v * life / 0.05, 1.0))
	put.call(0.0)
	var tw := mi.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(mi.show)
	tw.tween_method(put, 0.0, 1.0, life)
	tw.tween_callback(mi.queue_free)
	return mi


## 원뿔대 관(위아래 열림). 높이 0~1, 아래 반지름 r0, 위 반지름 r1(곡선 curve: 1 곧게, >1 위로 갈수록 확 넓어짐). UV.x 둘레, UV.y 높이.
static func tube(r0: float, r1: float, curve := 1.0, lean := 0.0) -> ArrayMesh:
	var key := "tube|%s|%s|%s|%s" % [r0, r1, curve, lean]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 28
	var rings := 12
	for j in rings + 1:
		var v := float(j) / rings
		var r := lerpf(r0, r1, pow(v, curve))
		for i in segs + 1:
			var u := float(i) / segs
			var a := TAU * u
			st.set_uv(Vector2(u, v))
			st.set_normal(Vector3(cos(a), 0.3, sin(a)).normalized())
			st.add_vertex(Vector3(cos(a) * r + lean * v * v, v, sin(a) * r))
	for j in rings:
		for i in segs:
			var a := j * (segs + 1) + i
			var b := a + segs + 1
			for k in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(k)
	_meshes[key] = st.commit()
	return _meshes[key]


## 바닥 고리 판(반지름 1). UV.x 둘레, UV.y 안쪽 0 → 바깥 1. rim: 바깥이 들린 높이(소용돌이 사발), inner: 안쪽 구멍 비율.
static func disk(inner := 0.0, rim := 0.0, bowl := 1.5) -> ArrayMesh:
	var key := "disk|%s|%s|%s" % [inner, rim, bowl]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 40
	var rings := 10
	for j in rings + 1:
		var v := float(j) / rings
		var r := lerpf(inner, 1.0, v)
		for i in segs + 1:
			var u := float(i) / segs
			var a := TAU * u
			st.set_uv(Vector2(u, v))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a) * r, rim * pow(v, bowl), sin(a) * r))
	for j in rings:
		for i in segs:
			var a := j * (segs + 1) + i
			var b := a + segs + 1
			for k in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(k)
	_meshes[key] = st.commit()
	return _meshes[key]


## 바람 날 n장(반지름 1 둘레, 각 arc도). UV.y = 꼬리 0 → 머리 1, UV.x = 안쪽 0 → 바깥 1. 머리 쪽이 lift만큼 올라가는 나선.
static func blades(n: int, arc := 140.0, thick := 0.45, lift := 0.6) -> ArrayMesh:
	var key := "blades|%s|%s|%s|%s" % [n, arc, thick, lift]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 24
	var base := 0
	for k in n:
		var a0 := TAU * k / n
		for i in seg + 1:
			var u := float(i) / seg
			var a := a0 + u * deg_to_rad(arc)
			var w := thick * (0.25 + 0.75 * sin(PI * minf(u * 1.15, 1.0)))
			var dir := Vector3(cos(a), 0.0, sin(a))
			var h := lift * u
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0.0, u))
			st.add_vertex(dir * (1.0 - w) + Vector3.UP * h * 0.8)
			st.set_uv(Vector2(1.0, u))
			st.add_vertex(dir + Vector3.UP * h)
		for i in seg:
			var p := base + i * 2
			for q in [p, p + 2, p + 1, p + 1, p + 2, p + 3]:
				st.add_index(q)
		base += (seg + 1) * 2
	_meshes[key] = st.commit()
	return _meshes[key]


## 번개 가지 다발(이번 시전 한 번만 쓰는 메시). 가운데에서 n갈래가 반지름 1까지 들쭉날쭉 뻗고 잔가지가 갈라진다.
## 카메라가 위에서 보므로 땅과 나란한 띠. UV.y = 뿌리 0 → 끝 1(셰이더가 끝을 가늘게 녹임), UV.x = 띠 가로.
static func branches(n: int, seed_v: int, width := 0.09, height := 0.35) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := [0]
	var add_path := func(pts: Array, w0: float):
		for i in pts.size() - 1:
			var p: Vector3 = pts[i]
			var q: Vector3 = pts[i + 1]
			var d := (q - p).normalized()
			var side := Vector3(-d.z, 0.0, d.x)
			var v0 := float(i) / (pts.size() - 1)
			var v1 := float(i + 1) / (pts.size() - 1)
			var w_p := w0 * (1.0 - 0.7 * v0)
			var w_q := w0 * (1.0 - 0.7 * v1)
			var c: int = count[0]
			for vtx in [[p - side * w_p, 0.0, v0], [p + side * w_p, 1.0, v0], [q - side * w_q, 0.0, v1], [q + side * w_q, 1.0, v1]]:
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(vtx[1], vtx[2]))
				st.add_vertex(vtx[0])
			for k in [c, c + 2, c + 1, c + 1, c + 2, c + 3]:
				st.add_index(k)
			count[0] = c + 4
	for b in n:
		var a := TAU * (b + rng.randf_range(-0.25, 0.25)) / n
		var pts := [Vector3(0, height * 1.6, 0)]
		var steps := 9
		for s in range(1, steps + 1):
			var f := float(s) / steps
			var jit := rng.randf_range(-0.42, 0.42) / steps * 2.2
			var aa := a + jit
			pts.append(Vector3(cos(aa) * f, height * (1.6 - 1.2 * f) + rng.randf_range(-0.05, 0.05), sin(aa) * f))
		add_path.call(pts, width)
		for s in [3, 6]:   # 잔가지
			var from: Vector3 = pts[s]
			var ba := a + rng.randf_range(0.5, 0.9) * (1.0 if rng.randf() < 0.5 else -1.0)
			var sub := [from]
			for k in range(1, 4):
				sub.append(from + Vector3(cos(ba), 0, sin(ba)) * 0.09 * k + Vector3(rng.randf_range(-0.03, 0.03), -0.02 * k, rng.randf_range(-0.03, 0.03)))
			add_path.call(sub, width * 0.5)
	return st.commit()


## 세운 벽 판(가로 -0.5~0.5, 높이 0~1). UV.x 가로, UV.y 높이. 가로로 살짝 굽이쳐 곧은 판으로 보이지 않는다.
static func wall(wave := 0.08) -> ArrayMesh:
	var key := "wall|%s" % wave
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 40
	var rows := 6
	for j in rows + 1:
		var v := float(j) / rows
		for i in cols + 1:
			var u := float(i) / cols
			st.set_uv(Vector2(u, v))
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3(u - 0.5, v, sin(u * 23.0) * wave * (0.4 + v)))
	for j in rows:
		for i in cols:
			var a := j * (cols + 1) + i
			var b := a + cols + 1
			for k in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(k)
	_meshes[key] = st.commit()
	return _meshes[key]


## 부채꼴 판(로컬 +Z가 앞, 반지름 1, 각 angle도). UV.x 한쪽 끝 0 → 다른 끝 1, UV.y 발밑 0 → 끝 1.
## 앞으로 갈수록 lift만큼 솟았다 내려앉는 둥근 등(위에서 내려다봐도 납작한 판이 아니라 밀려가는 덩어리로 보인다).
static func fan(angle: float, lift := 0.5) -> ArrayMesh:
	var key := "fan|%s|%s" % [angle, lift]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 24
	var rows := 10
	var half := deg_to_rad(angle * 0.5)
	for j in rows + 1:
		var v := float(j) / rows
		var r := lerpf(0.08, 1.0, v)
		for i in cols + 1:
			var u := float(i) / cols
			var a := lerpf(-half, half, u)
			var edge := sin(PI * u)
			st.set_uv(Vector2(u, v))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(sin(a) * r, lift * sin(PI * minf(v * 1.1, 1.0)) * (0.4 + 0.6 * edge), cos(a) * r))
	for j in rows:
		for i in cols:
			var a := j * (cols + 1) + i
			var b := a + cols + 1
			for k in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(k)
	_meshes[key] = st.commit()
	return _meshes[key]


## 두 점을 잇는 들쭉날쭉한 번개 띠(세계 좌표, 이번 한 번만 쓰는 메시). 카메라를 향해 편다. UV.y = 출발 0 → 도착 1.
## 잔가지 twigs개가 줄기에서 갈라진다.
static func bolt_strip(from: Vector3, to: Vector3, view: Vector3, seed_v: int, width := 0.16, twigs := 3) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := [0]
	var span := to - from
	var side := span.cross(view).normalized()
	var up := side.cross(span.normalized())
	var add_path := func(pts: Array, w0: float):
		for i in pts.size() - 1:
			var p: Vector3 = pts[i]
			var q: Vector3 = pts[i + 1]
			var s := (q - p).cross(view).normalized()
			var v0 := float(i) / (pts.size() - 1)
			var v1 := float(i + 1) / (pts.size() - 1)
			var c: int = count[0]
			for vtx in [[p - s * w0, 0.0, v0], [p + s * w0, 1.0, v0], [q - s * w0, 0.0, v1], [q + s * w0, 1.0, v1]]:
				st.set_normal(up)
				st.set_uv(Vector2(vtx[1], vtx[2]))
				st.add_vertex(vtx[0])
			for k in [c, c + 2, c + 1, c + 1, c + 2, c + 3]:
				st.add_index(k)
			count[0] = c + 4
	var n := 12
	var pts := [from]
	for i in range(1, n):
		var f := float(i) / n
		pts.append(from + span * f + side * rng.randf_range(-0.45, 0.45) * minf(span.length() * 0.12, 0.9) + up * rng.randf_range(-0.25, 0.25))
	pts.append(to)
	add_path.call(pts, width)
	for k in twigs:
		var at: Vector3 = pts[rng.randi_range(2, n - 2)]
		var dir := (side * (1.0 if rng.randf() < 0.5 else -1.0) + span.normalized() * 0.6 + up * rng.randf_range(-0.4, 0.4)).normalized()
		var sub := [at]
		for j in range(1, 4):
			sub.append(at + dir * 0.32 * j + side * rng.randf_range(-0.12, 0.12))
		add_path.call(sub, width * 0.45)
	return st.commit()
