extends Node3D
class_name GroundTiles3D

## 통합(2026-10-27): 마을 중심부 지면을 픽셀 렌더에 맞는 색면 지면으로 덮는다.
## 기존 절차적 지면 셰이더의 고주파 노이즈가 픽셀 렌더에서 지글거리므로, 사람이 오가는
## 마을 범위만 바꾼다. 바깥(숲·강·부패지)은 기존 지면을 그대로 쓴다.
## - 바닥: 평면 하나 + 저주파 노이즈를 3~4단 색으로 끊은 큰 얼룩(타일 반복 무늬 없음).
## - 풀 덤불: 결정적 난수로 흩뿌린 작은 덤불 MultiMesh 2종(밝은/어두운). 건물 주변은 비운다.
## - 길·광장·해자는 FortressLayout3D(요새 평면 단일 소스)를 따른다.
##   성 안과 성문 다리는 엇갈려 쌓은 자갈 포장(가장자리 연석), 광장은 분수대를 둘러싼 동심원 포장,
##   성 밖으로 이어지는 구간은 흙길이다(안팎 대비). 외성벽 바깥에는 말라붙은 해자가 돈다.
##   성 안 풀은 밟혀 메마르고, 서쪽 군사 구역은 흙이 드러나며 두 성벽 사이 살상 지대는 그을렸다.
## - 건물 앞마당: 핵심 건물과 성내 집 둘레를 자갈 포장으로 깐다(TownFill3D가 set_aprons로 넘김).
## - 바깥으로 갈수록 자연 지형(natural_world_3d 원경 지면)과 같은 노이즈·색 공식으로 섞어,
##   타원 경계에서 색이 끊기지 않게 한다(원경의 고주파 잔무늬만 뺀다).
## - 가장자리는 타원 + 노이즈로 들쭉날쭉하게 잘라 사각 경계가 보이지 않게 한다.
## - 시각 전용: 충돌·내비게이션은 기존 Ground(StaticBody3D)가 맡는다.

const CENTER := Vector2(0.0, 0.0)
## 기본 카메라(낮 줌 2.0, 밤 줌 1.5) 화면 밖까지 덮어 경계가 거의 보이지 않게 한다.
## 요새 바깥 일터(숲·채석장)와 접근로까지 덮는다(MapLayout3D 외곽 링).
const RADIUS := Vector2(205.0, 170.0)
const Y := 0.006
const SEED := 4127
## 덤불 밀도(제곱 유닛당 개수)와 건물 주변 비움 반경
const TUFT_DENSITY := 0.05
const BUILDING_CLEAR := 7.0
## lowpoly_kit 팔레트(sRGB)와 같은 잔디 계열
const GRASS_DARK := Color(0.23, 0.29, 0.18)
const GRASS_MID := Color(0.27, 0.34, 0.20)
const GRASS := Color(0.30, 0.37, 0.22)
const GRASS_LIGHT := Color(0.36, 0.43, 0.26)
const DIRT := Color(0.37, 0.32, 0.25)
const DIRT_DARK := Color(0.29, 0.25, 0.19)
const DIRT_LIGHT := Color(0.44, 0.38, 0.29)
## 해자 바닥(마른 진흙)과 그을린 살상 지대
const MOAT_FLOOR := Color(0.22, 0.19, 0.15)
const SCORCH := Color(0.16, 0.14, 0.12)
## 자갈 포장 색(석재보다 살짝 따뜻하게 해 회색 성벽·거점과 구분)
const COBBLE := Color(0.45, 0.41, 0.36)
const COBBLE_DARK := Color(0.35, 0.32, 0.28)
const COBBLE_LIGHT := Color(0.53, 0.49, 0.43)
const COBBLE_GAP := Color(0.26, 0.24, 0.21)
const MAX_APRONS := 160
## 요새 중심에서 이 거리(타원 보정) 사이에서 원경 지면 색으로 넘어간다.
const FAR_BLEND := Vector2(85.0, 150.0)
const MAX_ROADS := 32

