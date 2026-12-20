// Static canopy cover in map units. Matches the origin and extent in woodland_shade_3d.gd.
uniform sampler2D canopy_cover : hint_default_black, filter_linear_mipmap, repeat_disable;

vec3 under_canopy(vec3 ground, vec2 xz) {
	vec2 p = floor(xz * 4.) * .25;
	float cover = texture(canopy_cover, (p + vec2(1280.5, 1360.5)) / 2560.).r;
	cover = floor(cover * 8.0 + .48) * .125;
	return ground * (1.0 - vec3(.57, .475, .41) * cover);
}
