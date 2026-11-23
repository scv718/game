shader_type spatial;
// 2026-11-21: 툰 조명(2단)은 살짝 기운 면이 바로 검게 떨어져 톱니처럼 보였다 → 고정 빛 방향으로 4단 부드러운 음영을 직접 칠한다.
render_mode unshaded, cull_disabled;
uniform sampler2D grain : source_color, filter_nearest, repeat_enable;
varying vec3 point;
varying vec3 wn;
void vertex(){point=VERTEX; wn=normalize((MODEL_MATRIX*vec4(NORMAL,0.0)).xyz);}
void fragment(){
	vec3 p=floor(point*2.0)*.5;
	float grit=dot(texture(grain,(p.xz+p.y*vec2(.45,1.2))/19.).rgb,vec3(.30,.59,.11));
	float bed=fract((p.y+p.x*.095+sin(p.z*.039)*2.8)/8.);
	float seam=smoothstep(.03,.11,bed)*(1.-smoothstep(.14,.25,bed));
	float dust=1.-smoothstep(.5,7.,p.y+grit*2.);
	// 2026-11-21: 오염 땅과 맞춘 보랏빛 검은 바위(예전 베이지는 주변과 따로 놀았다). 층 틈엔 옅은 보라 결.
	vec3 slate=mix(vec3(.045,.035,.058),vec3(.135,.105,.145),clamp(grit*2.1,0.,1.));
	vec3 col=mix(slate*(1.-.3*seam),vec3(.115,.095,.125)*(.75+grit),dust*.6);
	float lit=clamp(dot(normalize(wn),normalize(vec3(-0.35,0.85,0.40))),0.0,1.0);
	float shade=0.62+0.38*floor(lit*4.0+0.5)/4.0;
	ALBEDO=(col*1.35+vec3(.08,.02,.12)*seam*.6)*shade;
}
