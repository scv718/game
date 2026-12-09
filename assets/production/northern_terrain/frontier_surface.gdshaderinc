uniform vec3 slate_dark : source_color = vec3(0.245,0.265,0.274);
uniform vec3 slate_body : source_color = vec3(0.45,0.48,0.48);
uniform vec3 slate_light : source_color = vec3(0.543,0.569,0.573);

float key(vec2 p) {
	return fract(sin(dot(p,vec2(77.6,183.1)))*41876.13);
}
float value(vec2 p) {
	vec2 base=floor(p);
	vec2 f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(key(base),key(base+vec2(1,0)),f.x),
		mix(key(base+vec2(0,1)),key(base+vec2(1,1)),f.x),f.y);
}

vec3 massif_surface(vec3 world_pos, vec3 surface_normal, vec3 floor_color, float ash_zone){
	vec3 p=floor(world_pos*4.2)/4.2;
	vec3 n=normalize(surface_normal);
	float big=noise(p.xz*.46);
	float mid=noise(p.xz*1.3+vec2(13.7,27.5));
	float dry=smoothstep(.53,.76,mid);
	vec3 turf=texture(tex_grass,p.xz/grass_units).rgb*grass_tint;
	turf*=mix(.925,1.065,smoothstep(.20,.80,big*.75+mid*.25));
	turf*=mix(vec3(1),vec3(1.073,1.003,.914),dry*.35);
	vec3 earth=texture(tex_dirt,p.xz/43.0).rgb;

	// Bedding is angled to the slope and unresolved joints break each exposed layer.
	vec2 exposed=vec2(p.x+.13*p.z, .67*p.y-.32*p.z);
	float shift=value(exposed*vec2(.067,.042));
	float strata=exposed.y*.166+exposed.x*.034+(shift-.5)*1.18;
	float joint=value(vec2(exposed.x*.115+strata*.19, floor(strata)*.95));
	float slab=value(exposed*vec2(.135,.165)+vec2(2.7,5.1));
	float chips=value(exposed*.48+vec2(3.9,7.8));
	float band=floor(clamp(slab*.65+joint*.24+chips*.11,0.0,.99)*5.0)/4.0;
	vec3 rock=mix(slate_dark, slate_body, .30+band*.66);
	rock=mix(rock,slate_light,step(.52,slab)*(.18+.21*band));
	float seam=1.0-smoothstep(.040,.095, min(fract(strata),1.0-fract(strata)));
	rock*=1.0-seam*smoothstep(.31,.56,joint)*.36;
	rock*=mix(.88,1.09,step(.61,chips));
	float vertical_joint=min(fract((exposed.x+shift*7.6)/9.0),1.0-fract((exposed.x+shift*7.6)/9.0));
	float crack=(1.0-smoothstep(.015,.072,vertical_joint))*smoothstep(.36,.61,slab);
	rock=mix(rock,slate_dark,crack*.48);
	rock*=mix(vec3(1.0),vec3(.95,.99,1.048),smoothstep(26.,75.,p.y));

	// Keep the first few meters grassy, then let the rock appear in irregular patches.
	float weather=value(p.xz*.038+vec2(5.5,2.4));
	float lithic=value(p.xz*.104+vec2(.85,4.5));
	float steepness=1.0-n.y;
	float apron=smoothstep(2.8,13.0,p.y) * smoothstep(.48,.84,lithic) * .35;
	float exposed_rock=smoothstep(.15,.40,steepness+(weather-.50)*.27)*smoothstep(7.0,24.0,p.y);
	float tops=smoothstep(61.,131.,p.y)*smoothstep(.38,.77,weather)*.65;
	float stone_face=max(exposed_rock,tops);
	vec3 color=mix(turf,earth,apron) * mix(0.95,0.83,smoothstep(2.0,29.0,p.y));
	color = mix(color, floor_color * vec3(1.05,1.03,1.0), ash_zone*.88);
	vec3 stone = mix(color,rock,stone_face);
	float rise = smoothstep(.14,13.0,p.y);
	// Sparse, matte deposits on sheltered shelves at the northern lip.
	float north = -p.z;
	float patch = value(p.xz*vec2(.039,.056)+vec2(7.1,2.8));
	float pocket = value(p.xz*.071+vec2(.2,10.5));
	float snow_edge = smoothstep(1096.0,1186.0,north+(weather-.5)*38.0);
	float outer_limit = 1.0-smoothstep(1277.0,1434.0,north);
	float high_ground = smoothstep(68.0,121.0,p.y+(weather-.5)*17.0);
	float ledge = smoothstep(.57,.88,n.y+(patch-.5)*.14);
	float drift = smoothstep(.435,.665,patch*.62+pocket*.38);
	float deposit = snow_edge*outer_limit*high_ground*ledge*drift*.87;
	vec3 powder = mix(vec3(.63,.73,.755),vec3(.72,.81,.825),patch);
	stone = mix(stone,powder,deposit);

	// The far rocks keep a cooler cast and quieter detail.
	float haze = smoothstep(1340.0,2295.0,north);
	vec3 distant_rock = vec3(.422,.465,.508)*mix(.87,1.11,slab);
	stone = mix(stone,distant_rock,haze*.60);
	return mix(floor_color,stone,rise);
}
