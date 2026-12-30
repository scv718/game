// RGBA distance fields, 4 samples per world unit. Far/near filtering is in world space.
uniform sampler2D quarter_distances : filter_linear, repeat_disable;
const vec3 q_ochre = vec3(.57,.322,.094);
const vec3 q_slate = vec3(.085,.099,.129);
const vec3 q_glaze = vec3(.033,.164,.164);

float q_stripe(float d, float w, float aa) {
	return 1.0 - smoothstep(w-aa, w+aa, abs(d));
}

// Each block has a joint, a lit edge, a small opposing bevel and a face.
// Derivatives of the bevel are used by the stock terrain normal function.
vec3 q_block(vec2 uv, vec2 dims, vec3 a, vec3 b, float pixel, float gap, out float stone_lift) {
	vec2 q = uv/dims;
	q.x += .5*mod(floor(q.y),2.0);
	vec2 cell = floor(q);
	vec2 f = fract(q);
	float variation = village_hash(mod(cell, 117.0));
	vec2 side = min(f,1.0-f)*dims;
	float margin = min(side.x,side.y);
	float aa = pixel*.55;
	float round_edge = min(margin, (side.x+side.y)*.72-.015);
	float cover = smoothstep(gap-aa,gap+aa,round_edge);
	float bevel = smoothstep(gap-aa, gap+.073+aa, round_edge);
	float upper = step(min(f.x*dims.x, f.y*dims.y),margin+.001);
	vec3 body = mix(a,b,.09+variation*.82);
	vec3 grout = mix(a*.47,b*.45,.17);
	float filter_distance = smoothstep(.06,.32,pixel);
	stone_lift = (.024*bevel+.008*variation*cover)*(1.-filter_distance*.9);
	vec3 facet = mix(grout,body * (1.+(upper-.5)*.44*(1.-bevel)),cover);
	return mix(facet,body*.934,filter_distance*.58);
}

// The four compact gate centres come from the same layout as the doors.
// This is a paint mask only. Positive depth is outside the wall.
uniform vec4 quarter_gates;
vec3 q_port(vec2 p) {
	bool x_axis = abs(p.x) > abs(p.y);
	bool north_port = x_axis && p.x < 0.;
	float u = x_axis ? (north_port ? quarter_gates.x-p.x : p.x-quarter_gates.y)
		: (p.y < 0. ? quarter_gates.w-p.y : p.y-quarter_gates.z);
	float reach = north_port ? 21. : 16.8;
	if (u < -19. || u > reach+3.) return vec3(-9.,-20.,0.);
	float bend = x_axis ? (north_port ? 0. : .5013) : (p.y < 0. ? 0. : .08571);
	float side = abs((x_axis ? p.y : p.x) - bend * max(u,0.));
	float wide = north_port ? 11.29 : 4.56;
	float inner = north_port ? 3.80 : (x_axis ? 2.35 : (p.y < 0. ? 2.55 : 2.90));
	float throat = u < 0. ? inner : 2.55;
	float a = north_port ? 5.1 : 2.4;
	float b = north_port ? 15.85 : 10.45;
	float t = clamp((abs(u)-a)/(b-a),0.,1.);
	float width = mix(wide,throat,t*t*(3.-2.*t));
	float slope = (wide-throat)*6.*t*(1.-t)/(b-a);
	float inset = (width - side)*inversesqrt(1.+slope*slope);
	// The inner end is already inside the existing road.
	inset = min(inset,min(reach-u,u+(north_port ? 18.7 : 13.9)));
	return vec3(inset,u,smoothstep(reach-11.5,reach,u));
}

