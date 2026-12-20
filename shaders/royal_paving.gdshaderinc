// Paving uses world units and the same tone palette as the gate threshold.
// Long bands guide the eye to the fountain. Service lanes keep a quieter curb.
vec3 capital_paving(vec2 p, vec3 original, float inset, float mottling) {
	vec2 ap = abs(p);
	vec2 axes = ap.x >= ap.y ? p : p.yx;
	float across = abs(axes.y);
	float reach = abs(axes.x);
	bool avenue = across < 3.25 && reach > 12.8 && reach < 134.;
	vec2 st = avenue ? axes / vec2(1.28, .847) : p / vec2(1.126,.824);
	st.x += .5 * mod(floor(st.y),2.);
	vec2 stone_id = floor(st);
	vec2 f = fract(st);
	vec2 margin = min(f,vec2(1.)-f);
	float edge = min(margin.x*1.38,margin.y);
	float seed = hash(stone_id);
	float worn = floor(mottling*5.) * .026;
	vec3 flag = mix(c_cob, c_cob_light, .13+.64*seed);
	flag = mix(flag,original,.32) * vec3(1.06,1.06,1.10);
	vec3 shade = mix(c_cob_gap*1.35, flag, smoothstep(.01,.057,edge));
	if (edge>.053 && edge<.116 && f.y>.5) shade *= 1.15;
	if (inset < .45) {
		float tick = (ap.x >= ap.y) ? p.x : p.y;
		shade = mix(c_cob_dark, c_cob, .46+hash(floor(p*.75))*.52);
		if (inset<.104) shade *= .63;
		if (inset>.322) shade *= 1.35;
	} else if (avenue) {
		// A double row in slate and ochre, with small diamond inlays.
		if (across>1.37 && across<1.94) {
			float cell = abs(fract((axes.x+.83)/1.66)-.5);
			shade = mix(vec3(.084,.083,.099),vec3(.13,.147,.158),seed);
			if (cell>.453) shade *= .64;
			if (across<1.50 || across>1.823) shade = vec3(.36,.234,.133);
			if (cell*1.66+abs(across-1.656)<.216) shade=vec3(.53,.372,.171);
		}
		vec2 repeat_cell = abs(vec2(mod(axes.x+6.,12.)-6.,axes.y));
		float diamond = repeat_cell.x + repeat_cell.y;
		if (diamond<.975) {
			shade=vec3(.104,.103,.121);
			if (diamond<.779) shade=vec3(.394,.269,.153);
			if (diamond<.589) shade=vec3(.106,.125,.155);
			if (diamond<.26) shade=vec3(.69,.475,.216);
		}
	}
	return shade*(.963+worn);
}

// The approach to each smaller gate fans out from the wheel track. The
// eastern ramp follows the bend to the creek. The west has a raised threshold.
vec3 gate_apron(vec2 p, vec3 ground, float edge, float mottling) {
	vec2 axis;
	float bend;
	bool west = p.x < -112.0;
	if (abs(p.x) > abs(p.y)) {
		axis = vec2(west ? -p.x - 135.9 : p.x - 142.1, p.y);
		bend = west ? 0. : .5013;
	} else {
		bool north = p.y < 0.;
		axis = vec2(north ? -p.y - 129.8 : p.y - 135.9, p.x);
		bend = north ? 0. : .08571;
	}
	if (abs(axis.x) > 23. || abs(axis.y) > 26.) return ground;
	float lane = axis.y - bend * max(axis.x,0.);
	float across = abs(lane);
	float u = axis.x;
	float wide = west ? 10.98 : 4.61;
	float half_width = mix(wide + .92, 2.49, smoothstep(3.6,west?19.:15.,abs(u)));
	float dust = (edge-.5)*1.42 + (mottling-.5)*1.85;
	float boundary = max(across-half_width, max(-(west?16.5:10.)-u,u-(west?20.3:17.8)));
	float apron = 1.-smoothstep(.32,2.92,boundary+dust);
	float shoulder = abs(abs(u)-6.21);
	float skirt = (1.-smoothstep(.29,2.47,shoulder+.69*dust)) * (1.-smoothstep(wide+1.92,wide+9.1,abs(axis.y)));
	if (u < 0.) skirt *= .28;
	vec3 grit = mix(c_dirt,c_dirt_light,.21+.66*edge)*vec3(.88,.91,.97);
	vec3 base = mix(ground,grit,max(skirt,apron)*.71);
	if (boundary>.74) return base;
	vec2 blocks = axis/vec2(.915,1.248);
	blocks.y += .5*mod(floor(blocks.x),2.);
	vec2 f = fract(blocks);
	float toss = hash(floor(blocks));
	float lip = min(min(f.y,1.-f.y)*1.33,min(f.x,1.-f.x));
	vec3 stone = mix(c_cob_dark,c_cob_light,.17+.64*toss);
	stone *= vec3(.96, .97, 1.036)*(.93+.13*edge);
	if (lip<.062) stone *= .53;
	else if (f.x>.86 && lip<.134) stone*=1.2;
	if (abs(u)<7.6 && abs(lane)>wide-.91) stone*=.758;
	if (abs(u)<6.88 && (abs(u) > 6.39 || abs(lane)>wide-.48)) stone*=1.13;
	if (u>5.2 && u<6.18 && abs(lane)<wide-.02) {
		stone = mix(vec3(.108,.112,.125),vec3(.178,.185,.202),toss);
		if (u<5.39 || u>6.02) stone=vec3(.367,.235,.108);
		if (abs(u-5.71)+abs(mod(axis.y+.92,1.84)-.92)<.286) stone=vec3(.47,.314,.113);
	}
	float loss = smoothstep(8.,west?19.8:17.2,u);
	float chips = smoothstep(.29,.87,toss+.31*(mottling-.5));
	float wear = mix(1.,chips,loss);
	float trim = (1.-smoothstep(-.27,.61,boundary+.35*dust+.46*(toss-.5)));
	wear *= (1.-.97*loss) * smoothstep(west?-16.3:-10.,west?-11.2:-7.3,u);
	return mix(base,stone,trim*wear);
}
