shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
#include "res://shaders/village_surface_detail.gdshaderinc"

uniform vec4 lamp1;
uniform vec4 lamp2;
uniform float strength = .35;
uniform float scale_m = 1.;
// The light follows the existing town phase. Reconstruct the selected
// continuous stone coordinates across movable sections and hinged leaves.
instance uniform float evening = 0.;
instance uniform vec4 ward_anchor = vec4(0.);
uniform float bounce = 1.;
// Damage belongs to the individual baked material. Zero is the approved
// undamaged surface. This does not change geometry, depth or night lighting.
uniform float wear_stage = 0.;
varying vec3 base;
varying vec3 pos;
varying vec3 face;
void vertex(){
	pos=VERTEX;
	pos.x*=length(MODEL_MATRIX[0].xyz);
	pos+=ward_anchor.xyz;
	face=NORMAL;
	if (ward_anchor.w > .5) {
		// This gate faces world +X. Convert the current hinge basis back to
		// gate space without using world position, including while swinging.
		vec3 turn=mat3(MODEL_MATRIX)*VERTEX;
		vec3 n=mat3(MODEL_MATRIX)*NORMAL;
		pos=vec3(-turn.z,turn.y,turn.x)+ward_anchor.xyz;
		face=vec3(-n.z,n.y,n.x);
	}
	base=mix(COLOR.rgb/12.92,pow((COLOR.rgb+vec3(.055))/1.055,vec3(2.4)),step(vec3(.04045),COLOR.rgb));
}
float reflected(vec4 source,vec3 p,vec3 n) {
	vec3 d=source.xyz-p;
	float r=max(source.w,.01);
	float q=1.-smoothstep(.18*r,r,length(d*vec3(1.,.94,1.1)));
	float roll=clamp(dot(n,normalize(d+vec3(.0001))),0.,1.);
	return q*q*(.375+.625*roll)*step(.01,source.w);
}

