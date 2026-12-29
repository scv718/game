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

// Ceramic shopkeepers' eight-point star in the open centre of the market.
// Its spokes refer back to the gilded compass on the fountain.
vec3 q_market(vec2 p, float inset, float pixel, float pigment, out float lift) {
	vec2 axis = vec2(p.x+p.y,p.x-p.y)*.7071068;
	vec3 floor_color = q_block(axis,vec2(1.46,1.04),vec3(.262,.194,.14),vec3(.459,.355,.253),pixel,.029,lift);
	float lip = 1.-smoothstep(.69-pixel,.69+pixel,inset);
	if (lip>.0) {
		float seam;
		vec3 curb = q_block(p.yx, vec2(1.18,.77),vec3(.152,.137,.124),vec3(.251,.203,.161),pixel,.034,seam);
		curb = mix(curb, q_ochre*.91, q_stripe(inset-.54,.064,pixel*.68));
		curb *= .74+.26*smoothstep(-.07,.18,inset);
		floor_color = mix(floor_color,curb,lip);
		lift += .043*lip;
	}
	vec2 q = p - vec2(-29.6,-45.5);
	float radial_d = length(q);
	if (radial_d<5.15) {
		float arc = atan(q.y,q.x+.00001);
		float spoke = abs(mod(arc+.392699,.785398)-.392699);
		float ray = (cos(spoke)+1.98*abs(sin(spoke)))*radial_d;
		float border = q_stripe(radial_d-4.52,.33,pixel*.62);
		float inner = 1.-smoothstep(4.17-pixel,4.17+pixel,radial_d);
		vec3 painted = mix(vec3(.43,.325,.226),vec3(.525,.422,.266),.5+.5*cos(arc*8.));
		painted = mix(painted,q_glaze,1.-smoothstep(3.99-pixel,3.99+pixel,ray));
		painted = mix(painted,mix(q_ochre,vec3(.79,.56,.25),step(0.,sin(arc*8.))),
				1.-smoothstep(3.46-pixel,3.46+pixel,ray));
		painted = mix(painted,q_slate,1.-smoothstep(.98-pixel,.98+pixel,radial_d));
		painted = mix(painted,q_ochre,1.-smoothstep(.7-pixel,.7+pixel,radial_d));
		floor_color=mix(floor_color,painted,inner*.88);
		vec3 ring=mix(q_glaze,q_ochre,q_stripe(abs(radial_d-4.52)-.24,.065,pixel*.58));
		ring=mix(ring,vec3(.69,.45,.21),1.-smoothstep(.18-pixel,.18+pixel,abs(sin(arc*8.))*.78+abs(radial_d-4.52)));
		floor_color=mix(floor_color,ring,border*.94);
		lift += .016*border;
	}
	return floor_color*(.932+.145*pigment);
}

// Narrow brick verge, worn centre and broken grass line in front of the houses.
vec3 q_cottage(vec2 p, float inset, float pixel, float pigment, float fleck, out float lift) {
	vec2 axis = abs(p.x-18.6) < 2. && abs(p.y-36.1) > 1.6 ? p.yx : p;
	vec3 bricks = q_block(axis+.048*fleck,vec2(.84,.49),vec3(.249,.107,.064),vec3(.45,.241,.126),pixel,.029,lift);
	float rim = 1.-smoothstep(.24,.58,inset+.17*(pigment-.5));
	vec3 track = mix(vec3(.237,.15,.076), vec3(.429,.272,.132), pigment*.76+fleck*.24);
	float patina = smoothstep(.28,.67,pigment*.4+fleck*.6+inset*.1);
	lift *= .96-.65*patina*(1.-rim);
	return mix(mix(bricks,track,.32+.51*patina),bricks*.84,rim);
}

