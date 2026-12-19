shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://shaders/village_surface_detail.gdshaderinc"

uniform int surface_kind = 0; // Stone, roof tile, plaster, timber, thatch.
uniform vec4 pigment : source_color = vec4(0.59, 0.52, 0.43, 1.0);
uniform bool curtain_stone = false;

varying vec3 local_units;
varying vec3 local_normal;

void vertex() {
	vec3 scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz),
		length(MODEL_MATRIX[2].xyz));
	local_units = VERTEX * scale;
	local_normal = NORMAL;
}

void fragment() {
	vec3 axes = abs(normalize(local_normal));
	vec2 face = axes.x > axes.z ? local_units.zy : local_units.xy;
	if (axes.y > max(axes.x, axes.z)) {
		face = local_units.xz;
	}
	float paint = village_pigment(face);
	vec3 color = pigment.rgb;
	float height = 0.0;
	if (surface_kind == 0) {
		vec2 block_size = curtain_stone ? vec2(2.45, 1.13) : vec2(1.63, 0.78);
		vec3 course = village_course(face / block_size, 0.058, 0.026);
		float wash = village_noise(face * 0.16);
		vec3 stone = color * (0.77 + 0.37 * course.x + 0.33 * paint);
		stone = mix(stone, stone * vec3(0.89, 0.96, 0.75), wash * 0.34);
		vec3 mortar = color * (0.43 + 0.22 * paint);
		color = mix(mortar, stone * mix(0.90, 1.06, course.y), course.z);
		height = 0.12 * course.y + paint * 0.038;
	} else if (surface_kind == 1) {
		vec2 slope = axes.x > axes.z ? local_units.zx : local_units.xz;
		vec3 course = village_course(slope / vec2(1.08, 0.72), 0.044, 0.10);
		vec3 clay = color * (0.66 + course.x * 0.49 + paint * 0.29);
		clay = mix(clay, clay * vec3(1.08, 0.93, 0.77), village_noise(slope * 0.35) * 0.42);
		color = mix(clay * 0.52, clay * mix(0.91, 1.09, course.y), course.z);
		height = course.y * 0.11 + paint * 0.023;
	} else if (surface_kind == 2) {
		float lime_wash = village_noise(face * 0.27 + vec2(5.7, 2.1));
		color *= 0.80 + paint * 0.34 + lime_wash * 0.15;
		height = paint * 0.047;
	} else if (surface_kind == 3) {
		vec2 grain_space = vec2(face.x + face.y * 0.11, face.y);
		float knots = village_noise(grain_space * vec2(0.95, 0.30));
		float grain = village_noise(grain_space * vec2(9.5, 0.62) + vec2(knots * 2.4, 0.0));
		float stripe = smoothstep(0.24, 0.76, grain);
		color *= 0.66 + 0.38 * stripe + 0.24 * paint;
		height = stripe * 0.041;
	} else {
		vec2 slope = axes.x > axes.z ? local_units.zx : local_units.xz;
		float reeds = village_noise(slope * vec2(12.0, 1.4));
		float bundles = village_noise(slope * vec2(1.9, 0.84));
		color *= 0.69 + 0.39 * reeds + 0.31 * bundles;
		height = reeds * 0.062;
	}
	ALBEDO = color;
	ROUGHNESS = surface_kind == 1 ? 0.78 : 0.94;
	SPECULAR = 0.23;
	NORMAL = village_relief_normal(VERTEX, NORMAL, height);
}