const GROUND_SHADER := """
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform sampler2D tone_noise : filter_linear, repeat_enable;
uniform vec3 c_dark : source_color;
uniform vec3 c_mid : source_color;
uniform vec3 c_base : source_color;
uniform vec3 c_light : source_color;
uniform vec2 center;
uniform vec2 radius;
uniform vec3 c_dirt : source_color;
uniform vec3 c_dirt_dark : source_color;
uniform vec3 c_dirt_light : source_color;
uniform vec4 roads[32];
uniform float road_w[32];
uniform int road_count;
uniform vec3 plaza;
uniform vec2 outer[12];
uniform int outer_count;
uniform vec2 gates[4];
uniform vec2 moat;
uniform float gate_bridge;
uniform float inner_west_x;
uniform vec4 estate;
uniform sampler2D far_noise : filter_linear_mipmap, repeat_enable;
uniform float has_far;
uniform vec2 far_blend;
uniform vec3 c_lawn : source_color;
uniform vec3 c_moat : source_color;
uniform vec3 c_scorch : source_color;
uniform vec3 c_cob : source_color;
uniform vec3 c_cob_dark : source_color;
uniform vec3 c_cob_light : source_color;
uniform vec3 c_cob_gap : source_color;
uniform vec4 aprons[160];
uniform int apron_count;
float hash(vec2 c){ return fract(sin(dot(c, vec2(127.1, 311.7))) * 43758.5453); }
vec3 stone_tone(float h){
	if (h < 0.22) return c_cob_dark;
	if (h > 0.82) return c_cob_light;
	return c_cob;
}
// 엇갈려 쌓은 자갈(0.9 x 0.6u = 저해상도 7 x 5px, 줄눈 1px)
vec3 cobble(vec2 p){
	float row = floor(p.y / 0.6);
	float off = mod(row, 2.0) * 0.45;
	float colv = floor((p.x + off) / 0.9);
	vec2 f = vec2(fract((p.x + off) / 0.9), fract(p.y / 0.6));
	if (f.x < 0.14 || f.y < 0.21) return c_cob_gap;
	return stone_tone(hash(vec2(colv, row)));
}
// 광장: 중심에서 동심원 고리(0.6u)마다 돌 개수를 둘레에 맞춰 나눈다.
vec3 radial_cobble(vec2 p, vec2 c){
	vec2 d = p - c;
	float r = length(d);
	float ring = floor(r / 0.6);
	float fr = fract(r / 0.6);
	float n = max(6.0, floor(6.2831 * (ring + 0.5) * 0.6 / 0.9));
	float a = (atan(d.y, d.x) / 6.2831 + 0.5) * n + mod(ring, 2.0) * 0.5;
	if (fr < 0.21 || fract(a) < 0.14 * min(1.0, ring * 0.3 + 0.4)) return c_cob_gap;
	return stone_tone(hash(vec2(floor(a), ring)));
}
float box_dist(vec2 p, vec4 b){
	vec2 q = abs(p - b.xy) - b.zw;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
}
float seg_dist(vec2 p, vec2 a, vec2 b){
	vec2 ab = b - a;
	float h = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
	return length(p - a - ab * h);
}
bool in_outer(vec2 p){
	bool inside = false;
	for (int i = 0, j = outer_count - 1; i < outer_count; j = i++) {
		vec2 a = outer[i];
		vec2 b = outer[j];
		if (((a.y > p.y) != (b.y > p.y)) && (p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x)) inside = !inside;
	}
	return inside;
}
float outer_dist(vec2 p){
	float d = 1e9;
	for (int i = 0; i < outer_count; i++) {
		d = min(d, seg_dist(p, outer[i], outer[(i + 1) % outer_count]));
	}
	return d;
}
// natural_world_3d 원경 지면과 같은 공식(고주파 잔무늬 제외). 원경 값은 선형 색이다.
vec3 far_color(vec2 xz){
	vec2 p = xz / 3.0;
	float n = texture(far_noise, p * 0.045 * 0.025).r * 0.65 + texture(far_noise, p * 0.12 * 0.025).r * 0.35;
	vec3 g = mix(vec3(0.105, 0.16, 0.067), vec3(0.31, 0.34, 0.14), n);
	float dead = 1.0 - smoothstep(-170.0, -80.0, p.x + (n - 0.5) * 24.0);
	vec3 ash = mix(vec3(0.055, 0.045, 0.062), vec3(0.17, 0.145, 0.155), n);
	return mix(g, ash, dead);
}
varying vec3 world;
void vertex(){ world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	// 큰 얼룩(90u) 위주 + 약한 중간 얼룩(30u). 고주파 성분은 넣지 않는다(픽셀 화면 지글거림 방지).
	// 대부분은 기본색이고, 한 단계 어둡거나 밝은 색이 드문드문 섞이게 한다(위장 무늬 방지).
	float big = texture(tone_noise, world.xz / 90.0).r;
	float mid = texture(tone_noise, world.xz / 30.0 + vec2(0.37, 0.71)).r;
	float t = big * 0.75 + mid * 0.25;
	vec3 col = c_base;
	if (t < 0.30) col = c_dark;
	else if (t < 0.40) col = c_mid;
	else if (t > 0.66) col = c_light;
	float edge = texture(tone_noise, world.xz / 6.0 + vec2(0.13, 0.57)).r;
	// 요새에서 멀어질수록 원경 지면 색으로(경계 노이즈로 들쭉날쭉하게)
	if (has_far > 0.5) {
		float r = length(world.xz / vec2(1.2, 1.0)) + (mid - 0.5) * 18.0;
		col = mix(col, far_color(world.xz), smoothstep(far_blend.x, far_blend.y, r));
	}
	// 성 안: 밟혀 메마른 풀(흙빛 25%). 서쪽 군사 구역은 흙이 드러나고 살상 지대는 그을렸다.
	bool in_town = in_outer(world.xz);
	float inside = in_town ? 1.0 : 0.0;
	col = mix(col, mix(col, c_dirt, 0.25), inside);
	if (in_town && world.x < inner_west_x + 1.0) {
		col = (edge > 0.62 || mid < 0.33) ? c_scorch : c_dirt_dark;
	} else if (in_town && world.x < -18.0 && mid + (edge - 0.5) * 0.4 < 0.55) {
		col = c_dirt;
	}
	// 영주 저택 담장 안: 손질한 잔디(밟히지 않은 밝은 초록)
	if (abs(world.x - estate.x) < estate.z && abs(world.z - estate.y) < estate.w) {
		col = (mid < 0.4) ? c_base : c_lawn;
	}
	// 해자: 외성벽 바깥 띠. 성문 앞은 다리(포장)로 끊는다.
	float dgate = 1e9;
	for (int i = 0; i < 4; i++) { dgate = min(dgate, length(world.xz - gates[i])); }
	float dw = outer_dist(world.xz);
	bool in_moat = !in_town && dw > moat.x && dw < moat.y && dgate > gate_bridge;
	if (in_moat) {
		col = c_moat;
		// 해자 양쪽 석축 가장자리(한 줄)와 바닥의 마른 웅덩이 얼룩
		if (dw < moat.x + 0.45 || dw > moat.y - 0.45) col = c_cob_dark;
		else if (mid < 0.32) col = c_dirt_dark;
	}
	// 길: 반폭 기준 거리. 성 안과 성문 다리는 자갈 포장, 성 밖은 흙길.
	float dmin = 1e9;
	for (int i = 0; i < road_count; i++) {
		dmin = min(dmin, seg_dist(world.xz, roads[i].xy, roads[i].zw) - road_w[i]);
	}
	float paved_zone = (in_town || dgate < moat.y + 1.0) ? 1.0 : 0.0;
	float dplaza = length(world.xz - plaza.xy) - plaza.z;
	float dapron = 1e9;
	for (int i = 0; i < apron_count; i++) {
		dapron = min(dapron, box_dist(world.xz, aprons[i]));
	}
	float dpave = min(min(dplaza, dapron), paved_zone > 0.5 ? dmin : 1e9);
	if (dpave < 0.0) {
		if (dplaza < 0.0) col = radial_cobble(world.xz, plaza.xy);
		else col = cobble(world.xz);
		// 가장자리 연석(한 줄 어두운 돌)
		if (dpave > -0.3) col = c_cob_dark;
	} else if (paved_zone < 0.5 && dmin + (edge - 0.5) * 0.9 < 0.0) {
		col = c_dirt;
		// 바퀴 자국/웅덩이 자리 같은 어두운 얼룩과 밝은 흙
		if (mid < 0.30) col = c_dirt_dark;
		else if (edge > 0.68) col = c_dirt_light;
	} else if (!in_moat && min(dpave, dmin) + (edge - 0.5) * 0.9 < 1.0 + inside * 0.6) {
		// 포장/길 가장자리에 닳은 풀 띠
		col = mix(col, c_dirt, 0.35);
	}
	// 타원 가장자리를 노이즈로 들쭉날쭉하게 자른다.
	vec2 d = (world.xz - center) / radius;
	if (length(d) > 1.0 - 0.12 * mid) discard;
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
"""

