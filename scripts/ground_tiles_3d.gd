extends Node3D
class_name GroundTiles3D

## 통합(2026-10-27): 분지 지면을 픽셀 렌더에 맞는 색면 지면으로 덮는다(FortressLayout3D 기준).
## 기존 절차적 지면 셰이더의 고주파 노이즈가 픽셀 렌더에서 지글거리므로 분지 범위만 바꾼다.
## - 풀: 평면 하나 + 저주파 노이즈를 3~4단 색으로 끊은 큰 얼룩(타일 반복 무늬 없음).
## - 마을 공터: 밟혀 살짝 메마른 풀. 마을 안 길은 돌 포장, 광장은 동심원 자갈.
##   집 둘레는 마을 안이면 돌 기단, 밖이면 흙 마당(TownFill3D가 set_aprons로 넘김).
## - 서쪽 군사 구역은 흙이 드러나고, 서쪽 방벽 바깥 고개는 그을린 땅에서 고개 너머 보라빛
##   오염 지대로, 북쪽 고개 너머는 붉은 균열 지대로 짙어진다(갈라진 틈은 빛난다).
## - 남쪽 밭(밀·채소 줄무늬), 동쪽 개울(물·둑).
## - 바깥으로 갈수록 원경 지면(natural_world_3d)과 같은 노이즈·색 공식으로 섞어 경계를 없앤다.
## - 풀 덤불: 결정적 난수 MultiMesh. 길·마당·밭·개울·성벽·산 몸통은 비운다.
## - 꽃 무리: 풀밭에 흰·노랑·붉은·보라 작은 꽃을 무리 지어(참고작의 잔디테일) 흩는다.
## - 시각 전용: 충돌·내비게이션은 기존 Ground(StaticBody3D)가 맡는다.

const RIDGES := preload("res://scripts/northern_terrain_3d.gd")
const NATURAL := preload("res://scripts/natural_world_3d.gd")
const CENTER := Vector2(-21.0, 0.0)
## 분지 전체(고개 너머 출현 지점·채석장·농장)까지 덮는다.
const RADIUS := Vector2(451.5, 420.0)
const Y := 0.006
const SEED := 4127
## 덤불 밀도(제곱 유닛당 개수)와 건물 주변 비움 반경
const TUFT_DENSITY := 0.026
const BUILDING_CLEAR := 7.0
## 컨셉아트의 밝은 초록(lowpoly_kit 팔레트보다 한 단계 밝고 따뜻하게)
## 진중한 톤: 밝은 캐주얼 초록에서 채도·명도를 한 단계 낮춘 풀
const GRASS_DARK := Color(0.23, 0.29, 0.17)
const GRASS_MID := Color(0.27, 0.34, 0.20)
const GRASS := Color(0.31, 0.38, 0.22)
const GRASS_LIGHT := Color(0.37, 0.44, 0.26)
const BEDROCK := Color(0.36, 0.34, 0.32)
const BEDROCK_DARK := Color(0.25, 0.24, 0.23)
const MAX_MOUNTAINS := 64
const DIRT := Color(0.42, 0.35, 0.25)
const DIRT_DARK := Color(0.32, 0.27, 0.20)
const DIRT_LIGHT := Color(0.50, 0.43, 0.31)
const SCORCH := Color(0.20, 0.17, 0.14)
## 오염 지대 바닥(서쪽 보라 / 북쪽 붉은)과 갈라진 틈 빛
const CORRUPT_WEST := Color(0.16, 0.11, 0.19)
const CORRUPT_NORTH := Color(0.20, 0.10, 0.10)
const CORRUPT_GLOW_WEST := Color(0.75, 0.30, 1.0)
const CORRUPT_GLOW_NORTH := Color(1.0, 0.25, 0.18)
const WHEAT := Color(0.74, 0.60, 0.28)
const WHEAT_DARK := Color(0.60, 0.47, 0.22)
const CROP := Color(0.30, 0.44, 0.18)
const CROP_DARK := Color(0.33, 0.27, 0.18)
const WATER := Color(0.20, 0.33, 0.40)
const WATER_LIGHT := Color(0.38, 0.55, 0.62)
## 자갈 포장 색(석재보다 살짝 따뜻하게 해 회색 성벽·거점과 구분)
const COBBLE := Color(0.47, 0.43, 0.37)
const COBBLE_DARK := Color(0.36, 0.33, 0.29)
const COBBLE_LIGHT := Color(0.55, 0.51, 0.45)
const COBBLE_GAP := Color(0.27, 0.25, 0.22)
const MAX_APRONS := 160
const MAX_DOORSTEPS := 32
const MAX_DOOR_GAP := 23.0
# Footpaths between the existing avenues. These are part of the ground art.
# They do not reserve construction space or consume the player's road slots.
const LANES := [
	[Vector2(-25.85, -49.8), Vector2(-25.85, 0.), 1.42],
	[Vector2(-25.85, -49.8), Vector2(-124.2, -49.8), 1.42],
	[Vector2(-124.2, -49.8), Vector2(-124.2, 55.9), 1.42],
	[Vector2(-124.2, 55.9), Vector2(-116.6, 55.9), 1.42],
	[Vector2(123.6, -49.8), Vector2(123.6, 55.9), 1.42],
	[Vector2(-62.0, -86.3), Vector2(-62.0, -49.8), 1.28],
	[Vector2(-62.0, -86.3), Vector2(62.0, -86.3), 1.28],
	[Vector2(62.0, -86.3), Vector2(62.0, -49.8), 1.28],
	[Vector2(-60.3, 84.5), Vector2(60.3, 84.5), 1.53],
]
## 꽃 무리 수와 색(흰·노랑·붉은·보라)
const FLOWER_PATCHES := 110
const FLOWER_COLORS := [Color(0.92, 0.90, 0.84), Color(0.95, 0.80, 0.30), Color(0.80, 0.28, 0.24), Color(0.62, 0.48, 0.80)]
## 길 칸 수. 고정 길(FortressLayout3D.ROADS) + 플레이어가 깐 길(add_road).
const MAX_ROADS := 128
const MAX_FIELDS := 8
## 마을 중심에서 이 거리(타원 보정) 사이에서 원경 지면 색으로 넘어간다.
const FAR_BLEND := Vector2(315.0, 430.5)

