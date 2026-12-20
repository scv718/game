// Ground and mesh paths use the same scale of wear at the edge of the grass.
vec4 worn_track(vec2 xz, float offset, float width, sampler2D grain, vec3 earth) {
	vec2 q = floor(xz * 4.0) * .25;
	float run = texture(grain, q / 109.0 + vec2(.18, .34)).r;
	float wear = texture(grain, q / 32.0).r;
	float gravel = texture(grain, q / 7.0).r;
	float u = abs(offset + (run - .5) * width * .19 + (wear - .5) * .48) / width;
	float berm = u + (wear - .5) * .33 + .14 * (gravel - .5) + (run - .5) * .17;
	float blend = 1. - smoothstep(.59,.97,berm);
	float rut = 1.-smoothstep(.046, .148, abs(u - .335) + .09*(gravel-.5));
	float packed = floor((.47*run + .33*wear + .20*gravel)*8.)*.125;
	vec3 clay = mix(vec3(.213,.137,.086),vec3(.446,.332,.217),packed);
	clay = mix(clay, clamp(earth,clay*.56,clay*1.24), .23);
	clay *= 1.-.22*rut*smoothstep(.20,.53,wear) - .17*smoothstep(.54,.87,berm);
	float middle = (1.-smoothstep(.07,.29,u))*smoothstep(.46,.74,run+.26*(wear-.5));
	float patch = max(middle, smoothstep(.52,.76,berm)*smoothstep(.41,.77,wear));
	clay = mix(clay, vec3(.171,.202,.074), patch*.59);
	float stone = step(.785, gravel)*smoothstep(.49,.72,wear);
	clay = mix(clay, vec3(.52,.47,.339),stone*.72);
	return vec4(clay,blend * (1.-.28*patch));
}

// The grass mesh ends at an irregular radius. Carry the same dry grass and
// wheel tracks across it, including the last stretch into the eastern forest.
vec3 west_verge(vec3 field, vec2 p, sampler2D grain, vec3 earth) {
	float n = .65*texture(grain,p*.000375).r + .35*texture(grain,p*.001).r;
	float drift = (n-.5)*90.;
	float west = 1.-smoothstep(-760.,-640.,p.x+.6*drift);
	float apron = (1.-smoothstep(-447.,-291.,p.x+drift)) *
		(1.-smoothstep(110.,230.,abs(p.y-18.)+drift));
	vec3 ground = mix(field, earth*mix(.85,1.05,n), max(apron,west)*.80);
	// The open west flank is still buildable. Keep cover low. Break up its
	// broad, dry shoulders with windy swathes of grass and runs of scree.
	if (p.x < -244. && p.x > -890. && abs(p.y-18.) < 282.) {
		vec2 q = floor(p*4.)*.25;
		float span = abs(q.y-18.-3.2*sin(q.x*.012));
		float band = (1.-smoothstep(-397.,-244.,q.x)) * smoothstep(-890.,-804.,q.x);
		band *= 1.-smoothstep(161.,275.,span+(n-.5)*65.);
		float roll = texture(grain,q/571.+.341).r;
		vec2 uv = vec2(q.x+.24*q.y,q.y-.08*q.x+(roll-.5)*17.);
		float rake = texture(grain,uv/vec2(298.,113.)).r;
		float patch = texture(grain,uv/vec2(112.,48.)).r;
		float pebble = texture(grain,q/10.).r;
		float cover = .42*roll + .38*rake + .20*patch + (pebble-.5)*.24;
		float grass_strip = smoothstep(.432,.658,cover) * smoothstep(5.,26.,span+drift*.101);
		float decay = 1.-smoothstep(-763.,-445.,q.x);
		vec3 straw = mix(field*vec3(.875,.915,.795), vec3(.236,.198,.093)*(.64+.67*patch), decay);
		straw = mix(straw, straw*vec3(1.42,1.23,.924), step(.579,rake)*.69);
		ground = mix(ground,straw,grass_strip*band*.892);
		float shelf = smoothstep(.51,.68,.43*patch+.48*rake+.09*pebble);
		float stone = step(.74,pebble) * (1.-grass_strip)*smoothstep(9.,19.,span);
		float gully = 1.-smoothstep(.009,.065,abs(rake+.16*(patch-.5)-.31));
		ground *= 1. - band*(.14*shelf+.16*gully*smoothstep(4.,20.,span));
		ground = mix(ground,mix(vec3(.119,.098,.076),vec3(.387,.32,.213),step(.62,patch)),stone*band*.81);
	}
	return ground;
}

vec3 field_road(vec3 field, vec2 p, sampler2D grain, vec3 earth) {
	if (p.x < -359. && p.x > -718. && abs(p.y-18.) < 16.) {
		float k = smoothstep(368.,470.,-p.x);
		float course = mix(20.8, 18., k)+1.46*sin(-p.x*.035)*k;
		vec4 road = worn_track(p,p.y-course,mix(3.45,7.7,k),grain,earth);
		float ends = (1.-smoothstep(-369.,-359.,p.x))*smoothstep(-718.,-668.,p.x);
		vec3 dust = mix(road.rgb,road.rgb*vec3(.72,.68,.72),smoothstep(465.,645.,-p.x));
		field = mix(field,dust,road.a*ends);
	}
	if (p.x > 370. && p.x < 512. && abs(p.y) < 24.) {
		float centerline = mix(25.2,2.1,(p.x-217.8)/247.8);
		float clearing = smoothstep(452.,506.,p.x);
		centerline += 5.24*sin(clearing*2.);
		vec4 road = worn_track(p,p.y-centerline,mix(3.78,1.7,clearing),grain,earth);
		float ends = smoothstep(370.,389.,p.x)*(1.-smoothstep(472.,510.,p.x));
		field = mix(field,road.rgb,road.a*ends);
	}
	return field;
}
