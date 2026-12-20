shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;

// Red separates the three basin surfaces, the falling arcs and their foam.
// Green staggers the gleam across the eight outlets.
varying vec3 point;
varying vec3 water_id;

void vertex() {
	point = VERTEX;
	water_id = COLOR.rgb;
	float stream = step(.36, COLOR.r) * (1.0 - step(.95, COLOR.r));
	float flow = clamp((COLOR.r - .43) * 2.32, 0., 1.);
	float wave = sin(TIME * 4.2 + COLOR.g * 23.0 - flow * 5.7);
	VERTEX.y += stream * .052 * sin(flow * 3.141593) * wave;
	if (COLOR.r > .95) {
		VERTEX.y += .088 * sin(TIME * 6.1 + dot(point.xz, vec2(12.0, 9.0)));
	}
}

void fragment() {
	vec3 p = floor(point * 22.) / 22.;
	float t = floor(TIME * 12.) / 12.;
	bool bath = water_id.r > .15 && water_id.r < .36;
	vec2 basin = bath ? p.xz - vec2(-3.47,2.875) : p.xz;
	float r = length(basin);
	vec3 water;
	float foam;
	if (water_id.r < .36) {
		float impact = p.y < 2.0 ? 3.59 : p.y < 4.7 ? 1.81 : .85;
		float tilt = atan(basin.y, basin.x + .0001);
		if (bath) { impact = 1.96; }
		float a = mod(tilt + .392699, .785398) - .392699;
		float d = length(vec2(r*cos(a) - impact, r*sin(a)));
		float band = fract(d * 1.75 - t * .93);
		float rings = smoothstep(.68,.85,band) * (1.-smoothstep(.91,1.,band));
		float wobble = .09 * sin(tilt * 5.0 + t * 1.4);
		float ripple = smoothstep(.77,.90,fract(r*1.4 - .53*t + wobble));
		float swirl = .5 + .5*cos(tilt*4.0 + wobble + r*2.7 + t);
		foam = max((.69*rings+.33)*(1.0-smoothstep(.18,.80,d)),ripple*(bath ? .22 : .55));
		water = mix(vec3(.015,.20,.36),vec3(.039,.46,.58),swirl);
	} else {
		float streak = fract(-water_id.r*6.0 + t*1.45 + water_id.g*3.);
		foam = .38 + .62*max(smoothstep(.6,.84,streak), step(.95, water_id.r));
		water = vec3(.065,.50,.72);
	}
	vec3 tint = mix(water, vec3(.68, .98, 1.), foam);
	ALBEDO = tint * .76;
	EMISSION = tint * (.19 + .16*foam);
	ROUGHNESS = .86;
}
