extends Node3D
class_name GroundTiles3D

## 통합(2026-10-27): 마을 중심부 지면을 픽셀 렌더에 맞는 색면 지면으로 덮는다.
## 기존 절차적 지면 셰이더의 고주파 노이즈가 픽셀 렌더에서 지글거리므로, 사람이 오가는
## 마을 범위만 바꾼다. 바깥(숲·강·부패지)은 기존 지면을 그대로 쓴다.
## - 바닥: 평면 하나 + 저주파 노이즈를 3~4단 색으로 끊은 큰 얼룩(타일 반복 무늬 없음).
## - 풀 덤불: 결정적 난수로 흩뿌린 작은 덤불 MultiMesh 2종(밝은/어두운). 건물 주변은 비운다.
## - 가장자리는 타원 + 노이즈로 들쭉날쭉하게 잘라 사각 경계가 보이지 않게 한다.
## - 시각 전용: 충돌·내비게이션은 기존 Ground(StaticBody3D)가 맡는다.

const CENTER := Vector2(2.0, 0.0)
## 기본 카메라(낮 줌 2.0, 밤 줌 1.5) 화면 밖까지 덮어 경계가 거의 보이지 않게 한다.
const RADIUS := Vector2(110.0, 80.0)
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
	// 타원 가장자리를 노이즈로 들쭉날쭉하게 자른다.
	vec2 d = (world.xz - center) / radius;
	if (length(d) > 1.0 - 0.12 * mid) discard;
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
"""

var _tuft_count := 0


func _ready() -> void:
	_build_ground()
	_scatter_tufts()


func get_tile_count() -> int:
	return _tuft_count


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
	var mi := MeshInstance3D.new()
	mi.name = "GrassGround"
	mi.mesh = plane
	mi.material_override = mat
	mi.position = Vector3(CENTER.x, Y, CENTER.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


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
		if clear:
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