// Dark basalt fillets with restrained brass studs. The inlay is set into
// the same stones on the approach as on the avenue, including the junction.
vec3 q_inlay(vec2 p, vec3 stone, float pixel, float inset, float level) {
	vec2 axial = abs(p.x)>abs(p.y) ? p : p.yx;
	float side = abs(axial.y);
	if (side > 2.27 || level < .002) return stone;
	float aa = max(pixel*.55,.025);
	float line = q_stripe(side-1.74,.165,aa);
	float brass = q_stripe(abs(side-1.74)-.123,.033,aa);
	float tick = abs(mod(axial.x+1.41,2.82)-1.41);
	float stud = 1.-smoothstep(.13-aa,.13+aa,tick+abs(side-1.74));
	vec3 band = mix(q_slate*1.07,vec3(.49,.317,.148),clamp(brass+.92*stud,0.,1.));
	stone = mix(stone,band,line*.92*level*smoothstep(.34,.84,inset));
	// Inset lozenges are centred on every twelfth course.
	float shape = abs(mod(axial.x+5.64,11.28)-5.64)+side;
	float rim = 1.-smoothstep(.83-aa,.83+aa,shape);
	vec3 crest = mix(q_slate,vec3(.538,.367,.185),q_stripe(shape-.604,.078,aa));
	crest = mix(crest,vec3(.67,.46,.19),1.-smoothstep(.268-aa,.268+aa,shape));
	return mix(stone,crest,rim*level*.89);
}

// On the road, at a junction and on forecourts, the same world-space grid
// is used. The district masks can tint or wear the face but never rotate it.
vec3 q_course(vec2 p, float pixel, float pigment, float grain, out float h) {
	vec3 slab=q_block(p.yx+vec2(.705,.47),vec2(1.41,.94),
		vec3(.184,.153,.126),vec3(.344,.277,.213),pixel,.031,h);
	return slab*(.914+.097*pigment+.067*grain);
}

vec3 q_border(vec3 stone,float inset,float width,float pixel,float courtyard,inout float height) {
	float aa=max(.028,pixel*.57);
	float verge=1.-smoothstep(width-aa,width+aa,inset);
	float seam=q_stripe(inset-width,.048,aa);
	float glint=q_stripe(inset-(width-.097),.048,aa);
	vec3 curb=stone*vec3(.675,.708,.764);
	curb=mix(curb,vec3(.40,.309,.209),glint*(.54+.32*courtyard));
	stone=mix(stone,curb,verge);
	height+=.028*verge-.017*seam;
	return stone*(1.-.29*seam)*(.74+.26*smoothstep(.01,.21,inset));
}