// Bluish dressed slabs at the guardhouse, grit between wheel marks, sandstone kerbs.
vec3 q_drill(vec2 p, float inset, float pixel, float pigment, float fleck, out float lift) {
	vec2 axis=abs(p.y)<5. ? p : p.yx;
	vec3 block=q_block(axis,vec2(1.68,1.09),vec3(.118,.126,.156),vec3(.247,.231,.22),pixel,.041,lift);
	float alignment = (abs(p.y)<5. && p.x<-66.) ? abs(p.y) : abs(p.x+91.1);
	float yard = smoothstep(17.5,23.,p.y);
	float wheel = q_stripe(alignment-1.38,.154+fleck*.095,pixel+.11);
	float grip = smoothstep(.47,1.52,inset);
	vec3 grit=mix(vec3(.171,.135,.107),vec3(.302,.215,.143),pigment);
	vec3 slab = mix(block,grit,grip*(.15+.41*yard+.22*fleck));
	slab *= 1.0-.21*wheel*(1.-yard)*grip;
	float kerb=1.0-smoothstep(.46-pixel,.46+pixel,inset);
	slab = mix(slab,block*vec3(.66,.74,.85),kerb);
	slab = mix(slab,vec3(.362,.279,.186),.71*q_stripe(inset-.54,.065,pixel*.75));
	lift += kerb*.05 - wheel*.013;
	return slab;
}

vec3 quarter_paint(vec2 p, vec3 lawn, float mid, float fleck, float broad, float apron, float extra_lane,
		out float rough, out float lift) {
	float pixel=clamp(max(length(dFdx(p)),length(dFdy(p))),.013,.48);
	vec4 d=(texture(quarter_distances,p/256.+.5)-.5)*6.4;
	// Preserve authored surface detail at crossings and paint newly added links on grass.
	float original=max(max(d.x,d.y),max(d.z,d.w));
	if (original < 0.) d.w=max(d.w,min(extra_lane,3.2));
	float radial_d=length(p);
	float square=14.18-radial_d;
	float lane=max(max(d.x,d.y),max(d.z,d.w));
	float nearest=max(max(lane,square),.18-apron);
	float brush=mix(mid,broad,.31);
	float grain=village_noise(p*.74);
	float breakup=(fleck-.5)*.56+(grain-.5)*.54+(mid-.5)*.29;
	rough=1.;
	lift=0.;
	lawn*=mix(vec3(.933,.972,.915),vec3(1.035,1.038,.984),brush);
	if (nearest< -2.65) return lawn;
	float wear=smoothstep(-2.36,-.1,nearest+breakup*1.25);
	vec3 dust=mix(vec3(.178,.114,.069),vec3(.354,.259,.144),mid);
	lawn=mix(lawn,dust,wear*(.30+.37*smoothstep(-.9,-.12,nearest)));
	vec3 floor_color=lawn;
	if (apron<.86) {
		float plinth;
		vec3 pad=q_block(p,vec2(1.24,.82),vec3(.135,.117,.107),vec3(.279,.218,.173),pixel,.035,plinth);
		if (p.y>18. && p.y<54. && p.x>-17. && p.x<54.) {
			pad=mix(pad,dust,.43);
		} else if (p.y< -32. && p.x< -24.) {
			pad*=vec3(1.11,1.07,.99);
		} else if (p.x< -70.) {
			pad*=vec3(.86,.955,1.13);
		}
		pad*=.84+.26*smoothstep(-.35,.25,apron);
		float pad_mix=1.-smoothstep(.07,.45,apron+breakup*.2);
		floor_color=mix(floor_color,pad,pad_mix);
		lift=plinth*pad_mix;
	}
	if (lane>-.72) {
		vec3 block;
		float h;
		float edge_noise=breakup*.18;
		float aa=max(.065,pixel*.83);
		if (lane==d.x) {
			block=q_market(p,lane,pixel,brush,h);
			rough=.79;
		} else if (lane==d.z) {
			block=q_drill(p,lane,pixel,brush,grain,h);
			rough=.925;
		} else if (lane==d.y) {
			block=q_cottage(p,lane,pixel,brush,grain,h);
			edge_noise=breakup*.98;
			aa+=.17;
			rough=.967;
		} else {
			vec3 original=q_block(p,vec2(1.28,.847),vec3(.16,.127,.103),vec3(.353,.27,.194),pixel,.032,h);
			block=capital_paving(p,original,lane,fleck);
			if (min(abs(p.x),abs(p.y))>3.2) block=mix(block,original,.58);
			rough=.872;
		}
		float coverage=smoothstep(-aa,aa,lane+edge_noise);
		floor_color=mix(floor_color,block,coverage);
		lift=mix(lift,h,coverage);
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
