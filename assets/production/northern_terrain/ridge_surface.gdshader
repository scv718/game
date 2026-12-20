shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform bool outcrop = false;
uniform sampler2D meadow : source_color, filter_nearest, repeat_enable;
uniform sampler2D tone_noise : filter_linear_mipmap, repeat_enable;
#include "res://shaders/woodland_shade.gdshaderinc"
#include "res://shaders/meadow.gdshaderinc"
#include "res://assets/production/northern_terrain/frontier_surface.gdshaderinc"
varying vec3 ridge_pos;
varying vec3 ridge_normal;

void vertex() {
	ridge_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ridge_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	if (!outcrop) {
		VERTEX.y += split_stone(ridge_pos,ridge_normal,tone_noise);
		ridge_pos = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	}
}

void fragment() {
	if (ridge_pos.y < .15) discard;
	vec3 base = texture(meadow, ridge_pos.xz / 56.).rgb;
	vec3 grass = meadow_paint(ridge_pos.xz, base, tone_noise, 0.);
	vec3 face_normal = exposed_face(ridge_pos, ridge_normal);
	vec3 stone = massif_surface(ridge_pos, face_normal, grass, 0., tone_noise);
	if (outcrop) {
		vec3 facet = mix(vec3(.085,.096,.103), vec3(.316,.322,.297), COLOR.r);
		stone = mix(stone,facet,.50) * (.66+.36*COLOR.r);
	}
	ALBEDO = under_canopy(stone, ridge_pos.xz);
	NORMAL = normalize((VIEW_MATRIX * vec4(skylit_slope(face_normal), 0.)).xyz);
	ROUGHNESS = 1.0;
}
