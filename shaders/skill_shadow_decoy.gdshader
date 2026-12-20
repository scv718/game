shader_type spatial;
render_mode unshaded, cull_back, depth_prepass_alpha;

uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform bool sprite = false;
uniform float age = 0.0;
uniform float strength = 1.0;
varying float altitude;

void vertex() {
	if (sprite) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	}
	altitude = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec4 source = texture(tex, UV);
	float value = dot(source.rgb, vec3(0.27, 0.58, 0.15));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.7);
	float wave = smoothstep(0.87, 1.0, cos(altitude * 3.5 - 13.0 * age));
	vec3 ink = mix(vec3(0.145, 0.024, 0.53), vec3(0.99, 0.39, 1.0), value);
	if (sprite) {
		if (source.a < 0.45) {
			discard;
		}
		ink = mix(vec3(0.21, 0.067, 0.57), vec3(0.84, 0.76, 1.0), min(1.0, sqrt(value) * 1.45));
		rim = 0.15;
		wave = smoothstep(0.8, 1.0, cos(UV.y * 180.0 + 13.0 * age));
	}
	ALBEDO = mix(ink, vec3(0.66, 0.78, 1.0), sprite ? 0.0 : min(1.0, rim * 1.7)) + wave * vec3(0.11, 0.17, 0.25);
	ALPHA = mix(0.57, 0.97, clamp(rim * 2.2 + value * 0.5, 0.0, 1.0)) * strength;
}