void fragment(){
	int id=int(UV2.x+.5);
	vec3 pigment=base;
	vec3 emit=vec3(0.);
	vec3 n=normalize(face);
	vec3 m=abs(n);
	vec2 p=m.y>max(m.x,m.z)?pos.xz:(m.x>m.z?pos.zy:pos.xy);
	float px=clamp(max(length(dFdx(pos)),length(dFdy(pos))),.008,.8);
	float near_view=1.-smoothstep(.08,.24,px);
	float cloud=village_noise(p*.51+UV2.y*.38);
	float broad=village_noise(p*vec2(.178,.213)-vec2(.13*cloud,.21*cloud));
	float edge=0.;
	float light=.102;
	float rough=.903;
	float spec=.284;
	float metal=0.;
	float height=0.;
	float sc=scale_m;
	float tone=UV2.y-.5;
	float footer=1.-smoothstep(.11,1.23*sc,pos.y+.24*(cloud-.5));
	if(id==0 || id==9 || id==12){
		bool floor_plane=id==12;
		vec2 d=id==9?vec2(.97,.503):(floor_plane?vec2(1.43,.902):vec2(2.7,1.36));
		d*=sc;
		vec2 v=floor_plane?pos.xz/d:vec2(UV.x/d.x,pos.y/d.y);
		v.x+=floor(mod(v.y,2.))*.491+floor(v.y)*.027+village_hash(vec2(floor(v.y),.3))*.14;
		vec2 cell=floor(v);
		vec2 t=fract(v);
		vec2 q=min(t,1.-t);
		float chip=.045*(cloud-.5);
		float dist=min(min(q.x*1.78,q.y),q.x*1.37+q.y*.85-.042)+chip;
		float a=clamp(px*.39/d.y,.008,.22);
		float joint=1.-smoothstep(.011-a,.04+a,dist);
		float brow=smoothstep(.902-a,.976+a,t.y)*(1.-joint);
		float under=1.-smoothstep(.011-a,.153+a,t.y);
		float color=village_hash(cell+vec2(1.75,3.05));
		pigment*=.948+.164*color+.151*(cloud-.5)+.178*(broad-.5);
		pigment*=mix(vec3(.978,.986,1.042),vec3(1.031,1.016,.965),color);
		pigment*=1.-.37*joint-.147*under+.25*brow;
		pigment*=1.-.29*footer*(floor_plane?.14:1.);
		float lime=(1.-smoothstep(.16,3.65,pos.y-1.1*(broad-.4)))*smoothstep(.37,.79,broad);
		if(!floor_plane)pigment*=mix(vec3(1.),vec3(.721,.837,.66),lime);
		height=sc*(.038*(1.-joint)+.046*smoothstep(.032,.124,dist)+.007*cloud)*(.35+.65*near_view);
		rough=.885+.068*color;
		edge=brow*.026;
		if (wear_stage > .0 && !floor_plane) {
			// Lighter chips on broken edges, darker joints and a few impact fans.
			// These stay on the surface at every angle, including silhouette edges.
			float grain = village_noise(p * 2.11 + vec2(.27, .68));
			float heavy = smoothstep(.46,.9,wear_stage);
			float crumbled = smoothstep(1.,1.3,wear_stage);
			vec2 mark_a=vec2(-15.4,14.6);
			vec2 mark_b=vec2(12.8,8.0);
			vec2 xy=vec2(pos.x,pos.y);
			if(pos.z<-.1) {
				mark_a=vec2(-18.72,9.2);
				mark_b=vec2(20.56,15.9);
			}
			if(crumbled>.5) {
				mark_a=vec2(-18.46,4.67);
				mark_b=vec2(15.07,5.29);
			}
			vec2 d1=xy-mark_a;
			vec2 d2=xy-mark_b;
			vec2 impact=(dot(d1,d1)<dot(d2,d2))?d1:d2;
			impact*=vec2(1.,.859);
			float rad=length(impact);
			float radius=2.46+1.98*heavy;
			float smoke=1.-smoothstep(.1*radius,1.56*radius,rad+1.03*(cloud-.51)+.61*(grain-.4));
			float chip_ring=1.-smoothstep(.086,.38+.4*px,abs(rad-.294*radius+.22*(grain-.5)+.47*(cloud-.5)));
			float core=1.-smoothstep(.13*radius,.35*radius,rad+.37*(cloud-.32)+.292*(grain-.56));
			float step1=abs(impact.x-.492*impact.y+.41*(grain-.53)+.86*(cloud-.48));
			float step2=abs(impact.y+.358*impact.x+.357*(grain-.5)+.963*(cloud-.48));
			float fracture=(1.-smoothstep(.011,.129+.68*px,min(step1,step2)))*smoke;
			float dry=smoothstep(.19,.85,1.-broad+.58*(grain-.5));
			float top=smoothstep(18.,26.,pos.y);
			float score=clamp(.19*heavy*dry+.194*top*heavy+.33*smoke+.25*chip_ring+.21*joint*smoke+.73*core+.51*fracture,0.,.827);
			float dust=chip_ring*grain*(1.-core)*(1.-joint);
			pigment=mix(pigment,pigment*vec3(.18,.162,.155),score);
			pigment+=vec3(.194,.142,.099)*dust;
			pigment*=vec3(1.,1.-.055*dry,1.-.12*dry);
			height+=near_view*(.054*dust-.107*core-.046*fracture);
		}
	} else if(id==1 || id==2 || id==16){
		// Capstones, broad lime walls and roof thickness. Keep long calm planes.
		pigment*=1.+.143*(cloud-.5)+.074*(broad-.5)+.134*tone-.231*footer;
		rough=id==16?.84:.94;
		light=id==2?.09:.109;
		if (wear_stage>0.) {
			float chips=smoothstep(.34,.84,cloud+.55*(broad-.5));
			pigment*=1.-(.32+.22*wear_stage)*chips*(.36+.64*wear_stage);
			pigment*=mix(vec3(1.),vec3(1.,.926,.871),chips);
		}
		height=.016*cloud;
	} else if(id==3 || id==4 || id==17){
		bool vertical=id==4;
		vec2 grain=vertical?vec2(p.x,pos.y):UV;
		float s=grain.x;
		float cross_d=grain.y;
		if(id==3){s=UV.y;cross_d=UV.x;}
		float wa=village_noise(vec2(s*7.8+.37*cloud,cross_d*.58));
		float fiber=village_noise(vec2(s*17.+wa*.78,cross_d*.95));
		float space=id==17?.33:(id==4?.49*sc:0.);
		float coord=(id==17?pos.y:grain.x)/max(.01,space);
		float aa=clamp(px*.47/max(space,.01),.021,.42);
		float ridge=space<.001?0.:smoothstep(.437-aa,.481+aa,abs(fract(coord)-.5));
		pigment*=.895+.19*cloud+.166*tone+.29*(wa-.5)+.188*(fiber-.5)*near_view;
		pigment*=1.-.307*ridge-.22*footer;
		rough=.814+.10*wa;
		spec=.251;
		height=.019*wa-.021*ridge;
	} else if(id==5){
		// Underside shadows and broad tile courses carry at town scale.
		vec2 v=UV/vec2(.77,.685)/sc;
		v.x+=mod(floor(v.y),2.)*.5;
		float seed=village_hash(floor(v)+UV2.y);
		vec2 t=fract(v);
		float a=clamp(px*.42/(.685*sc),.016,.35);
		float between=1.-smoothstep(.00-a,.039+a,min(t.x,1.-t.x));
		float lip=1.-smoothstep(.021-a,.183+a,t.y+.037*(cloud-.5));
		float seam=smoothstep(.704-a,.965+a,t.y);
		float row=village_hash(vec2(floor(v.y),17.));
		pigment*=.898+.169*seed+.096*row+.146*(cloud-.5)+.203*(broad-.5);
		pigment*=1.+.26*lip-.31*seam-.237*between;
		pigment*=mix(vec3(.966,.991,1.056),vec3(1.074,1.03,.97),seed);
		rough=.807+.051*cloud-.079*lip;
		light=.109;
		spec=.249;
		height=.048*sc*(1.-t.y)-.012*between;
		edge=.011*lip;
	} else if(id==6 || id==11 || id==13){
		bool bronze=id==11;
		metal=bronze?.491:.647;
		rough=(bronze?.451:.37)+.101*cloud;
		spec=.57;
		pigment*=1.+.15*tone+.17*(cloud-.5);
		float rim=pow(max(0.,1.-abs(dot(NORMAL,VIEW))),3.);
		emit+=(bronze?vec3(.079,.054,.028):vec3(.033,.043,.064))*(.32+.83*rim+1.32*max(n.y,0.));
		if(id==13){metal=.26;rough=.294;emit+=vec3(.012,.033,.051);}
	} else if(id==7 || id==10 || id==14){
		float pwr=id==7?.58+1.11*evening:(id==14?1.22+.24*evening:.132+1.05*evening);
		emit+=base*pwr*(.93+.116*cloud);
		spec=.175;
		rough=.54;
	} else if(id==8){
		pigment*=.96+.13*cloud;
		rough=.965;
		spec=.193;
	} else {
		pigment*=.407;
		rough=1.;
		light=.052;
	}
	float f=reflected(lamp1,pos,n)+reflected(lamp2,pos,n);
	float porosity=clamp(dot(pigment,vec3(1.24,2.09,.731)),.13,.98);
	if(id!=7 && id!=10 && id!=14 && id!=15) {
		emit+=vec3(1.,.345,.067)*f*(.37+.63*porosity)*strength*(.71+evening*.47);
	}
	ALBEDO=pigment;
	METALLIC=metal;
	SPECULAR=spec;
	ROUGHNESS=rough;
	EMISSION=emit+pigment*light*bounce+vec3(.94,.925,.92)*edge*(1.-evening*.48);
	NORMAL=village_relief_normal(VERTEX,NORMAL,height);
}