vec3 quarter_paint(vec2 p, vec3 lawn, float mid, float fleck, float broad, float apron, float extra_lane,
		bool inside, out float rough, out float lift) {
	float pixel=clamp(max(length(dFdx(p)),length(dFdy(p))),.013,.48);
	vec3 door=q_port(p);
	vec4 d=inside ? (texture(quarter_distances,p/256.+.5)-.5)*6.4 : vec4(-3.2);
	float lane=max(max(d.x,d.y),max(d.z,d.w));
	lane=max(lane,max(door.x,min(extra_lane,3.2)));
	float radial_d=length(p);
	float square=14.18-radial_d;
	if (!inside) apron=1.0e4;
	float nearest=max(max(lane,square),.18-apron);
	float brush=mix(mid,broad,.31);
	rough=1.;
	lift=0.;
	float blend=1.-smoothstep(1.,6.,door.y);
	if (inside) lawn*=mix(vec3(1.),mix(vec3(.933,.972,.915),vec3(1.035,1.038,.984),brush),blend);
	if (nearest< -2.65) return lawn;
	float grain=village_noise(p*.74);
	float breakup=(fleck-.5)*.56+(grain-.5)*.54+(mid-.5)*.29;
	float wear=smoothstep(-2.36,-.1,nearest+breakup*1.25);
	vec3 dust=mix(vec3(.178,.114,.069),vec3(.354,.259,.144),mid);
	// Weather the edges into the existing earth track, not a separate apron.
	float shoulder=wear*(.30+.37*smoothstep(-.9,-.12,nearest))*(1.-door.z);
	lawn=mix(lawn,dust,shoulder*mix(.63,1.,blend));
	vec3 floor_color=lawn;
	float h0;
	vec3 stone=q_course(p,pixel,brush,grain,h0);
	float aa=max(.065,pixel*.76);
	if (apron<.86) {
		vec3 base=stone*vec3(.82,.805,.784);
		float ph=h0;
		float edge=.15-apron;
		vec3 pad=q_border(base,edge,.36,pixel,0.,ph);
		float coverage=smoothstep(-aa-.06,aa+.06,edge+breakup*.24);
		floor_color=mix(floor_color,pad,coverage);
		lift=ph*coverage;
	}
	if (lane>-.76) {
		// District character lives in the patina. A single kerb follows the
		// outside contour, so no rim cuts across another street at a fork.
		float market=smoothstep(-.82,.85,d.x);
		float houses=smoothstep(-.54,1.2,d.y);
		float muster=smoothstep(-.65,1.3,d.z);
		float h=h0;
		vec3 block=stone*mix(vec3(1.),vec3(1.135,1.085,1.017),market);
		block*=mix(vec3(1.),vec3(.926,.982,1.059),muster);
		block=mix(block,dust,houses*(.23+.32*grain));
		block=q_border(block,lane,mix(.445,.33,houses),pixel,market,h);
		float along=abs(p.x)>abs(p.y)?p.x:p.y;
		float range=abs(p.x)>abs(p.y)?(p.x<0.?115.36:64.38):(p.y<0.?0.:104.);
		float line=(1.-smoothstep(range-3.2,range,abs(along)))*smoothstep(12.,14.,radial_d);
		block=q_inlay(p,block,pixel,lane,line);
		float coverage=smoothstep(-aa,aa,lane+breakup*(.162+.43*houses));
		if (door.z>.001) {
			vec2 id=floor((p.yx+vec2(.705,.47))/vec2(1.41,.94));
			id.x=floor((p.y+.705)/1.41+.5*mod(id.y,2.));
			float age=village_hash(mod(id,117.));
			float erosion=smoothstep(.12,.92,door.z+.46*(age-.5)+.17*breakup);
			coverage*=(1.-erosion*.86)*(1.-smoothstep(.66,1.,door.z));
		}
		floor_color=mix(floor_color,block,coverage);
		lift=mix(lift,h,coverage);
		rough=mix(1.,.864-.055*market+.07*houses+.03*muster,coverage);
	}
	// The market's compass is the ceremonial exception, inside its old
	// rounded court. The brass ring meets the same grid as the side roads.
	vec2 q = p - vec2(-29.6,-45.5);
	float market_d = length(q);
	if (market_d<5.15) {
		float arc = atan(q.y,q.x+.00001);
		float spoke = abs(mod(arc+.392699,.785398)-.392699);
		float ray = (cos(spoke)+1.98*abs(sin(spoke)))*market_d;
		float border = q_stripe(market_d-4.52,.33,pixel*.62);
		float inner = 1.-smoothstep(4.17-pixel,4.17+pixel,market_d);
		vec3 painted = mix(vec3(.43,.325,.226),vec3(.525,.422,.266),.5+.5*cos(arc*8.));
		painted = mix(painted,q_glaze,1.-smoothstep(3.99-pixel,3.99+pixel,ray));
		painted = mix(painted,mix(q_ochre,vec3(.79,.56,.25),step(0.,sin(arc*8.))),
				1.-smoothstep(3.46-pixel,3.46+pixel,ray));
		painted = mix(painted,q_slate,1.-smoothstep(.98-pixel,.98+pixel,market_d));
		painted = mix(painted,q_ochre,1.-smoothstep(.7-pixel,.7+pixel,market_d));
		floor_color=mix(floor_color,painted,inner*.88);
		vec3 ring=mix(q_glaze,q_ochre,q_stripe(abs(market_d-4.52)-.24,.065,pixel*.58));
		ring=mix(ring,vec3(.69,.45,.21),1.-smoothstep(.18-pixel,.18+pixel,abs(sin(arc*8.))*.78+abs(market_d-4.52)));
		floor_color=mix(floor_color,ring,border*.94);
		lift += .016*border;
	}
	if (square>-.8) {
		float arc=atan(p.y,p.x+.00001);
		float h;
		vec2 polar=vec2(arc*12.86,radial_d);
		vec3 walk=q_block(polar,vec2(1.122,.776), vec3(.278,.211,.155),vec3(.455,.362,.26),pixel,.032,h);
		float edge=q_stripe(square-.41,.31,pixel*.6);
		float trim=q_stripe(square-.154,.054,pixel*.61)+q_stripe(square-.69,.056,pixel*.61);
		walk=mix(walk,q_slate,edge*.88);
		walk=mix(walk,q_ochre,min(1.,trim));
		float joint=smoothstep(-.07-pixel*.6,.06+pixel*.6,square);
		floor_color=mix(floor_color,walk,joint);
		lift=mix(lift,h,joint);
		rough=.76;
	}
	return floor_color;
}
