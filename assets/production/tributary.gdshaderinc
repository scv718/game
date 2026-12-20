float river_axis(float z) {
	return 336.0 + sin(z * (0.016 / 3.0)) * 81.0 + sin(z * (0.033 / 3.0) + 0.7) * 27.0;
}

float river_half_width(float z) {
	return 13.0 + 4.0 * sin(z * .007 + 1.0);
}

float tributary_x(float z, vec3 tributary_shape) {
	float trunk = river_axis(z);
	float local_x = tributary_shape.x + tributary_shape.y * sin(z * tributary_shape.z);
	return mix(local_x, trunk, smoothstep(290.0, 565.0, abs(z)));
}


// Pixel-size ripples use the river coordinate along the current, independent of
// the five-unit collision strips. A quieter, wider brush survives tactical zoom.
float water_hash(vec2 p) {
	vec3 h=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
	h+=dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}

float tributary_noise(vec2 p) {
	vec2 cell=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(water_hash(cell),water_hash(cell+vec2(1,0)),f.x),
		mix(water_hash(cell+vec2(0,1)),water_hash(cell+1.),f.x),f.y);
}

vec3 river_course(float across, float water_radius, float z, float clock, float creek, float ford) {
	float d=across/max(.1,water_radius);
	float ed=abs(d);
	float t=floor(clock*10.)*.10;
	float slow=tributary_noise(vec2(d*2.8,z*.094-t*.19));
	float reef=tributary_noise(vec2(across*.213,z*.136+11.2));
	float bend=d*water_radius+(.35*slow+.18*reef)*water_radius*.22;
	float slip=z-t*(1.6+.82*creek);
	float current=tributary_noise(vec2(bend*1.06,slip*.223-t*.12));
	float glint=tributary_noise(vec2(bend*2.11+slow*1.36,slip*.323));
	float lilt=tributary_noise(vec2(bend*.61-reef*.43,slip*.087));
	float shallows=smoothstep(.42,.995,ed+.33*(reef-.5)+.115*(current-.5));
	float pool=1.-smoothstep(.13,.77,abs(d+.147*sin(z*.061)+.23*(slow-.5)));
	vec3 deep=mix(vec3(.023,.106,.151),vec3(.030,.135,.169),creek);
	vec3 deep2=mix(vec3(.049,.213,.223),vec3(.062,.214,.225),creek);
	vec3 water=mix(deep2,deep,pool);
	vec3 light_bed=mix(vec3(.147,.306,.246),vec3(.262,.358,.235),reef);
	water=mix(water,light_bed,.97*shallows);
	water*=.84+floor(7.*slow)*.021+floor(6.*lilt)*.033;
	water=mix(water,vec3(.139,.304,.314),smoothstep(.69,.76,current)*.32);
	// A gravel fan and short broken crests mark the passable ford.
	if (ford>0.) {
		float gravel=water_hash(floor(vec2(across*.91,z*1.14)+.42*reef));
		float strand=tributary_noise(vec2(across*.41,z*.34));
		float bed=smoothstep(.31,.71,gravel*.35+strand*.65);
		water=mix(water,mix(vec3(.18,.241,.178),vec3(.41,.356,.226),bed),ford*.81);
		water=mix(water,vec3(.54,.53,.37),step(.8,gravel)*smoothstep(.55,.77,strand)*ford*.86);
	}
	float white=step(.817-.051*ford,glint)*smoothstep(.46,.71,current+.15*reef);
	float waveline=smoothstep(.74,.81,current)*smoothstep(.33,.68,glint+.13*slow);
	float foam=smoothstep(.913,.998,ed+.097*(current-.5)+.10*(reef-.5))*(.27+.68*step(.53,glint));
	water+=vec3(.117,.164,.142)*foam;
	water+=vec3(.085,.125,.116)*waveline+vec3(.16,.223,.20)*white;
	// Break the outermost line with wet shingle at the water's edge.
	float toe=(water_radius-abs(across))+.61*(reef-.5)+.34*(current-.5);
	float shingle=water_hash(floor(vec2(across*1.62,z*1.52)));
	water=mix(water,mix(vec3(.158,.192,.153),vec3(.243,.244,.175),shingle),1.-smoothstep(-.12,.18,toe));
	return water;
}