## 2026-11-05: PixelLab 바닥 텍스처(D:/game-art/ground_pixellab). 끄면 예전 단색 얼룩 지면.
static var use_pixel_textures := true
const GROUND_TEXTURES := {
	"tex_grass": "res://assets/production/ground/grass.png",
	"tex_dirt": "res://assets/production/northern_terrain/packed_earth.png",
	"tex_cobble": "res://assets/production/ground/cobblestone.png",
	"tex_road": "res://assets/production/ground/dirt_track.png",
	"tex_stone_dust": "res://assets/production/ground/quarry_dust.png",
}
const TEXTURE_UNITS := 17.6
const GRASS_TINT := Vector3(1.0, 1.045, 1.0)
static var use_hq_grass := true
const GRASS_HQ := "res://assets/production/northern_terrain/meadow.png"
const GRASS_HQ_UNITS := 56.0

const GROUND_SHADER := """
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
#include "res://shaders/village_surface_detail.gdshaderinc"
uniform bool village_overview_detail = false;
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
uniform vec3 c_scorch : source_color;
uniform vec3 c_cw : source_color;
uniform vec3 c_cn : source_color;
uniform vec3 g_cw : source_color;
uniform vec3 g_cn : source_color;
uniform vec3 c_wheat : source_color;
uniform vec3 c_wheat_dark : source_color;
uniform vec3 c_crop : source_color;
uniform vec3 c_crop_dark : source_color;
uniform vec3 c_water : source_color;
uniform vec3 c_water_light : source_color;
uniform vec3 c_lawn : source_color;
uniform vec3 c_cob : source_color;
uniform vec3 c_cob_dark : source_color;
uniform vec3 c_cob_light : source_color;
uniform vec3 c_cob_gap : source_color;
uniform vec4 roads[128];
uniform float road_w[128];
uniform float road_paved[128];
uniform int road_count;
uniform vec3 plaza;
uniform vec3 village;
uniform vec4 military;
uniform float west_wall_x;
uniform float corrupt_west_x;
uniform float corrupt_north_z;
uniform vec3 stream;
uniform float stream_half;
uniform bool quarry_floor_enabled = false;
uniform vec2 quarry_floor_origin;
uniform vec2 lumber_floor_origin = vec2(10000.0);
#include "res://assets/production/tributary.gdshaderinc"
#include "res://shaders/meadow.gdshaderinc"
#include "res://shaders/trail_verge.gdshaderinc"
#include "res://shaders/woodland_shade.gdshaderinc"
uniform vec4 fields[8];
uniform float field_kind[8];
uniform int field_count;
uniform vec4 estate;
uniform vec4 aprons[160];
uniform vec4 mountains[64];
uniform float mountain_angle[64];
uniform int mountain_count;
uniform vec3 c_bedrock : source_color;
uniform vec3 c_bedrock_dark : source_color;
uniform float relief;
uniform int apron_count;
uniform int doorstep_count;
uniform vec4 doorsteps[32];
uniform vec4 civic_lanes[9];
uniform int lookout_count = 0;
uniform vec4 lookout_trails[16];
uniform sampler2D living_cover : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D far_noise : filter_linear_mipmap, repeat_enable;
uniform float has_far;
uniform vec2 far_blend;
// 2026-11-05: PixelLab 바닥 텍스처(32px 한 장 = tex_units 유닛). 풀·흙·자갈을 단색 대신 이 그림으로 칠한다.
uniform sampler2D tex_grass : source_color, filter_nearest, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_nearest, repeat_enable;
uniform sampler2D tex_cobble : source_color, filter_nearest, repeat_enable;
uniform sampler2D tex_road : source_color, filter_nearest, repeat_enable;
uniform sampler2D tex_stone_dust : source_color, filter_nearest, repeat_enable;
uniform float tex_units = 4.0;
// 2026-11-20 고퀄 풀(64px = 32px 이음새 없는 타일 4장)은 한 장이 덮는 유닛을 따로 둔다.
uniform float grass_units = 4.0;
uniform float use_tex = 0.0;
uniform vec3 grass_tint = vec3(1.0);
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
// natural_world_3d 원경 지면과 같은 공식(고주파 잔무늬 제외). 원경 값은 선형 색이다.
vec3 far_color(vec2 xz){
	vec2 p = xz / 3.0;
	float n = texture(far_noise, p * 0.045 * 0.025).r * 0.65 + texture(far_noise, p * 0.12 * 0.025).r * 0.35;
	// 2026-11-08: 원경 지면이 같은 풀 그림을 쓰므로 같은 공식으로 섞는다.
	vec3 g = texture(tex_grass, xz / grass_units).rgb * grass_tint * mix(0.86, 1.1, n);
	return mix(g, g * vec3(1.1, 1.06, 0.82), smoothstep(0.55, 0.8, n) * 0.5);
}
#include "res://shaders/royal_paving.gdshaderinc"
varying vec3 world;
void vertex(){ world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	vec2 xz = world.xz;
	// 큰 얼룩(90u) 위주 + 약한 중간 얼룩(30u). 고주파 성분은 넣지 않는다(픽셀 화면 지글거림 방지).
	float big = texture(tone_noise, xz / 90.0).r;
	float mid = texture(tone_noise, xz / 30.0 + vec2(0.37, 0.71)).r;
	float edge = texture(tone_noise, xz / 6.0 + vec2(0.13, 0.57)).r;
	float t = big * 0.75 + mid * 0.25;
	vec3 col = c_base;
	if (use_tex > 0.5) {
		// 그림 풀 + 아주 약한 큰 명암(얼룩무늬 대신 완만한 밝기 차이)
		col = texture(tex_grass, xz / grass_units).rgb * grass_tint * mix(0.9, 1.08, smoothstep(0.2, 0.8, t));
	} else if (t < 0.30) col = c_dark;
	else if (t < 0.40) col = c_mid;
	else if (t > 0.66) col = c_light;
	vec3 dirt_t = (use_tex > 0.5) ? texture(tex_dirt, xz / 43.0).rgb : c_dirt;
	vec3 glow = vec3(0.0);
	if (has_far > 0.5) {
		float r = length((xz - center) / vec2(1.05, 1.0)) + (mid - 0.5) * 18.0;
		col = mix(col, far_color(xz), smoothstep(far_blend.x, far_blend.y, r));
	}
	// 마을 공터: 밟혀 살짝 메마른 풀. 건물·동선이 먼저 읽히도록 얼룩 대비를 크게 줄인다.
	float vill = 1.0 - smoothstep(village.z - 8.0, village.z + 4.0, length(xz - village.xy) + (mid - 0.5) * 12.0);
	vec3 lawn = mix(c_base, col, 0.18) * mix(0.97, 1.03, mid);
	if (!village_overview_detail && vill > 0.0) {
		float pigment = 0.44*big + 0.38*mid + 0.18*edge;
		vec3 meadow = mix(c_mid, c_lawn, smoothstep(0.23, 0.74, pigment));
		lawn = mix(meadow, col, 0.38) * vec3(0.97, 1.05, 1.04);
	}
	col = mix(col, mix(lawn, c_dirt, 0.12), vill);
	if (has_far > 0.5) {
		col = meadow_paint(xz, col, far_noise, vill);
		if (xz.x < -230.) col = west_verge(col, xz, far_noise, dirt_t);
		if (xz.x > 195.) {
			float trunk = river_axis(xz.y);
			float bank_radius = river_half_width(xz.y);
			col = wet_margin(xz, abs(xz.x-trunk)-bank_radius, col, dirt_t, 5.7);
		}
	}
	// 저택 담장 안: 손질한 잔디
	if (abs(xz.x - estate.x) < estate.z && abs(xz.y - estate.y) < estate.w) {
		col = (mid < 0.4) ? c_base : c_lawn;
	}
	// 서문 밖은 큰길과 망루 사이의 순찰로를 따라 흙이 드러나고 가장자리는 풀로 이어진다.
	vec2 military_edge = abs(xz - military.xy) - military.zw;
	if (max(military_edge.x, military_edge.y) < 24.0) {
		float drift = (big - 0.5) * 15.0 + (mid - 0.5) * 17.0 + (edge - 0.5) * 6.0;
		float reach = 1.0 - smoothstep(-10.0, 10.0, box_dist(xz, military) + drift);
		float mouth = smoothstep(military.x - military.z, military.x + military.z, xz.x);
		float entry = 1.0 - smoothstep(0.0, mix(5.0, 18.0, mouth), abs(xz.y) + drift * 0.25);
		float patrol = 1.0 - smoothstep(4.5, 21.0, abs(xz.x + 171.6) + drift * 0.36);
		float tufts = smoothstep(0.34, 0.65, mid + 0.39 * (edge - 0.5) + 0.65 * (big - 0.5));
		vec3 silt = mix(col * vec3(1.17, 1.01, 0.86), dirt_t, 0.94 - 0.33 * tufts);
		float wear = max(0.27 * (1.0 - tufts), max(entry, 0.56 * patrol));
		col = mix(col, silt, wear * reach);
	}
	// 서쪽 방벽 바깥: 그을린 땅 → 고개 너머 보라빛 오염. 북쪽 고개 너머: 붉은 균열 지대.
	// 그을린 땅은 고개 통로(|z| < 32)에만. 산 뒤쪽은 오염 기울기만 받는다.
	float w = (1.0 - smoothstep(west_wall_x - 4.0, west_wall_x + 2.0, xz.x + (mid - 0.5) * 6.0))
		* (1.0 - smoothstep(26.0, 36.0, abs(xz.y) + (mid - 0.5) * 8.0));
	float cw = smoothstep(corrupt_west_x, corrupt_west_x - 70.0, xz.x + (mid - 0.5) * 20.0);
	float cn = smoothstep(corrupt_north_z, corrupt_north_z - 60.0, xz.y + (mid - 0.5) * 20.0);
	if (w > 0.5) {
		col = (edge > 0.6 || mid < 0.33) ? c_scorch : c_dirt_dark;
	}
	col = mix(col, (edge > 0.55) ? c_cw : c_scorch, cw);
	col = mix(col, (edge > 0.55) ? c_cn : c_scorch, cn);
	// 갈라진 틈: 큰 노이즈(14u)의 등고선 한 줄만 빛나게 해 점처럼 반짝이지 않게 한다.
	float cn_noise = texture(tone_noise, xz / 14.0 + vec2(0.61, 0.19)).r;
	float crack = 1.0 - smoothstep(0.0, 0.02, abs(cn_noise - 0.5));
	glow += g_cw * crack * cw * 0.9 + g_cn * crack * cn * 0.9;
	// 산기슭 암반: 산 몸통 둘레 몇 유닛에 회색 바위·흙이 드러나 산이 땅에 박힌 것처럼 보이게 한다.
	float dm = 1e9;
	for (int i = 0; i < mountain_count; i++) {
		vec2 rel = xz - mountains[i].xy;
		float ca = cos(mountain_angle[i]);
		float sa = sin(mountain_angle[i]);
		vec2 loc = vec2(rel.x * ca - rel.y * sa, rel.x * sa + rel.y * ca);
		vec2 q = abs(loc) - mountains[i].zw;
		dm = min(dm, length(max(q, 0.0)) + min(max(q.x, q.y), 0.0));
	}
	float dmw = dm + (edge - 0.5) * 3.0 + (mid - 0.5) * 3.0;
	if (dmw < 5.0) {
		col = (dmw < 2.2) ? ((edge > 0.55) ? c_bedrock : c_bedrock_dark) : mix(col, c_dirt_dark, 0.55);
	}
	// 남쪽 밭: 밀(노랑)·채소(초록) 이랑 줄무늬, 둘레는 흙둑
	for (int i = 0; i < field_count; i++) {
		float fd = box_dist(xz, fields[i]);
		if (fd < 0.0) {
			// 이랑 방향(동서/남북)과 작물, 익은 정도 얼룩(밭마다 고르지 않게)
			float k = field_kind[i];
			bool ns = k > 1.5;
			bool wheat = (k < 0.5) || (k > 1.5 && k < 2.5);
			vec2 crop_xz = ns ? xz.yx : xz;
			float row = fract((crop_xz.y + (mid - 0.5) * 0.35) / 2.4);
			float spacing = wheat ? 1.0 : 2.4;
			float along = crop_xz.x / spacing + (mid - 0.5) * 0.35;
			float plant = hash(vec2(floor(along), floor(crop_xz.y / 2.4)));
			vec2 leaf = vec2((fract(along) - 0.5) * (wheat ? 1.2 : 2.0), (row - 0.49) * 2.7);
			float leaves = 1.0 - smoothstep(0.59, 0.94, length(leaf) + (edge - 0.5) * 0.34);
			leaves *= 0.48 + 0.52 * plant;
			float ripe = texture(tone_noise, xz / 12.0 + vec2(float(i) * 0.31, 0.2)).r;
			vec3 soil = mix(c_dirt_dark, c_dirt, 0.25 + edge * 0.4);
			vec3 tops = wheat ? mix(c_wheat_dark, c_wheat, 0.28 + ripe * 0.55) : mix(c_crop_dark, c_crop, 0.55 + ripe * 0.36);
			col = mix(soil, tops, leaves);
			if (fd > -0.6) col = c_dirt_dark;
		}
	}
	// 동쪽 개울: 물(가운데 밝은 물살) + 흙둑
	float sx = abs(xz.x - tributary_x(xz.y, stream));
	if (sx < stream_half + 7.) col = wet_margin(xz, sx-stream_half, col, dirt_t, 3.9);
	if (sx < stream_half) col = tributary_water(xz.x - tributary_x(xz.y, stream), stream_half, xz.y, c_water, c_water_light, TIME);
	// 길: 흙길(가장자리 노이즈로 흔들림), 포장 길은 자갈. 광장은 동심원 자갈.
	float ddirt = 1e9;
	float dpave = 1e9;
	float rut = 1e9;
	for (int i = 0; i < road_count; i++) {
		float cd = seg_dist(xz, roads[i].xy, roads[i].zw);
		float dd = cd - road_w[i];
		if (road_paved[i] > 0.5) dpave = min(dpave, dd);
		else if (dd < ddirt) {
			ddirt = dd;
			// 바퀴 자국: 중심선에서 반폭의 45% 떨어진 두 줄
			// Keep wide dirt pads clear of circular ruts.
			rut = road_w[i] > 4.0 ? 1e9 : abs(cd - road_w[i] * 0.45);
		}
	}
	// Extend the north gate road to overlap the far terrain at the edge of this mesh.
	float north = -xz.y;
	float trail_center = mix(-20.8,-18.0,smoothstep(363.6,470.0,north));
	float trail_width = mix(2.4,8.5,smoothstep(363.6,490.0,north));
	if (north >= 363.6 && abs(xz.x-trail_center)-trail_width < ddirt) {
		ddirt = abs(xz.x-trail_center)-trail_width;
		rut = abs(abs(xz.x-trail_center)-trail_width*.45);
	}
	float dplaza = length(xz - plaza.xy) - plaza.z;
	float dapron = 1e9;
	for (int i = 0; i < apron_count; i++) {
		dapron = min(dapron, box_dist(xz, aprons[i]));
	}
	float wob = (edge - 0.5) * 0.9;
	if (sx >= stream_half) {
		vec3 verge = col;
		float wob2 = (edge - 0.5) * 1.6;
		// 마을 안 길·마당은 아래에서 돌로 덮으므로 흙과 흙 테두리를 깔지 않는다.
		float yard_edge = (vill > 0.5) ? 1e9 : min(ddirt + wob2, dapron + wob * 1.5);
		if (yard_edge < 0.0) {
			col = c_dirt;
			// 마을 안 흙길은 고르게(얼룩 없이), 바깥 길만 얼룩진 흙
			if (use_tex > 0.5) {
				vec3 track = texture(tex_road, xz / 38.0).rgb;
				col = mix(dirt_t, track, 1.0 - smoothstep(-0.62, 0.57, ddirt + wob2)) * mix(0.94, 1.05, mid);
			}
			else if (vill > 0.5) col = mix(c_dirt, c_dirt_light, 0.2 + step(0.72, edge) * 0.2);
			else if (mid < 0.30) col = c_dirt_dark;
			else if (edge > 0.68) col = c_dirt_light;
			// 길 가장자리로 밀려드는 풀 조각
			if (ddirt > -0.35 && edge > 0.66) col = mix(col, c_mid, 0.5);
			// 바퀴 자국(어두운 두 줄)과 길에 박힌 작은 돌
			vec2 laydown = xz - lumber_floor_origin;
			if (abs(laydown.x - 5.0) < 17.7 && abs(laydown.y-4.) < 9.8) {
				// The cart swings away from the plank stacks before joining the road.
				float turn = smoothstep(-13., 12., laydown.x);
				float path = 2.82 + turn * 4.43 - 12.92 * smoothstep(10., 24.12, laydown.x);
				float track = abs(abs(laydown.y - path + (mid - .5) * .46) - 1.12);
				float dust = (1. - smoothstep(1.5, 3.24, abs(laydown.y - path))) * smoothstep(-11.,-5.,laydown.x);
				col = mix(col, c_dirt_light, dust * .17);
				if (edge > .28 && track < .106) col = mix(col, c_dirt_dark, .44 * dust);
			}
			if (ddirt < -0.4 && rut + .09 * (edge - .5) < 0.11 && mid > .22) col = mix(col, c_dirt_dark, (vill > 0.5) ? 0.22 : 0.55);
			vec2 cell = floor(xz / 0.75);
			if (vill < 0.5 && ddirt < -0.3 && hash(cell) > 0.965) col = (hash(cell + 3.1) > 0.5) ? c_bedrock : c_cob_light;
			col = mix(col, verge, smoothstep(-1.2, 0.0, yard_edge) * 0.54);
		} else if (yard_edge < 1.4) {
			col = mix(col, dirt_t, 0.46 * (1.0 - smoothstep(0.0, 1.4, yard_edge)));
		}
	}
	if (has_far > .5) col = field_road(col,xz,far_noise,dirt_t);
	// The two sentry approaches are worn grass, with stone packed under the tower.
	if (lookout_count > 0 && xz.x < -149. && xz.x > -225. && abs(xz.y)<126.) {
		float sentry = 1e4;
		float base = 1e4;
		for (int i=0; i<lookout_count; i++) {
			vec4 t = lookout_trails[i];
			sentry = min(sentry,seg_dist(xz, t.xy, t.zw));
			vec2 q = abs(xz-t.xy);
			base = min(base,length(max(vec2(0.),q-vec2(3.2))));
		}
		float roughness = (edge-.5)*1.44 + (mid-.5)*1.2;
		float wear = min(sentry-1.27, base-1.72) + roughness;
		float grass_edge = 1.-smoothstep(-.62, 1.15, wear);
		vec3 soil = mix(dirt_t, c_dirt_light, .16+.24*edge);
		if (base>.01) soil *= 1.-.13*(1.-smoothstep(.08,.32,abs(sentry-.52)+.2*roughness));
		col = mix(col, soil, grass_edge*.863);
		if (base+.36*roughness < 1.36) {
			vec2 q = xz*1.16;
			q.y += floor(q.x)*.5;
			vec2 margin = abs(fract(q)-.5);
			vec3 flag = mix(c_cob_dark,c_cob_light,.24+.51*hash(floor(q)));
			if (max(margin.x,margin.y)>.434) flag*=.61;
			col = mix(col,flag,1.-smoothstep(.54,1.32,base+.27*roughness));
		}
	}
	// 마을 안의 길만 광장과 같은 돌 포장으로 바꾼다. 건물 마당과 마을 밖 흙길은 유지한다.
	if (vill > 0.5) dpave = min(dpave, ddirt);
	if (abs(xz.x)<127. && xz.y> -89.0 && xz.y<87.) {
		for (int i = 0; i < 9; i++) {
			dpave = min(dpave, box_dist(xz, civic_lanes[i]));
		}
	}
	if (vill > 0.5) {
		vec2 q = abs(xz - plaza.xy);
		float yard = length(max(q - vec2(11.8, 10.5), vec2(0.0))) - 3.0;
		if (dapron < 26.0) {
			for (int i = 0; i < doorstep_count; i++) {
				yard = min(yard, box_dist(xz, doorsteps[i]));
			}
		}
		float rim = min(min(dpave, yard), dapron);
		if (rim > 0.0 && rim < 2.4) {
			float wear = 1.0 - smoothstep(0.1, 1.9, rim + (edge-0.5)*1.6);
			col = mix(col, mix(c_dirt, c_dirt_light, mid), wear*0.70);
		}
		dpave = min(dpave, yard + (edge-0.5)*0.53);
	}
	if (min(dpave, dplaza) < 0.0) {
		col = (use_tex > 0.5) ? texture(tex_cobble, xz / tex_units).rgb : ((dplaza < 0.0) ? radial_cobble(xz, plaza.xy) : cobble(xz));
		float lip = min(dpave, dplaza) + (edge - 0.5)*0.60;
		if (vill > 0.5) {
			if (dpave < 0. && dplaza > .0) {
				col = capital_paving(xz, col, -dpave, edge);
			}
			if (min(dpave, dplaza)>-.16) col *= .8;
		}
		else col = mix(col, dirt_t * 0.89, 0.76*smoothstep(-0.85, 0.15, lip));
		if (!village_overview_detail && dplaza < 0.0) {
			float r = dplaza + plaza.z;
			vec3 stone = radial_cobble(xz * 0.80, plaza.xy * 0.80);
			if (r < 5.25 || r > 9.75) stone *= vec3(0.50, 0.66, 0.79);
			else if (r < 6.0 || r > 9.0) stone *= vec3(1.32, 1.03, 0.75);
			col = stone * (1.0 + 0.18*mid);
		}
	}
	// 마을 안 건물 마당: 흙 대신 길과 같은 돌을 깐 반듯한 기단 + 테두리 한 줄 + 바깥 그림자 띠
	if (vill > 0.5 && dapron < 0.3) {
		vec3 flag = (use_tex > 0.5) ? texture(tex_cobble, xz / tex_units).rgb : cobble(xz);
		col = (dapron > -0.3) ? flag * 0.66 : flag * 0.88;
	} else if (vill > 0.5 && dapron < 1.0) {
		col *= mix(0.84, 1.0, smoothstep(0.3, 1.0, dapron));
	}
	// 타원 가장자리를 노이즈로 들쭉날쭉하게 자른다.
	vec2 d = (xz - center) / radius;
	if (length(d) > 1.0 - 0.12 * mid) discard;
	if (quarry_floor_enabled) {
		vec2 q = xz - quarry_floor_origin - vec2(-1.45, 2.0);
		float border = length(q / vec2(22.25, 13.35)) + (mid - 0.5) * 0.11 + (edge - 0.5) * 0.11;
		float pit = 1.0 - smoothstep(0.71, 1.11, border);
		vec3 dust = use_tex > 0.5 ? texture(tex_stone_dust, xz / 42.7).rgb : c_dirt_light;
		vec3 packed = mix(dirt_t, dust * mix(0.90, 1.04, mid), 0.8);
		float access = 1.0 - smoothstep(-0.1, 1.1, ddirt);
		col = mix(col, packed, pit * (1.0 - access * 0.62));
	}
	float paving_height = 0.0;
	if (village_overview_detail && vill > 0.0) {
		float paved_edge = min(min(dpave, dplaza), dapron - 0.3);
		float brush = village_pigment(xz * 0.73);
		vec3 meadow = mix(c_mid, c_light, clamp(0.16 + big * 0.72 + (brush - 0.5) * 0.32, 0.0, 1.0));
		meadow *= 0.82 + brush * 0.31;
		col = mix(col, meadow, vill * (1.0 - 0.93 * (1.0 - smoothstep(-0.6, 0.4, paved_edge))));
		if (paved_edge < 0.5) {
			vec2 courses = xz / vec2(1.37, 0.91);
			if (dplaza < 0.0) {
				vec2 from_fountain = xz - plaza.xy;
				float r = length(from_fountain);
				float ring = floor(r / 0.84);
				float count = floor(max(8.0, 6.283185 * (ring + 0.5) * 0.84 / 1.22));
				courses = vec2((atan(from_fountain.y, from_fountain.x + 0.0001) / 6.283185 + 0.5) * count, r / 0.84);
			}
			vec3 joint = village_course(courses, 0.050, 0.038);
			vec3 block = mix(c_cob, c_cob_light, 0.18 + joint.x * 0.54);
			block *= (0.83 + 0.32 * brush) * mix(0.9, 1.07, joint.y);
			vec3 dressed_paving = mix(c_cob_gap * 1.18, block, joint.z);
			float wear_edge = vill * (1.0 - smoothstep(-0.41, 0.39, paved_edge));
			col = mix(col, dressed_paving, wear_edge);
			paving_height = joint.y * wear_edge * 0.072;
		}
	}
	if (max(abs(xz.x),abs(xz.y)) > 109. && min(abs(xz.x),abs(xz.y)) < 27.) {
		col = gate_apron(xz, col, edge, mid);
	}
	float contact = texture(living_cover, (floor(xz*4.)*.25 + 256.5) / 512.).r;
	ALBEDO = under_canopy(col, xz) * (1.-vec3(.56,.49,.42)*contact);
	EMISSION = glow;
	ROUGHNESS = 1.0;
	// 큰 굴곡 명암: 저주파 노이즈의 기울기로 법선을 기울여 평면이 언덕처럼 빛을 받게 한다.
	float e = 1.5;
	float hx = texture(tone_noise, (xz + vec2(e, 0.0)) / 45.0).r - texture(tone_noise, (xz - vec2(e, 0.0)) / 45.0).r;
	float hz = texture(tone_noise, (xz + vec2(0.0, e)) / 45.0).r - texture(tone_noise, (xz - vec2(0.0, e)) / 45.0).r;
	vec3 nw = normalize(vec3(-hx * relief, 1.0, -hz * relief));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	if (village_overview_detail) {
		NORMAL = village_relief_normal(VERTEX, NORMAL, paving_height);
	}
}
"""