var _tuft_count := 0
var _apron_cache: Array[Rect2] = []
var _material: ShaderMaterial


func _ready() -> void:
	_build_ground()
	_scatter_tufts()


func get_tile_count() -> int:
	return _tuft_count


## 가장 가까운 길/광장 가장자리까지 거리(음수 = 길 위). 덤불·소품 배치 회피용.
static func road_distance(p: Vector2) -> float:
	return FortressLayout3D.road_distance(p)


## 자갈 앞마당을 바꾼다(핵심 건물 + extra). 성내 채움이 집을 놓은 뒤 부른다. 덤불도 다시 뿌린다.
func set_aprons(extra: Array[Rect2]) -> void:
	_apron_cache = _core_aprons()
	_apron_cache.append_array(extra)
	_upload_aprons()
	for n in ["TuftsLight", "TuftsDark"]:
		var old := get_node_or_null(n)
		if old != null:
			remove_child(old)
			old.queue_free()
	_scatter_tufts()


## 핵심 건물 앞마당(footprint + 2u).
func _core_aprons() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for b in get_tree().get_nodes_in_group("core_buildings_3d"):
		var core_type: String = b.get("core_type")
		if not BuildingDressing3D.CONFIG.has(core_type):
			continue
		var foot: Vector2 = BuildingDressing3D.CONFIG[core_type][0] + Vector2(2.0, 2.0)
		var p := (b as Node3D).global_position
		out.append(Rect2(Vector2(p.x, p.z) - foot / 2.0, foot))
	return out


