shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// UV2.x는 농도다. UV2.y가 0이면 고정 가구, 1~5이면 해당 손님의 그림자다.
uniform int occupied = 0;

void fragment() {
	int seat = int(round(UV2.y));
	vec2 delta = UV * 2.0 - 1.0;
	float fade = max(1.0 - dot(delta, delta), 0.0);
	bool visible = seat == 0 || (occupied & (1 << seat)) != 0;
	ALBEDO = vec3(0.016, 0.005, 0.012);
	ALPHA = visible ? fade * fade * UV2.x : 0.0;
}