var _tuft_count := 0
var _flower_count := 0
var _apron_cache: Array[Rect2] = []
var _material: ShaderMaterial
var district_roads: Array = []
var _gardens := preload("res://scripts/capital_gardens_3d.gd").new()
var _tree_shade := preload("res://scripts/woodland_shade_3d.gd").new()


func set_village_overview_detail(enabled: bool) -> void:
	if _material != null:
		_material.set_shader_parameter("village_overview_detail", enabled)


func _ready() -> void:
	_gardens.name = "CapitalGardens"
	add_child(_gardens)
	_build_ground()
	_scatter_tufts()
	if DisplayServer.get_name() != "headless":
		_tree_shade.watch_harvestables.call_deferred(get_parent(), _material)



func get_tile_count() -> int:
	return _tuft_count


## 가장 가까운 길/광장 가장자리까지 거리(음수 = 길 위). 덤불·소품 배치 회피용.
static func road_distance(p: Vector2) -> float:
	return FortressLayout3D.road_distance(p)


## 흙 마당을 바꾼다(핵심 건물 + extra). 마을 채움이 집을 놓은 뒤 부른다. 덤불도 다시 뿌린다.
func set_aprons(extra: Array[Rect2]) -> void:
	_apron_cache = _core_aprons()
	_apron_cache.append_array(extra)
	_upload_aprons()
	for old in get_children():
		if old.name.begins_with("Tufts") or old.name.begins_with("Flowers_"):
			remove_child(old)
			old.queue_free()
	_scatter_tufts()


