shader_type spatial;
render_mode specular_schlick_ggx, diffuse_burley;

uniform float night : hint_range(0.0, 1.0) = 0.0;
// 야외 장면은 주점의 벽·창 위치에 맞춘 음영과 창빛을 쓰지 않는다.
uniform bool open_air = false;

// 소품 전체가 같은 재질을 쓴다. COLOR의 RGB는 밑색, A는 미리 계산한 차폐율의 역수다.
// UV는 무늬를 넣을 면의 좌표, UV2는 재료 종류와 색상별 무늬 오프셋이다.
varying vec3 room_point;
varying float shelter;
varying vec3 grain;
varying vec3 dye;

float hash(vec2 q) {
	vec3 a = fract(q.xyx * vec3(0.1307, 0.1137, 0.1217));
	a += dot(a, a.zxy + 19.19);
	return fract((a.x + a.y)*a.z);
}

float paint(vec2 p) {
	vec2 j = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(j),hash(j+vec2(1.0,0.0)),f.x),
		mix(hash(j+vec2(0.0,1.0)),hash(j+1.0),f.x),f.y);
}

// 창의 아치와 격자를 방 좌표로 투영한다. 바닥 쪽으로 갈수록 그림자가 퍼진다.
vec3 window_light(vec3 p, vec3 normal) {
	float span = 5.53 - p.x;
	vec2 uv = vec2(p.z - .34 * span - .11, p.y + .586 * span - 1.04);
	float edge = length(vec2(uv.x, max(uv.y - 1.42, 0.0)));
	float softness = .048 + .027 * span;
	float sun = (1.0 - smoothstep(.855 - softness, .926 + softness, edge));
	sun *= smoothstep(-softness, softness, uv.y) * smoothstep(.05, .42, span);
	sun *= 1.0 - smoothstep(3.19, 5.36, span);
	float mullion = min(abs(uv.x), abs(abs(uv.x) - .51));
	float rail = min(abs(uv.y - .644), abs(uv.y - 1.418));
	float lattice = .33 + .67 * smoothstep(.0, .022 + softness, min(mullion,rail));
	float incidence = max(dot(normal, normalize(vec3(1.,.586,-.34))), 0.0);
	vec3 moon = vec3(.11, .36, .71);
	vec3 daylight = vec3(.69, 1., 1.39);
	return mix(daylight, moon, night) * (sun * lattice * incidence);
}

void vertex() {
	room_point = VERTEX;
	shelter = COLOR.a;
	grain = vec3(UV,UV2.y);
	dye = pow(COLOR.rgb,vec3(2.2));
}