// Mud, pale stones and irregular tufts join both water meshes to the ground.
vec3 wet_margin(vec2 p, float distance_to_water, vec3 turf, vec3 clay, float span) {
	if (distance_to_water>span+3.) return turf;
	vec2 px=floor(p*5.)*.20;
	float tongue=tributary_noise(px*vec2(.077,.117));
	float tuft=tributary_noise(px*.43);
	float chip=water_hash(floor(px*1.67));
	float edge=distance_to_water + (tongue-.5)*3.6 + (tuft-.5)*1.2;
	float subtle=1.-smoothstep(1.,span+2.7,edge);
	float shelf=1.-smoothstep(.24,span,edge);
	float wet=1.-smoothstep(.05,1.13,distance_to_water+.47*(tuft-.5));
	vec3 mud=mix(clay*vec3(.96,.935,.87),vec3(.214,.181,.116),.41+.38*tuft);
	mud=mix(mud,vec3(.118,.151,.115),wet*.80);
	mud=mix(mud,mix(vec3(.17,.17,.135),vec3(.37,.357,.251),tongue),step(.848,chip)*smoothstep(.34,.55,tuft)*.72);
	vec3 bank=mix(turf,turf*vec3(.66,.843,.78),subtle*.84);
	return mix(bank,mud,max(wet,.88*shelf));
}

vec3 tributary_water(float across, float half, float z, vec3 water, vec3 light, float time) {
	float track=floor(z*5.)/5.;
	float m=floor(across*6.)/6.;
	vec3 creek_color=river_course(m,half,track,time,1.,0.);
	float bridge=1.-smoothstep(3.12,5.21,abs(z-22.08));
	return mix(creek_color, mix(water,light,.22),.13)*(1.-.19*bridge);
}

// Water from the high snow shelf crosses the actual horizon mesh. The cold
// spring starts as several threads and gathers into the first deep pool.
// Alpha here is a normal blend, so the spray stays legible on steep faces.
vec4 headwater_surface(vec3 pos, vec3 bank_color, float seconds) {
	float northing = -pos.z;
	float height = pos.y;
	float slope_run = smoothstep(1198.,1256.,northing);
	float mouth = (1.-smoothstep(1252.,1270.,northing));
	float down = pos.z-height*.61;
	vec2 px = floor(vec2(pos.x, down)*4.)*.25;
	float split = tributary_noise(px*vec2(.21,.099));
	float vein = tributary_noise(px*vec2(.52,.10));
	float island = smoothstep(.50,.81,split*.62+vein*.38);
	float t = floor(seconds*12.)/12.;
	float turn = 3.25*sin(northing*.187+.59) + 1.33*sin(northing*.35+.91);
	float u = pos.x - river_axis(pos.z) + turn*smoothstep(1198.,1224.,northing);
	float span = mix(river_half_width(pos.z),3.17,sqrt(slope_run)) * (.41 + .59*mouth);
	float lateral = abs(u)/max(span,.4);
	float broken = lateral + (split-.5)*.39 + .24*(vein-.5);
	float shelf = 1. - smoothstep(.98,2.3,broken);
	float water_mask = (1.-smoothstep(.78,1.15,broken))*mouth;
	float runoff = 1.-smoothstep(.61,.94,broken);
	vec3 rock = mix(bank_color, mix(vec3(.093,.105,.103),vec3(.213,.229,.238),vein),shelf*.74*mouth);
	float ribbon = tributary_noise(vec2(u*.92+island*.75,down*.083-t*.97));
	float spindrift = tributary_noise(vec2(u*2.1,down*.183-t*.71));
	float lip = tributary_noise(vec2(.33*u+.04*down,down*.19));
	float rush = smoothstep(.45,.68,ribbon*.54+spindrift*.46+.11*lip);
	float foam = smoothstep(.54,.82,spindrift*.57+ribbon*.43);
	float pool = (1.-smoothstep(1199.,1218.,northing));
	vec3 cold = mix(vec3(.026,.128,.163),vec3(.064,.249,.317),vein);
	cold = mix(cold,vec3(.328,.539,.583),rush*(.52+.48*runoff));
	cold = mix(cold,vec3(.76,.84,.842),foam*.81);
	cold *= 1.-smoothstep(.59,1.09,broken)*.26;
	if (pool>0.) {
		vec3 depth = river_course(u,river_half_width(pos.z),pos.z,seconds,0.,0.);
		float splash = smoothstep(.52,.76,spindrift)*.57*runoff;
		cold = mix(cold, mix(depth,vec3(.49,.69,.71),splash),pool);
	}
	// Broken crests spill over a pair of shelves into a wider plunge pool.
	float spray = tributary_noise(vec2(u*.46,down*.53-t*1.7));
	float arc = northing - .093*u*u + 1.4*(vein-.5);
	float step_dist = min(abs(arc-1226.),abs(arc-1206.)*.74);
	float surge = smoothstep(.29,.70,spray*.73+vein*.27);
	float head = 1.-smoothstep(.13,2.6,step_dist+1.6*(spray-.5));
	cold = mix(cold,vec3(.68,.786,.769),head*(.48+.5*surge));
	cold = mix(cold,vec3(.511,.699,.722),step(.82,spray)*runoff*.67);
	float rapids = smoothstep(.51,.96,island) * smoothstep(.23,.59,broken);
	water_mask *= 1.-rapids;
	return vec4(mix(rock,cold,water_mask),water_mask);
}