## 핵심 건물 마당(footprint + 2u). 담장 안 저택은 잔디 정원이라 뺀다.
func _core_aprons() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for b in get_tree().get_nodes_in_group("core_buildings_3d"):
		var core_type: String = b.get("core_type")
		if not BuildingDressing3D.CONFIG.has(core_type) or core_type == "keep":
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
	_upload_doorsteps()


# Recompute visible footpaths only after a building or navigation update.
# This adds no saved roads and leaves the construction grid available.
func sync_lookout_trails() -> PackedVector4Array:
	var trails := PackedVector4Array()
	if _material == null:
		return trails
	for node: Node3D in get_tree().get_nodes_in_group("town_buildings_3d"):
		if node.is_queued_for_deletion() or node.get_meta("town_kind", "") not in ["watchtower", "mage_tower"]:
			continue
		var p := node.global_position
		if p.x < -215.0 or p.x > -157.0 or absf(p.z) > 116.0 or absf(p.z) < 9.0:
			continue
		var z := clampf(p.z, -105.2, 92.9)
		trails.append(Vector4(p.x, p.z, -171.6, z))
		if trails.size() == 16:
			break
	_material.set_shader_parameter("lookout_count", trails.size())
	var slots := trails.duplicate()
	slots.resize(16)
	_material.set_shader_parameter("lookout_trails", slots)
	return trails


