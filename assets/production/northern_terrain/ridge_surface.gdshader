shader_type spatial;
render_mode diffuse_toon, specular_disabled;

uniform sampler2D meadow : source_color, filter_nearest, repeat_enable;
uniform sampler2D dirt : source_color, filter_nearest, repeat_enable;
uniform sampler2D tone_noise : filter_linear, repeat_enable;
uniform vec3 slate_dark : source_color = vec3(0.245,0.265,0.274);
uniform vec3 slate_body : source_color = vec3(0.45,0.48,0.48);
uniform vec3 slate_light : source_color = vec3(0.543,0.569,0.573);
varying vec3 ridge_pos;
varying vec3 ridge_normal;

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

void vertex(){
	ridge_pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	ridge_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	if (ridge_pos.y < .15) discard;
	vec3 p=floor(ridge_pos*4.2)/4.2;
	vec3 n=normalize(ridge_normal);
	float big=texture(tone_noise,p.xz/90.0).r;
	float mid=texture(tone_noise,p.xz/30.0+vec2(.37,.71)).r;
	float dry=smoothstep(.53,.76,mid);
	vec3 turf=texture(meadow,p.xz/56.0).rgb*vec3(1.0,1.045,1.0);
	turf*=mix(.925,1.065,smoothstep(.20,.80,big*.75+mid*.25));
	turf*=mix(vec3(1),vec3(1.073,1.003,.914),dry*.35);
	vec3 earth=texture(dirt,p.xz/43.0).rgb;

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
	float tops=smoothstep(31.,64.,p.y)*smoothstep(.33,.67,weather)*.79;
	float stone_face=max(exposed_rock,tops);
	vec3 color=mix(turf,earth,apron) * mix(1.0,0.86,smoothstep(2.0,28.0,p.y));
	ALBEDO=mix(color,rock,stone_face);
	ROUGHNESS=1.0;
}
