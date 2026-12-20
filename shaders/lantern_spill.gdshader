shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Tiny light spill on the ground and through individual panes. These have no
// Light3D, collision or range, and travel with the mesh during moves/upgrades.
uniform float evening : hint_range(0.0, 1.0) = 0.0;
varying vec3 tint;
varying float strength;
varying float floor_pool;

void vertex() {
	vec2 d = UV * 2.0 - 1.0;
	float radius = UV2.x * evening;
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	floor_pool = step(UV2.y, 0.);
	if (UV2.y < 0.0) {
		// Offset in local space so the pool stays flat even on a turned building.
		world.xz += d * radius;
		world.y += .043;
	} else {
		// The visible flame stays centered within the soft falloff.
		world += (INV_VIEW_MATRIX * vec4(d * radius, .21, 0.)).xyz;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world,1.);
	tint = COLOR.rgb;
	float seed = dot(VERTEX, vec3(3.1, 8.1, 2.7));
	float t = floor(TIME*12.)/12.;
	float flicker = .047*sin(seed+t*4.7)+.027*cos(seed*2.17+t*9.);
	strength = abs(UV2.y) * evening * (1.+flicker);
}

void fragment() {
	float r = min(1.,length(UV * 2. - 1.));
	float h = 1.0-r;
	float mask = h*h * mix(.56 + 1.85*h*h*h*h, 1., floor_pool);
	ALBEDO = tint * strength * mask;
	ALPHA = 1.;
}