func _upload_doorsteps() -> void:
	var lanes := PackedVector4Array()
	for lane in LANES:
		var a: Vector2 = lane[0]
		var b: Vector2 = lane[1]
		var center := a.lerp(b, .5)
		var half := (a - b).abs() * .5 + Vector2.ONE * float(lane[2])
		lanes.append(Vector4(center.x, center.y, half.x, half.y))
	_material.set_shader_parameter("civic_lanes", lanes)
	var paths := PackedVector4Array()
	for lot in _apron_cache:
		if paths.size() >= MAX_DOORSTEPS:
			break
		var center := lot.get_center()
		var nearest := center
		var gap := MAX_DOOR_GAP
		for road in FortressLayout3D.ROADS:
			var point := Geometry2D.get_closest_point_to_segment(center, road[0], road[1])
			var offset := (point - center).abs()
			if minf(offset.x, offset.y) > 0.05:
				continue
			var reach := offset - lot.size * 0.5
			var free := maxf(reach.x, reach.y) - float(road[2])
			if free < gap:
				nearest = point
				gap = free
		if gap <= 0.3 or gap >= MAX_DOOR_GAP:
			continue
		var mid := center.lerp(nearest, 0.5)
		var half := ((nearest - center).abs() * 0.5).max(Vector2(1.66, 1.66))
		paths.append(Vector4(mid.x, mid.y, half.x, half.y))
	# District paving replaces the original doorstep shortcuts inside town.
	_gardens.set_streets(_apron_cache, paths if district_roads.is_empty() else PackedVector4Array())
	_material.set_shader_parameter("doorstep_count", paths.size())
	paths.resize(MAX_DOORSTEPS)
	_material.set_shader_parameter("doorsteps", paths)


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
	mat.set_shader_parameter("meadow_marks", preload("res://assets/production/landscape/meadow.res"))
	var noise := FastNoiseLite.new()
	noise.seed = SEED
	noise.frequency = 0.01
	noise.fractal_octaves = 2
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	var params := {
		"tone_noise": tex,
		"c_dark": GRASS_MID.lerp(GRASS_DARK, 0.5), "c_mid": GRASS.lerp(GRASS_MID, 0.6),
		"c_base": GRASS, "c_light": GRASS.lerp(GRASS_LIGHT, 0.5), "c_lawn": GRASS_LIGHT,
		"center": CENTER, "radius": RADIUS,
		"c_dirt": DIRT, "c_dirt_dark": DIRT_DARK, "c_dirt_light": DIRT_LIGHT, "c_scorch": SCORCH,
		"c_cw": CORRUPT_WEST, "c_cn": CORRUPT_NORTH, "g_cw": CORRUPT_GLOW_WEST, "g_cn": CORRUPT_GLOW_NORTH,
		"c_wheat": WHEAT, "c_wheat_dark": WHEAT_DARK, "c_crop": CROP, "c_crop_dark": CROP_DARK,
		"c_water": WATER, "c_water_light": WATER_LIGHT,
		"c_cob": COBBLE, "c_cob_dark": COBBLE_DARK, "c_cob_light": COBBLE_LIGHT, "c_cob_gap": COBBLE_GAP,
		"plaza": FortressLayout3D.PLAZA, "village": FortressLayout3D.VILLAGE,
		"military": Vector4(FortressLayout3D.MILITARY.get_center().x, FortressLayout3D.MILITARY.get_center().y, FortressLayout3D.MILITARY.size.x / 2.0, FortressLayout3D.MILITARY.size.y / 2.0),
		"west_wall_x": MapLayout3D.WESTERN_RIDGE_X, "corrupt_west_x": MapLayout3D.CORRUPTION_EDGE_X, "corrupt_north_z": MapLayout3D.CORRUPTION_EDGE_Z,
		"stream": FortressLayout3D.STREAM, "stream_half": FortressLayout3D.STREAM_HALF,
	}
	for k in params:
		mat.set_shader_parameter(k, params[k])
	if use_pixel_textures:
		for k in GROUND_TEXTURES:
			mat.set_shader_parameter(k, load(GROUND_TEXTURES[k]))
		mat.set_shader_parameter("tex_units", TEXTURE_UNITS)
		if use_hq_grass and ResourceLoader.exists(GRASS_HQ):
			mat.set_shader_parameter("tex_grass", load(GRASS_HQ))
			mat.set_shader_parameter("grass_units", GRASS_HQ_UNITS)
		mat.set_shader_parameter("grass_tint", GRASS_TINT)
		mat.set_shader_parameter("use_tex", 1.0)
	_upload_roads(mat)
	var fields := PackedVector4Array()
	var kinds := PackedFloat32Array()
	for f in FortressLayout3D.FIELDS:
		fields.append(Vector4(f[0].x, f[0].y, f[1].x, f[1].y))
		kinds.append(float(f[2]))
	var field_count := mini(fields.size(), MAX_FIELDS)
	fields.resize(MAX_FIELDS)
	kinds.resize(MAX_FIELDS)
	mat.set_shader_parameter("fields", fields)
	mat.set_shader_parameter("field_kind", kinds)
	mat.set_shader_parameter("field_count", field_count)
	var mts := PackedVector4Array()
	var angs := PackedFloat32Array()
	for m in FortressLayout3D.MOUNTAINS:
		var half: Vector2 = Mountains3D.body_half(m[0]) * float(m[3])
		mts.append(Vector4(m[1].x, m[1].y, half.x, half.y))
		angs.append(deg_to_rad(float(m[2])))
	var mcount := mini(mts.size(), MAX_MOUNTAINS)
	mts.resize(MAX_MOUNTAINS)
	angs.resize(MAX_MOUNTAINS)
	mat.set_shader_parameter("mountains", mts)
	mat.set_shader_parameter("mountain_angle", angs)
	mat.set_shader_parameter("mountain_count", mcount)
	mat.set_shader_parameter("c_bedrock", BEDROCK)
	mat.set_shader_parameter("c_bedrock_dark", BEDROCK_DARK)
	mat.set_shader_parameter("relief", 0.42)
	var est := Rect2(FortressLayout3D.ESTATE[0], FortressLayout3D.ESTATE[2] - FortressLayout3D.ESTATE[0])
	mat.set_shader_parameter("estate", Vector4(est.get_center().x, est.get_center().y, est.size.x / 2.0, est.size.y / 2.0))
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
			mat.set_shader_parameter("canopy_cover", (tm as ShaderMaterial).get_shader_parameter("canopy_cover"))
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
		var s := rng.randf_range(0.7, 1.3)
		var yaw := rng.randf() * TAU
		var stretch := rng.randf_range(0.8, 1.2)
		var pick_light := rng.randf() < 0.6
		var clear := false
		for q in blocked:
			if p.distance_to(q) < 4.0:
				clear = true
				break
		var in_town := FortressLayout3D.inside_town(p)
		# Broad meadow patches leave quiet gaps between groves.
		var patch := sin(p.x * 0.071 + sin(p.y * 0.055)) + cos(p.y * 0.092 - p.x * 0.031)
		if patch < -0.45 and rng.randf() < 0.85:
			continue
		if in_town:
			continue
		if clear or not NATURAL.clear_for_foliage(p, .85) or RIDGES.village_height(p) > .15 \
				or road_distance(p) < 2.2 or _in_apron(p) or FortressLayout3D.wall_distance(p) < 3.0 \
				or FortressLayout3D.in_field(p, 0.5) or FortressLayout3D.in_stream(p, 1.5) \
				or FortressLayout3D.in_mountain(p) or p.x < FortressLayout3D.WEST_WALL[0].x:
			continue
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s * stretch, s)), Vector3(p.x, Y, p.y))
		if pick_light:
			light.append(xf)
		else:
			dark.append(xf)
	# 마당 가장자리 풀 치마: 건물이 땅에 앉아 보이도록 마당 둘레에 덤불을 촘촘히.
	for r in _apron_cache:
		if FortressLayout3D.inside_town(r.get_center()):
			continue
		var perim := 2.0 * (r.size.x + r.size.y)
		for k in int(perim * 1.6):
			var t := rng.randf() * perim
			var p := _rect_perimeter_point(r.grow(0.4), t) + Vector2(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.5, 0.5))
			if not NATURAL.clear_for_foliage(p, .85) or RIDGES.village_height(p) > .15 \
					or sin(p.x * 0.65 + p.y * 0.38) < -0.15 \
					or road_distance(p) < 1.3 or FortressLayout3D.in_field(p) or FortressLayout3D.in_stream(p, 1.0):
				continue
			var s := rng.randf_range(0.9, 1.5)
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, Y, p.y))
			if rng.randf() < 0.5:
				light.append(xf)
			else:
				dark.append(xf)
	_add_tufts("TuftsLight", light, GRASS_LIGHT)
	_add_tufts("TuftsDark", dark, GRASS_DARK)
	_tuft_count = light.size() + dark.size()
	_scatter_flowers(blocked)


