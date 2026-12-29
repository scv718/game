shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://shaders/village_surface_detail.gdshaderinc"

uniform vec3 baked_clay : source_color = vec3(.665,.288,.177);
uniform vec3 blue_slate : source_color = vec3(.253,.329,.435);
uniform vec3 copper_roof : source_color = vec3(.111,.392,.374);
varying vec3 craft_pos;
varying vec3 craft_normal;
varying vec3 paint;

void vertex() {
	craft_pos=VERTEX;
	craft_normal=NORMAL;
	// The base surface has vertex_color_use_as_albedo and vertex_color_is_srgb.
	paint=mix(COLOR.rgb/12.92,pow((COLOR.rgb+vec3(.055))/1.055,vec3(2.4)),
			step(vec3(.04045),COLOR.rgb));
}

vec2 planar(vec3 local,vec3 n) {
	vec3 a=abs(n);
	if(a.y>max(a.x,a.z)) return local.xz;
	return a.x>a.z?local.zy:local.xy;
}

void fragment() {
	int zone=int(round(UV2.x));
	int model=int(round(UV2.y));
	vec3 p=craft_pos;
	vec2 plane=planar(p,craft_normal);
	float pixel=clamp(max(length(dFdx(p)),length(dFdy(p))),.005,.6);
	float detail=1.-smoothstep(.058,.34,pixel);
	float grain=village_noise(plane*2.45);
	float cloud=village_noise(plane*.78+vec2(13.,4.));
	vec2 flanks=min(UV,vec2(1.)-UV);
	float inset=min(flanks.x,flanks.y);
	float feather=clamp(.42*length(fwidth(UV)),.012,.28);
	float rim=1.-smoothstep(.003-feather,.068+feather,inset);
	float y=p.y;
	float skirt=1.-smoothstep(.02,1.34,y+(cloud-.5)*.51);
	vec3 col=paint;
	float h=0.;
	float rough=1.;
	float metal=0.;
	float spec=.36;
	if(zone==1 || zone==11) {
		bool fired=zone==11;
		// Cut stone or baked flue bricks. Keep light and dark courses in one hue family.
		vec2 uv=plane/(fired?vec2(.80,.399):vec2(1.29,.629));
		vec3 rock=village_course(uv,.042,.008);
		float lum=dot(paint,vec3(.22,.66,.12));
		vec3 stone=mix(vec3(.143,.136,.14),vec3(.468,.351,.248),clamp(lum*1.48,0.,1.));
		vec3 brick=mix(vec3(.128,.053,.047),vec3(.374,.145,.069),clamp(lum*2.95,0.,1.));
		col=mix(paint,fired?brick:stone,fired?.59:.53);
		col*=.88+.19*rock.x+.096*(cloud-.3);
		col*=mix(.95,mix(.61,1.,rock.z)*(.878+.139*rock.y),detail);
		col*=vec3(1.)-vec3(.28,.213,.17)*skirt;
		h=(rock.y*.031+.007*grain)*detail;
		rough=fired?.918:.893+.065*rock.x;
	} else if(zone==2) {
		float line=village_noise(vec2(plane.x*6.7+.53*cloud,plane.y*.86));
		float fiber=village_noise(vec2(plane.x*23.+line,plane.y*1.5));
		float pigment=mix(line,fiber,.34*detail);
		col=mix(paint,vec3(.174,.074,.042),.097);
		col*=.893+.235*pigment+.075*(cloud-.5);
		col*=1.+.13*rim*detail-.21*skirt;
		h=(.012*pigment-.009*rim)*detail;
		rough=.714+.104*(1.-line);
	} else if(zone==3 || zone==4) {
		bool gold=zone==3;
		vec3 polish=gold?vec3(.545,.263,.072):vec3(.125,.155,.189);
		col=mix(paint,polish,gold?.30:.245);
		col*=.89+.18*grain+rim*.31*detail;
		rough=(gold?.355:.417)+.054*(cloud-.46);
		metal=gold?.49:.55;
		spec=.57;
		h=-rim*.012*detail;
	} else if(zone==5) {
		vec3 plaster=vec3(.694,.502,.315);
		float below=1.-smoothstep(.1,.81,abs(y-4.05));
		col=mix(paint,plaster,.449)*(.93+.12*cloud+.036*grain);
		col*=1.-.119*below-.16*skirt;
		h=.014*grain*detail;
		rough=.952;
	} else if(zone==6) {
		float gap=1.-smoothstep(.022-feather,.024+feather,inset);
		col=mix(paint,vec3(.278,.223,.192),.33);
		col*=.926+.129*cloud+.082*rim*detail-.231*gap*detail;
		h=(grain*.009-rim*.018)*detail;
		rough=.918;
	} else if (zone==7 || zone==8 || zone==9) {
		// The original model has individual shingle faces. Follow each face's
		// true lower edge even on the little dormers and folded eaves.
		vec3 pigment=zone==7?baked_clay:(zone==8?blue_slate:copper_roof);
		float luma=dot(paint,vec3(.255,.62,.125));
		float mean=zone==7?.154:(zone==8?.064:.103);
		float shade=clamp(.77+.238*luma/mean,.756,1.284);
		col=mix(pigment*shade,paint,zone==7?.268:.202);
		float joint=1.-smoothstep(.013-feather,.023+feather,inset);
		float lip=1.-smoothstep(.005+feather*.5,.15+feather,UV.y);
		float eaves=1.-smoothstep(.55,.995,UV.y);
		float height=model==1?4.69:(model==8?2.92:7.12);
		float patina=1.-smoothstep(.0,2.03,y-height+.59*(cloud-.5));
		col*=.913+.104*cloud+.053*grain+.095*eaves;
		col*=1.-.102*patina;
		col*=1.+detail*(.255*lip-.358*joint-.109*smoothstep(.79,.996,UV.y));
		h=(.012*grain-.022*joint+.031*eaves)*detail;
		rough=zone==7?.795:(zone==8?.737:.647);
		metal=zone==9?.145:.0;
	} else if(zone==10) {
		// Packed sand, the original measured target marks remain in the mesh.
		vec2 court=plane;
		float marks=sin(court.x*.95+cloud*.86)*.5+.5;
		col=mix(paint,vec3(.345,.211,.121),.36);
		col*=.835+.154*cloud+.081*grain+.052*marks;
		h=.015*grain*detail;
		rough=.978;
	}
	// A low, albedo-dependent bounce keeps paint readable in deep afternoon shade.
	ALBEDO=col*(zone==0?1.:1.061);
	EMISSION=col*(zone==0?.184:(zone==3||zone==4?.119:.090));
	SPECULAR=spec;
	METALLIC=metal;
	ROUGHNESS=rough;
	NORMAL=village_relief_normal(VERTEX,NORMAL,h);
}