void fragment() {
	float style = round(UV2.x);
	vec2 q = grain.xy + vec2(grain.z*8.8,grain.z*36.0);
	vec3 base = dye;
	float spec = 0.18;
	float rough = 0.86;
	float metal = 0.0;
	float soft = paint(q*vec2(2.0,4.0));
	float grit = paint(q*vec2(32.0,30.0));
	vec3 glow = vec3(0.0);
	// 가로결과 세로결이 만나는 이음새, 부드럽게 닳은 모서리.
	if (style == 1.0 || style == 2.0 || style == 11.0) {
		q.y += (soft-.5)*.039 + .019*sin(q.x*1.5+q.y*4.);
		float longgrain = paint(q*vec2(2.7,48.0));
		float ring = sin(q.y*106.0 + 3.6*longgrain+soft);
		float stain = smoothstep(.56,.85,longgrain);
		float line = smoothstep(.73,1.,ring) * smoothstep(.31,.65,soft);
		float fleck = smoothstep(.73,.98,grit) * smoothstep(.48,.7,soft);
		float slope = (style==11.0 ? 0.6 : 1.);
		base = mix(base,vec3(dot(base,vec3(.28,.59,.13))),.11);
		base *= 1.+slope*((soft-.5)*.24+(longgrain-.5)*.26-.11*line-.155*stain+.08*fleck);
		base += dye*vec3(.103,.078,.043)*smoothstep(.82,.94,-ring)*soft;
		spec = .23;
		rough = .74;
	} else if (style == 3.) {
		float patches = paint(q*8.7);
		base *= .775+.29*soft+.12*patches+.097*grit;
		base *= 1.-.18*smoothstep(.83,.95,grit);
	} else if (style == 4. || style == 5.) {
		metal = .28;
		rough = style==4. ? .37 : .55;
		spec = .6;
		base *= .87+.17*grit+.10*soft;
		glow = dye * (style==4. ? .11 : .038);
	} else if (style==6.) {
		base *= .87 + .17*soft + .105*grit;
	} else if (style==7. || style==8.) {
		glow = dye * (style==7. ? 3.6 : 1.48);
		base *= .45;
	} else if (style==9.) {
		glow = dye * .16;
		spec = .84;
		rough = .27;
	} else if (style==10. || style==14.) {
		base *= .84+.13*soft+.154*grit;
		glow = base * (style==14. ? .05 : .025);
	} else if (style==12.) {
		float ember = .63 + .2*sin(TIME*4.+q.x*5.+q.y*6.)+.13*sin(TIME*7.-q.y*19.);
		glow = dye * 3.4 * ember;
	} else if (style==13.) {
		base *= .72+.24*soft+.23*grit;
		spec=.1;
	} else if (style==15.) {
		base*=.40+.4*soft+.27*grit;
	}
	// 스테인드글라스 너머의 첨탑과 창에 비치는 하늘.
	if (style >= 16. && style <= 18.) {
		float elevation = smoothstep(1.6,3.21,room_point.y);
		vec3 color_day = mix(vec3(1.32,1.46,1.33),vec3(.133,.542,.87),elevation);
		vec3 color_night = mix(vec3(.049,.151,.431),vec3(.013,.026,.097),elevation);
		if (style == 18.) {
			glow = mix(color_day,color_night,night) * (1.14 + .18 * soft);
		} else if (style == 16.) {
			glow = dye * mix(vec3(.99,1.36,1.56),vec3(.21,.28,.62),night);
		} else {
			glow = dye * mix(1.6,2.5,night);
			if (open_air && night < .5) {
				glow = vec3(.10,.17,.23) + dye * .10;   // 낮의 창은 하늘을 비춘다
			}
		}
		base *= .028;
		rough = .97;
		spec = .01;
	}
	float r=length((room_point.xz-vec2(-.05,.1))*vec2(.113,.147));
	float fade=1.0-.42*smoothstep(.48,1.24,r);
	float bottom=smoothstep(.02, .75, room_point.y);
	float crease=clamp(min(room_point.z+4.28,min(5.94-room_point.x,room_point.x+6.83)),0.,1.);
	float ao=1.0-.53*(1.-bottom)*(1.-crease);
	float u = smoothstep(-0.65,1.5,room_point.y);
	float darkness = mix(.985, .564+u*.26,night);
	float backdrop = .67+.33*smoothstep(-4.12,-2.9,room_point.z);
	vec3 occlusion = mix(vec3(.395,.34,.406),vec3(1.108,1.11,1.096),smoothstep(.03,1.02,shelter));
	if (style == 10. || style == 14.) {
		occlusion = mix(vec3(1.), occlusion, .22);
	}
	if (open_air) {
		fade = 1.0;
		ao = 1.0;
		backdrop = 1.0;
		darkness = mix(1.0, 0.8, night);
	}
	ALBEDO = base*fade*ao*darkness*backdrop*occlusion;
	if (!open_air && room_point.x > .16 && room_point.x < 5.53 && room_point.z > -.98 && room_point.z < 3.62) {
		vec3 direction = mat3(INV_VIEW_MATRIX) * NORMAL;
		vec3 shaft = window_light(room_point, direction);
		glow += (ALBEDO * .84 + vec3(.048,.043,.037)) * shaft * .86;
	}
	EMISSION = glow;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
}