## 풀밭 꽃 무리: 무리 중심을 뽑고 둘레에 작은 꽃(색 하나씩)을 모은다.
func _scatter_flowers(blocked: Array[Vector2]) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 5
	var by_color := {}
	for c in FLOWER_COLORS:
		by_color[c] = [] as Array[Transform3D]
	for k in FLOWER_PATCHES:
		var center := CENTER + Vector2(rng.randf_range(-0.8, 0.8) * RADIUS.x, rng.randf_range(-0.8, 0.8) * RADIUS.y)
		var color: Color = FLOWER_COLORS[rng.randi() % FLOWER_COLORS.size()]
		for i in 14:
			var p := center + Vector2(rng.randfn(0.0, 2.2), rng.randfn(0.0, 2.2))
			var s := rng.randf_range(0.8, 1.3)
			if road_distance(p) < 3.0 or FortressLayout3D.inside_town(p) or _in_apron(p) or FortressLayout3D.in_field(p, 0.3) \
					or FortressLayout3D.in_stream(p, 1.0) or FortressLayout3D.in_mountain(p) \
					or p.x < FortressLayout3D.WEST_WALL[0].x or p.y < FortressLayout3D.CORRUPT_NORTH_Z:
				continue
			var near_building := false
			for q in blocked:
				if p.distance_to(q) < BUILDING_CLEAR:
					near_building = true
					break
			if near_building or not NATURAL.clear_for_foliage(p, 1.25) or RIDGES.village_height(p) > .15:
				continue
			(by_color[color] as Array[Transform3D]).append(Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), Vector3(p.x, Y, p.y)))
	var total := 0
	for c in by_color:
		var xfs: Array[Transform3D] = by_color[c]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _flower_mesh(c)
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Flowers_%s" % c.to_html(false)
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		total += xfs.size()
	_flower_count = total


