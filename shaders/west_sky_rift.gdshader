shader_type spatial;
render_mode unshaded, cull_disabled;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453);
}

float cloud_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}

void fragment() {
	vec2 cells = vec2(416,296);
	vec2 cell = floor(UV*cells);
	vec2 q = ((cell+0.5)/cells*2.0-1.0)*vec2(1.45,1.58);
	float r = length(q);
	vec2 dir = q/max(r,.001);
	float a = atan(q.y,q.x);
	float rag = cloud_noise(dir*5.0)*.17 + cloud_noise(dir*19.0)*.09 + cloud_noise(dir*41.0)*.03;
	float d = r-(.85+rag+.039*sin(3.0*a+.8));
	float tick = floor(TIME*9.0)/9.0;
	float pulse = .84+.16*sin(tick*2.4+a*3.0);
	vec3 col = vec3(.016,.006,.025);
	float line = exp(-abs(d)*98.0);
	float haze = exp(-abs(d)*19.0);
	float sector = (a+3.14159)*5.57;
	float id = floor(sector);
	float bend = cloud_noise(vec2(r*17.0,id))*.18;
	float delta = abs(fract(sector)-.5-bend);
	float ray = (1.0-smoothstep(.009,.044,delta))*max(0.,1.0-max(d,0.)/(.11+.55*hash(vec2(id,4.0))))*step(0.,d);
	if (d>0.0) {
		float coverage=max(haze*.85,ray);
		if (coverage<.025 || coverage<hash(cell)*.78) discard;
		col=vec3(.065,.012,.12);
	}
	float ember=step(.9988,hash(cell+vec2(71,9)))*(1.0-smoothstep(-.30,-.10,d));
	col+=vec3(.21,.12,.29)*ember+vec3(.68,.12,.92)*haze*pulse+vec3(1.,.59,1.)*line+vec3(.68,.24,.86)*ray*pulse;
	if (d > 0.0) {
		float edge_gain = mix(.53, .82, 1.0-smoothstep(.01,.10,d));
		col *= edge_gain;
	}
	ALBEDO=col;
}
