// Local animation on the 512 x 288 painted room, below the people and hit targets.
shader_type canvas_item;
render_mode unshaded;

uniform int room = 0;

// Keep the grate and masonry still. Sample the painted flame in whole texels.
vec4 hearth(vec2 p, vec2 center, vec2 radius, float t) {
	vec2 q = (p - center) / radius;
	float distance_sq = dot(q, q);
	float flicker = sin(t * 1.7 + center.x) * 0.6 + sin(t * 3.1) * 0.4;
	vec2 sample_at = p;
	float taper = 0.0;
	if (distance_sq < 1.0) {
		taper = 1.0 - smoothstep(0.45, 1.0, distance_sq);
		vec2 drift = vec2(sin(p.y * 0.48 + t * 4.0) + sin(t * 2.2),
			2.6 * sin(p.x * 0.55 + t * 4.8) + 1.5 * sin(t * 2.7));
		sample_at += round(drift * taper);
	}
	float light = max(0.0, 1.0 - distance_sq * 0.18);
	return vec4((sample_at + 0.5) / vec2(512.,288.), taper, flicker * light * light);
}

// Small highlights rise and widen into a broken ring before disappearing.
float boiling(vec2 p, vec2 center, vec2 span, float t) {
	vec2 local = (p-center)/span;
	if (dot(local,local) > 1.0) { return 0.0; }
	float ink = 0.0;
	for (int i=0; i<6; i++) {
		float n = float(i);
		float age = fract(t * (0.60 + 0.055*n) + n*0.37);
		vec2 origin = center + span * vec2(sin(n*12.3+1.1)*0.73, cos(n*7.4)*0.38);
		vec2 d = p-round(origin + vec2(sin(age*4.0+n),-age*span.y*0.55));
		d.y *= 1.45;
		float r = 0.9 + age*2.3;
		float edge = 1.0-smoothstep(0.25,1.0,abs(length(d)-r));
		ink = max(ink, edge * (0.5+0.5*step(d.x+d.y,1.0)) * smoothstep(0.02,0.20,age)*(1.0-smoothstep(0.74,0.98,age)));
	}
	return ink;
}

float steam(vec2 p, vec2 origin, float t) {
	float rise = origin.y-p.y;
	if (rise<0.0 || rise>22.0 || abs(p.x-origin.x)>12.0) { return 0.0; }
	float x = sin(rise*0.24-t*2.1)*2.2+sin(rise*0.11-t)*2.1;
	return (1.0-smoothstep(0.4,1.8,abs(p.x-origin.x-x))) *
		(0.5+0.5*sin(rise*0.3-t*3.1)) * (1.0-rise/22.0)*0.49;
}

void fragment() {
	vec2 p = floor(UV * vec2(512.,288.));
	float t = floor(TIME * 10.0) / 10.0;
	vec2 sample_p = p;
	if (room==6 && p.x>=159.0 && p.x<=357.0 && p.y>86.0 && p.y<118.0) {
		// Wind catches the loose lower edge, never the awning poles.
		sample_p.y += round(2.0*sin(p.x*0.058+t*2.2)*smoothstep(86.,105.,p.y)*(1.0-smoothstep(110.,118.,p.y)));
	}
	vec3 col = texture(TEXTURE,(sample_p+0.5)/vec2(512.,288.)).rgb;
	// A room has at most two animated hearths. Sample the built-in canvas
	// texture here so the headless and Vulkan shader compilers share the path.
	vec4 fire[2];
	int count = 0;
	if (room==0) {
		fire[count] = hearth(p,vec2(89.,96.),vec2(21.,15.),t);
		count++;
	} else if (room==1) {
		fire[count] = hearth(p,vec2(245.,99.),vec2(24.,13.),t);
		count++;
		fire[count] = hearth(p,vec2(267.,217.),vec2(38.,10.),t+2.1);
		count++;
		col = mix(col,vec3(1.0,0.88,0.53),boiling(p,vec2(264.,164.),vec2(27.,12.),t)*0.90);
		col = mix(col,vec3(0.88,0.80,0.69),steam(p,vec2(252.,152.),t));
	} else if (room==2) {
		col = mix(col,vec3(0.89,1.0,0.68),boiling(p,vec2(266.,139.),vec2(26.,11.),t)*0.95);
		col = mix(col,vec3(0.91,0.62,1.0),boiling(p,vec2(394.,145.),vec2(21.,7.),t+2.)*0.85);
		col = mix(col,vec3(0.75,0.92,0.61),steam(p,vec2(266.,97.),t));
		fire[count] = hearth(p,vec2(394.,200.),vec2(23.,6.),t);
		count++;
	} else if (room==3) {
		fire[count] = hearth(p,vec2(113.,85.),vec2(38.,16.),t);
		count++;
	} else if (room==4) {
		float glow = max(0.0,1.0-length((p-vec2(260.,172.))/vec2(54.,49.)));
		col += vec3(0.13,0.07,0.20)*glow*(0.5+0.5*sin(t*2.4));
	} else if (room==5) {
		fire[count] = hearth(p,vec2(38.,34.),vec2(5.,6.),t);
		count++;
		fire[count] = hearth(p,vec2(486.,32.),vec2(5.,6.),t+1.7);
		count++;
	}
	for (int i=0; i<count; i++) {
		if (fire[i].z > 0.0) {
			vec3 moving = texture(TEXTURE, fire[i].xy).rgb;
			float hot = smoothstep(0.12, 0.45, max(col.r-col.b, moving.r-moving.b));
			col = mix(col, moving, fire[i].z * hot);
		}
		col *= 1.0 + vec3(0.12,0.076,0.032) * fire[i].w;
	}
	COLOR = vec4(col,1.0);
}