func get_flower_count() -> int:
	return _flower_count


## 꽃 한 송이: 짧은 줄기 위 작은 정육면체 꽃잎(저해상도에서 1~2px 색 점).
static func _flower_mesh(color: Color) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := 0.22
	var r := 0.09
	var verts := [Vector3(-r, h, -r), Vector3(r, h, -r), Vector3(r, h, r), Vector3(-r, h, r),
		Vector3(-r, h + 0.12, -r), Vector3(r, h + 0.12, -r), Vector3(r, h + 0.12, r), Vector3(-r, h + 0.12, r)]
	var faces := [[4, 5, 6], [4, 6, 7], [0, 1, 5], [0, 5, 4], [1, 2, 6], [1, 6, 5], [2, 3, 7], [2, 7, 6], [3, 0, 4], [3, 4, 7]]
	for f in faces:
		var a: Vector3 = verts[f[0]]
		var b: Vector3 = verts[f[1]]
		var c: Vector3 = verts[f[2]]
		var n := (b - a).cross(c - a).normalized()
		for v in [a, b, c]:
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


static func _rect_perimeter_point(r: Rect2, t: float) -> Vector2:
	var w := r.size.x
	var h := r.size.y
	if t < w:
		return r.position + Vector2(t, 0)
	if t < w + h:
		return r.position + Vector2(w, t - w)
	if t < 2.0 * w + h:
		return r.position + Vector2(w - (t - w - h), h)
	return r.position + Vector2(0, h - (t - 2.0 * w - h))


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