func _upload_aprons() -> void:
	var aprons := PackedVector4Array()
	for r in _apron_cache:
		if aprons.size() >= MAX_APRONS:
			push_warning("GroundTiles3D: more than %d aprons, extra ignored" % MAX_APRONS)
			break
		var c := r.get_center()
		aprons.append(Vector4(c.x, c.y, r.size.x / 2.0, r.size.y / 2.0))
	var apron_count := aprons.size()
	aprons.resize(MAX_APRONS)
	_material.set_shader_parameter("aprons", aprons)
	_material.set_shader_parameter("apron_count", apron_count)


func _in_apron(p: Vector2) -> bool:
	for r in _apron_cache:
		if r.grow(0.5).has_point(p):
			return true
	return false


func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = RADIUS * 2.0
	var shader := Shader.new()
	shader.code = GROUND_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var noise := FastNoiseLite.new()
	noise.seed = SEED
	noise.frequency = 0.01
	noise.fractal_octaves = 2
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	mat.set_shader_parameter("tone_noise", tex)
	mat.set_shader_parameter("c_dark", GRASS_MID.lerp(GRASS_DARK, 0.5))
	mat.set_shader_parameter("c_mid", GRASS.lerp(GRASS_MID, 0.6))
	mat.set_shader_parameter("c_base", GRASS)
	mat.set_shader_parameter("c_light", GRASS.lerp(GRASS_LIGHT, 0.5))
	mat.set_shader_parameter("center", CENTER)
	mat.set_shader_parameter("radius", RADIUS)
	mat.set_shader_parameter("c_dirt", DIRT)
	mat.set_shader_parameter("c_dirt_dark", DIRT_DARK)
	mat.set_shader_parameter("c_dirt_light", DIRT_LIGHT)
	var segs := PackedVector4Array()
	var widths := PackedFloat32Array()
	for r in FortressLayout3D.ROADS:
		segs.append(Vector4(r[0].x, r[0].y, r[1].x, r[1].y))
		widths.append(r[2])
	var road_count := segs.size()
	segs.resize(MAX_ROADS)
	widths.resize(MAX_ROADS)
	mat.set_shader_parameter("roads", segs)
	mat.set_shader_parameter("road_w", widths)
	mat.set_shader_parameter("road_count", road_count)
	mat.set_shader_parameter("plaza", FortressLayout3D.PLAZA)
	mat.set_shader_parameter("outer", PackedVector2Array(FortressLayout3D.OUTER))
	mat.set_shader_parameter("outer_count", FortressLayout3D.OUTER.size())
	mat.set_shader_parameter("gates", PackedVector2Array(FortressLayout3D.OUTER_GATES))
	mat.set_shader_parameter("moat", FortressLayout3D.MOAT)
	mat.set_shader_parameter("gate_bridge", FortressLayout3D.GATE_BRIDGE)
	mat.set_shader_parameter("inner_west_x", FortressLayout3D.INNER_WEST[0].x)
	mat.set_shader_parameter("c_moat", MOAT_FLOOR)
	mat.set_shader_parameter("c_scorch", SCORCH)
	var est := Rect2(FortressLayout3D.ESTATE[0], FortressLayout3D.ESTATE[2] - FortressLayout3D.ESTATE[0])
	mat.set_shader_parameter("estate", Vector4(est.get_center().x, est.get_center().y, est.size.x / 2.0, est.size.y / 2.0))
	mat.set_shader_parameter("c_lawn", GRASS_LIGHT)
	mat.set_shader_parameter("c_cob", COBBLE)
	mat.set_shader_parameter("c_cob_dark", COBBLE_DARK)
	mat.set_shader_parameter("c_cob_light", COBBLE_LIGHT)
	mat.set_shader_parameter("c_cob_gap", COBBLE_GAP)
	_link_far_ground(mat)
	_material = mat
	_apron_cache = _core_aprons()
	_upload_aprons()
	var mi := MeshInstance3D.new()
	mi.name = "GrassGround"
	mi.mesh = plane
	mi.material_override = mat
	mi.position = Vector3(CENTER.x, Y, CENTER.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## 원경 지면(natural_world_3d)의 노이즈 텍스처를 받아 같은 색으로 섞는다. 없으면 섞지 않는다.
func _link_far_ground(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("far_blend", FAR_BLEND)
	mat.set_shader_parameter("has_far", 0.0)
	for c in get_parent().get_children():
		var tm = c.get("terrain_material")
		if tm is ShaderMaterial:
			mat.set_shader_parameter("far_noise", (tm as ShaderMaterial).get_shader_parameter("terrain_noise"))
			mat.set_shader_parameter("has_far", 1.0)
			return


func _scatter_tufts() -> void:
	var blocked: Array[Vector2] = []
	for b in get_tree().get_nodes_in_group("core_buildings_3d"):
		var p := (b as Node3D).global_position
		blocked.append(Vector2(p.x, p.z))
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var count := int(PI * RADIUS.x * RADIUS.y * TUFT_DENSITY)
	var light: Array[Transform3D] = []
	var dark: Array[Transform3D] = []
	for i in count:
		# 타원 안 균일 분포
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.95
		var p := CENTER + Vector2(cos(a) * RADIUS.x, sin(a) * RADIUS.y) * r
		var clear := false
		for q in blocked:
			if p.distance_to(q) < BUILDING_CLEAR:
				clear = true
				break
		if clear or road_distance(p) < 1.5 or _in_apron(p) or FortressLayout3D.wall_distance(p) < 3.0:
			continue
		var s := rng.randf_range(0.7, 1.3)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.2), s)),
			Vector3(p.x, Y, p.y))
		if rng.randf() < 0.6:
			light.append(xf)
		else:
			dark.append(xf)
	_add_tufts("TuftsLight", light, GRASS_LIGHT)
	_add_tufts("TuftsDark", dark, GRASS_DARK)
	_tuft_count = light.size() + dark.size()


func _add_tufts(node_name: String, xfs: Array[Transform3D], color: Color) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _tuft_mesh(color)
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## 작은 덤불: 바깥으로 기운 사각뿔 잎 3장(픽셀 화면에서 1~3px 점 크기).
static func _tuft_mesh(color: Color) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var ang := TAU * float(k) / 3.0
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-dir.z, 0.0, dir.x) * 0.09
		var base := dir * 0.06
		var tip := dir * 0.16 + Vector3(0.0, 0.32, 0.0)
		var a := base - side
		var b := base + side
		var c := base + dir * 0.05
		for tri in [[a, b, tip], [b, c, tip], [c, a, tip]]:
			var n := ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
			if n.y < 0.0:
				n = -n
			for v in tri:
				st.set_normal(n)
				st.add_vertex(v)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	st.set_material(mat)
	return st.commit()
