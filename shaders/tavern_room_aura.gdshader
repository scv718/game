shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
varying vec3 hue;
varying float flicker;
void vertex() {
	float r=UV2.x;
	VERTEX.xy -= UV*.006;
	float phase=VERTEX.x*19.+VERTEX.y*7.;
	float beat=.93+.054*sin(TIME*5.46+phase)+.067*sin(TIME*7.71-phase);
	flicker=UV2.y*beat;
	hue=pow(COLOR.rgb,vec3(2.2));
	VERTEX += (INV_VIEW_MATRIX[0].xyz*UV.x + INV_VIEW_MATRIX[1].xyz*UV.y)*r*(.66+.34*beat);
}
void fragment() {
	float d=dot(UV,UV);
	float ring=pow(max(0.,1.-d),3.);
	ALBEDO=hue;
	ALPHA=ring*flicker*(.146+exp(-d*8.)*.24+.314*exp(-d*74.));
}