## Two-sided bent blades use an upward normal. The lower leaf is cool and
## darker while the tip catches the sun even at a low camera angle.
static func _tuft_mesh(color: Color) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var a := float(k) * 2.4
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x) * (0.09 if k < 3 else 0.065)
		var h := 0.43 + 0.17 * sin(1.2 + float(k) * 4.1)
		var root := dir * 0.09
		var mid := root + dir * 0.08 + Vector3.UP * h * 0.58
		var tip := root + dir * (0.33 - h * 0.26) + Vector3.UP * h
		var base := color.lerp(Color("3b592f"), 0.65)
		var top := color.lerp(Color("bed163"), 0.63 - 0.06 * k)
		for v in [root-side, mid-side, root+side, mid-side, tip, root+side]:
			st.set_normal((Vector3.UP + dir * 0.26).normalized())
			st.set_color(base.lerp(top, v.y / h).srgb_to_linear())
			st.add_vertex(v)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/meadow_tufts.gdshader")
	st.set_material(mat)
	return st.commit()


## ── 플레이어가 까는 길 (2026-11-04) ─────────────────────────────
## [시작 xz, 끝 xz, 반폭, 자갈 여부]. 지면 셰이더의 길 칸에 고정 길 뒤로 이어 올린다.
var player_roads: Array = []


func set_lumber_floor(origin: Vector2) -> void:
	if _material != null:
		_material.set_shader_parameter("lumber_floor_origin", origin)


func set_quarry_floor(origin: Vector2) -> void:
	if _material == null:
		return
	_material.set_shader_parameter("quarry_floor_origin", origin)
	_material.set_shader_parameter("quarry_floor_enabled", true)


func add_road(a: Vector2, b: Vector2, half_width: float, paved: bool) -> bool:
	if FortressLayout3D.ROADS.size() + player_roads.size() >= MAX_ROADS:
		return false
	player_roads.append([a, b, half_width, paved])
	if _material != null:
		_upload_roads(_material)
	return true


func get_road_count() -> int:
	return mini(FortressLayout3D.ROADS.size() + player_roads.size(), MAX_ROADS)


func _upload_roads(mat: ShaderMaterial) -> void:
	var segs := PackedVector4Array()
	var widths := PackedFloat32Array()
	var paved := PackedFloat32Array()
	var permanent := FortressLayout3D.ROADS if district_roads.is_empty() else district_roads
	for r in permanent + player_roads:
		segs.append(Vector4(r[0].x, r[0].y, r[1].x, r[1].y))
		widths.append(r[2])
		paved.append(1.0 if r[3] else 0.0)
	var road_count := mini(segs.size(), MAX_ROADS)
	segs.resize(MAX_ROADS)
	widths.resize(MAX_ROADS)
	paved.resize(MAX_ROADS)
	mat.set_shader_parameter("roads", segs)
	mat.set_shader_parameter("road_w", widths)
	mat.set_shader_parameter("road_paved", paved)
	mat.set_shader_parameter("road_count", road_count)
	_gardens.request_refresh()
