// The same stone beds continue from the village into the upper passes.
// Use world height for bedding and an oblique section for fractured plates.
vec3 massif_surface(vec3 world_pos, vec3 surface_normal, vec3 floor_color,
		float ash_zone, sampler2D grain) {
	vec3 p = floor(world_pos*3.5) / 3.5;
	vec3 n = normalize(surface_normal);
	float slope = 1.0 - clamp(n.y, 0., 1.);
	float broad = texture(grain, p.xz / 376. + vec2(.18,.42)).r;
	float crest = texture(grain, p.xz / 113.).r;
	float lichen = texture(grain, p.xz / 41. + vec2(.41,.52)).r;
	float chip = texture(grain, (p.xz + vec2(p.y,-p.y*.45)) / 13.).r;
	float sun = clamp(.53+.48*dot(n,vec3(.31,.32,.81)),0.,1.);

	// Break up each shelf before placing the next bed. Faults can carry across
	// several courses but the bright lips follow the individual planes.
	float x = .51*p.x - .88*p.z + .08*p.y;
	float h = p.y + .13*p.x + .063*p.z;
	float shift = texture(grain, vec2(x, h) * vec2(.004, .007)).r;
	float fault = texture(grain, vec2(x+.22*h, h) * vec2(.012, .005)+.415).r;
	float beds = (h + (broad-.5)*12. + (shift-.5)*5.4 + (fault-.5)*2.5 + .43*chip) / 6.8;
	float unit = fract(beds);
	float cut = texture(grain, vec2(x + fault*3., floor(beds)*10.)*vec2(.0071,.011)).r;
	float plate = texture(grain, vec2(x*.011, h*.014)+shift*.075).r;
	float value = .52*plate + .34*cut + .14*chip;
	float face = floor(clamp(.04+value,0.,1.)*7.)/7.;
	float overhang = smoothstep(.32,.58,cut+.16*(chip-.5));
	float lip = (1.-smoothstep(.015,.168,unit))*overhang;
	float seam = smoothstep(.842,.992,unit)*overhang;
	float joints = abs(fract((x+.268*h+6.*fault+7.*cut)*.087)-.5);
	float crack = (1.-smoothstep(.009,.058,joints))*smoothstep(.24,.61,plate);
	float fleck = step(.69,chip)*smoothstep(.40,.69,plate);
	vec3 shade = mix(vec3(.091,.110,.141),vec3(.152,.166,.176),sun);
	vec3 sunlit = mix(vec3(.32,.342,.347),vec3(.482,.426,.345),broad);
	vec3 stone = mix(shade, sunlit, smoothstep(.23,.85,face));
	stone = mix(stone, vec3(.48,.445,.364), lip*.52+.15*fleck);
	stone *= 1.-.48*seam-.28*crack;
	stone = mix(stone,stone*vec3(.87,.958,1.12),smoothstep(45.,124.,p.y));

	// Ledges hold small terraces of moss and grass. Scree picks out the
	// first bare rock and gives the cliff a broken foot in the meadow.
	float ledge = (1.-smoothstep(.18,.5,slope)) * smoothstep(.39,.64,crest+.36*(lichen-.5));
	float rise = smoothstep(.35,11.0,p.y);
	float scrub = smoothstep(.27,.69,lichen+.41*(crest-.5));
	vec3 turf = mix(vec3(.10,.177,.075),vec3(.258,.32,.107),scrub);
	turf = mix(turf, vec3(.183,.219,.129), smoothstep(30.,92.,p.y)*.77);
	turf = mix(turf, floor_color*.77,ash_zone*.89);
	turf *= .94+.10*floor(chip*4.)/3.;
	float exposure = slope + (crest-.5)*.31 + (chip-.5)*.086;
	float bare = smoothstep(.133,.353,exposure)*smoothstep(3.,16.,p.y+(lichen-.5)*5.);
	bare = max(bare, smoothstep(53.,94.,p.y)*.95);
	bare *= 1.-.61*ledge*(1.-smoothstep(35.,92.,p.y));
	float scree = smoothstep(2.,8.,p.y) * (1.-smoothstep(12.,32.,p.y));
	bare = max(bare,scree*smoothstep(.55,.71,chip*.37+crest*.41+lichen*.22)*.77);
	float moss = smoothstep(.47,.72,lichen+.28*(chip-.5)) * max(lip,ledge);
	stone = mix(stone, vec3(.201,.247,.102),moss*.74*(1.-smoothstep(45.,79.,p.y)));
	vec3 result = mix(turf, stone, bare);

	// A high snow line with sheltered pockets and a cool blue broken underside.
	float north = -p.z;
	float alpine = smoothstep(660.,1100.,north);
	float frost = p.y + (crest-.5)*32. + (broad-.5)*41. + (chip-.5)*3. + 15.*ledge;
	float winter = smoothstep(126.-43.*alpine,146.-38.*alpine,frost);
	float shelf = 1.-smoothstep(.29,.66,slope + (lichen-.5)*.36);
	float snow = clamp(winter*(shelf+.23*lip),0.,1.);
	float ice = smoothstep(.07,.45,snow);
	result = mix(result,vec3(.312,.41,.455),ice*.83);
	vec3 powder = mix(vec3(.446,.549,.598),vec3(.697,.72,.688),sun*.55+.45*face);
	result = mix(result,powder,smoothstep(.25,.60,snow));
	float haze = smoothstep(1190.,1890.,north);
	result = mix(result,vec3(.29,.365,.44), .42*haze);
	return mix(floor_color,result,rise);
}

// Sky fill keeps west-facing walls readable under the existing day/night rig.
vec3 skylit_slope(vec3 slope) {
	vec3 n = normalize(slope);
	return normalize(n + vec3(.0,.31*(1.-n.y),.0));
}

// Cut ledges into the existing triangle grid above the walking surface.
// Fade on shallow inclines where the pine trunks use the original height.
float split_stone(vec3 p, vec3 up, sampler2D grain) {
	float steep = smoothstep(.178,.43,1.-up.y)*smoothstep(5.5,17.,p.y);
	float block = textureLod(grain,p.xz/167.,0.).r;
	float chip = textureLod(grain,p.xz/35.,0.).r;
	float shelf = fract((p.y + .126*p.x + .071*p.z + (block-.5)*9.0)/8.7);
	float cornice = smoothstep(.32,.63,shelf)-shelf;
	return steep * (cornice*4.9+1.57*(chip-.5));
}

vec3 exposed_face(vec3 p, vec3 normal_ws) {
	vec3 n = normalize(normal_ws);
	vec3 facet = normalize(cross(dFdy(p), dFdx(p)));
	facet *= sign(dot(facet,n));
	float ledge = smoothstep(.04,.38,1.-n.y)*smoothstep(4.,15.,p.y);
	return normalize(mix(n, facet, ledge*.52));
}
