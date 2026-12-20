// Two ground meshes meet beyond the town. Keep the colour field and the brush grid
// in world coordinates so neither the tile edges nor a camera pan reset the pattern.
uniform sampler2D meadow_marks : filter_nearest_mipmap, repeat_enable;

vec3 meadow_paint(vec2 xz, vec3 under, sampler2D grain, float town) {
	vec2 q = floor(xz * 4.0) * 0.25;
	float belt = texture(grain, q / 995.0 + vec2(.3, .58)).r;
	float patch = texture(grain, (q + (belt-.5)*19.0) / 237.0).r;
	float tuft = texture(grain, q / 51.0 + vec2(.24, .49)).r;
	float daylight = smoothstep(.23,.76,belt*.45 + patch*.39 + tuft*.16);
	float sun = floor(clamp(daylight+.035,0.,1.)*9.) / 9.;
	float valley = smoothstep(.48,.78,patch*.60+tuft*.40);
	float gold = smoothstep(.51,.76,belt+.37*(patch-.5)+.35*(tuft-.5));
	vec3 green = mix(vec3(.092,.186,.063),vec3(.261,.354,.105),sun);
	green = mix(green,vec3(.33,.344,.114),gold*.43);
	green = mix(green,vec3(.122,.26,.104),valley*(1.-gold)*.50);
	vec3 grass = mix(under,green,mix(.64,.29,town));
	grass *= .96+.086*floor(tuft*5.)*.25;
	vec2 uv = vec2(-xz.y,xz.x)/152.;
	vec4 brush = texture(meadow_marks,uv);
	// A broad travelling gust turns the sunlit tips. Keep petals and roots fixed.
	float wind = dot(xz,vec2(.07,.04)) + TIME*1.23;
	float turn = smoothstep(.62,.97,sin(wind+(tuft-.5)*.72));
	brush.g *= 1.16+.63*turn;
	grass *= 1.+.051*turn*valley*(1.-town);
	float marks = (.62+.73*smoothstep(.38,.64,patch+.28*(tuft-.5))) * (1.-.63*town);
	grass *= 1.-brush.r*.55*marks;
	grass += mix(vec3(.108,.182,.054),vec3(.235,.194,.045),gold)*brush.g*marks;
	float bloom = smoothstep(.43,.66,belt*.22+.32*tuft+.46*patch)*(1.-town);
	grass = mix(grass,mix(vec3(.80,.79,.56),vec3(.95,.56,.076),gold),brush.b*bloom);
	grass = mix(grass,vec3(.92,.48,.054),brush.a*bloom);
	return grass;
}
