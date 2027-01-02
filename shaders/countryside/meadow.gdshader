shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D texture_noise : repeat_enable,filter_linear_mipmap_anisotropic;
// All four land sheets share one metre field, so parcel edges never affect the material.
uniform vec3 weather = vec3(0.); // spring growth, autumn colour, winter frost
uniform sampler2D routes : repeat_disable,filter_linear_mipmap;
uniform sampler2D loam : repeat_disable,filter_linear_mipmap;
uniform float night=0.;
varying vec3 face;
varying vec3 wp;
void vertex(){face=NORMAL;
 // The shadow copy sits inside the slope, so grazing sun cannot stripe it.
 if(IN_SHADOW_PASS)VERTEX-=NORMAL;
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float rand(vec2 p){
 vec3 a=fract(p.xyx*vec3(.1031,.1030,.0973));
 a+=dot(a,a.yzx+33.33);
 return fract((a.x+a.y)*a.z);
}
// On [76,163] this cubic stays within one 8-bit display step of exact sRGB.
vec3 rgb(vec3 col){vec3 x=col*(1./255.);return x*(x*(x*.305306011+.682171111)+.012522878);}
vec3 soil(float f){return rgb(mix(vec3(124.,107.,82.),vec3(148.,130.,106.),clamp(f,0.,1.)));}
vec3 grass(float f){return rgb(mix(vec3(76.,87.,56.),vec3(111.,119.,81.),clamp(f,0.,1.)));}
vec3 stone(float f){return rgb(mix(vec3(107.,103.,95.),vec3(163.,157.,144.),clamp(f,0.,1.)));}
// Project into a local rock face, not down the slope. Two perturbed planes
// meet along a fractured party line. Split the joints before adding fine grain.
vec3 parting(vec2 p){
	vec2 base=floor(p);
	vec2 f=fract(p);
	float a=8.;
	float b=8.;
	float tint=0.;
	for(int j=-1;j<=1;j++){
		for(int i=-1;i<=1;i++){
			vec2 k=vec2(float(i),float(j));
			vec2 cell=base+k;
			float phase=rand(cell);
			vec2 d=k-f+.17+.66*vec2(phase,rand(cell+vec2(127.,323.)));
			float d2=dot(d,d);
			if(d2<a){
				b=a;
				a=d2;
				tint=fract(phase*39.67);
			}else b=min(b,d2);
		}
	}
	return vec3(smoothstep(.002,.091,b-a),tint,clamp(.85-a,.0,1.));
}

#include "res://shaders/city/lanes.gdshaderinc"
void fragment(){
 vec2 p=vec2(-wp.z,-wp.x);
 vec2 ex=(wp.xz+vec2(1248.,1536.))/vec2(2688.,3072.);
 vec4 map=texture(routes,ex);
 vec4 field=texture(loam,ex);
 vec4 site=field;
 mat2 rot=mat2(vec2(.8,.6),vec2(-.6,.8));
 vec4 n=texture(texture_noise,p*.0072+vec2(.256,.432));
 vec4 m=texture(texture_noise,rot*p*.02081);
 vec4 u=texture(texture_noise,p*.0994);
 vec4 f=texture(texture_noise,rot*p*.217);
 float v=m.r*.381+u.g*.236+n.g*.28+u.b*.103;
 float dt=(n.b-.5)*.39+(u.g-.5)*.734+(u.b-.5)*.683+(m.a-.5)*.347;
 float spot=mix(u.g,u.r,.32);
 float edgeNoise = (m.r-.5)*1.93+(m.g-.5)*1.52+(u.g-.5)*1.11+f.r*.34-.17;
 vec3 brown=soil(.48+.4*dt+(v-.5)*1.68);
 vec3 green=grass(.51+(v-.5)*2.13+dt*.54+(n.r-.5)*.535);
 // Open meadow stays green. The cartway, work sites and understory own the dirt.
 float use_area=clamp(map.a*(.90+.22*dt)+field.a*.49,0.,1.);
 float high=clamp(.51+(n.g-.5)*1.91+(m.r-.5)*1.17+(m.b-.5)*.734,0.,1.);
 float swale=smoothstep(-.165,.401,(n.r-.522)*.842+(m.b-.51)*.833+(u.g-.5)*.52);
 green=mix(green,grass(high),.32)*(.859+high*.243+dt*.199);
 green*=mix(vec3(1.004,1.079,.984),vec3(.946,1.052,.968),swale);
 green*=vec3(1.,1.,1.)+weather.x*vec3(-.018,.098,-.016)+weather.y*vec3(.16,-.027,-.061);
 float dry=clamp(use_area*(1.03+(n.r-.5)*.27+dt*.31),0.,1.);
 vec3 al=mix(green,brown,dry);
 al*=1.-use_area*(.135+.087*dt);
 al*=.933+dt*.266+(n.g-.5)*.173+(u.a-.5)*.134;
 // Dusky needle beds, humus and a halo of new grass from one field, independent of the camera.
 float canopy=smoothstep(.064,.981,field.r+.14*dt);
 float litter=clamp(.417+.83*dt+.63*(n.r-.5)+.553*(m.r-.5)+.325*(u.r-.5),0.,1.);
 vec3 moss=mix(grass(.31+.93*dt)*vec3(.85,.955,.918),soil(.33+dt*.67)*vec3(.921,.812,.683),litter);
 float needles=smoothstep(.613,.855,.37*f.r+.28*f.a+.33*u.r);
 vec3 darken=mix(moss,soil(.169+.893*dt),needles*.622)*(.694+dt*.321+spot*.228);
 al=mix(al,darken,canopy*.93);
 al*=mix(1.,.83,canopy*canopy);
 // Footfall and gravel remain independent from the wagon track.
 float walk=smoothstep(.035,.881,site.a+edgeNoise*.26);
 walk*=smoothstep(0.,.125,site.a);
 vec3 dusted=soil(.71+(v-.5)*1.781+dt*.577)*(.81+walk*.194+dt*.331+.09*spot);
 al=mix(al,dusted,walk*.983);
 float rough=.949;
 float relief=.11*m.y+.058*f.x+.052*u.y;
 float lane=(map.g-.5)*28.;
 float axle=map.b;
 float edge=lane+edgeNoise*1.66+(n.a-.5)*2.34+(m.r-.5)*1.42;
 float verge=(1.-smoothstep(1.35,9.65,edge))*(.531+.18*dt);
 vec3 trodden=mix(green,soil(.643+.718*dt),.438+.158*swale)*(.887+.224*spot);
 al=mix(al,trodden,verge);
 float dirt=1.-smoothstep(-1.631,1.35,edge);
 float spine=(1.-smoothstep(-4.572,-2.971,lane+edgeNoise*.65))*smoothstep(.34,.773,m.g*.41+n.b*.39+u.b*.21);
 float living=clamp(1.+dt*.713+(u.g-.5)*.782+(f.b-.5)*.276,.443,1.232);
 float wet_rut=clamp(axle*1.122*living,0.,1.);
 vec3 dust=soil(.732+(m.g-.5)*1.18+.86*dt);
 dust*=.916+dt*.267+.137*smoothstep(-.22,.861,abs(lane))-.11*swale;
 dust=mix(dust,green*.944,spine*.867);
 float way=smoothstep(207.,290.,p.y);
 dust*=1.+way*night*.35;
 dust=mix(dust,soil(.303+dt*.616)*(.54+.36*spot),wet_rut*.691);
 al=mix(al,dust,max(dirt,wet_rut));
 relief+=.088*spine-.083*axle+.06*smoothstep(.17,.413,axle)-.063*wet_rut;
 rough-=.184*wet_rut;
 float gravel=smoothstep(-3.16,-.91,edge)*(1.-smoothstep(-.17,3.55,edge));
 float bank=(site.b-.5)*30.;
 float wet=1.-smoothstep(-.58,4.73,bank+edgeNoise*1.33);
 al=mix(al,mix(soil(.31),stone(.54),.64)*(.76+.34*u.r+dt*.41),wet);
 al*=.63+.37*smoothstep(-.35,1.52,bank);
 rough-=wet*.22;
 float smallsets=1.-smoothstep(.33,.471,max(abs(fract(p.x*2.073+u.a*.36)-.5),abs(fract(p.y*2.279+u.g*.27)-.5)));
 float tiny=smallsets*(1.-.765*field.a)*smoothstep(.65,.839,m.a*.377+u.g*.509+f.a*.222+walk*.08);
 float bands=smoothstep(.044,1.385,walk+gravel+.027+axle*.22+wet*.776+.639*use_area);
 al=mix(al,stone(.386+dt*.887)*(.81+.392*f.r),bands*tiny);
 relief+=bands*tiny*.113*(1.-.66*field.a);
 float spots=smoothstep(.69,.80,f.r*.35+m.a*.65+gravel*.06+wet*.051);
 al=mix(al,stone(.582+dt*.46)*(.81+u.r*.53),spots*.61);
 relief+=spots*.057;

 al=lay_lanes(al,wp.xz,p+.116*(m.bg-.5)+.128*(u.rg-.5)+.042*(f.ga-.5),edgeNoise,dt,v,m.b,max(fwidth(p.x),fwidth(p.y)));
 // Soften the moving front of the choke. The cartway remains continuous at night.
 float rift=-850.+68.*cos((wp.z-18.)*.011)+38.*sin(wp.z*.024)-wp.x;
 float ash=smoothstep(-67.,55.,rift+(n.g-.5)*61.+edgeNoise*4.+(u.r-.5)*15.);
 float crown=1.-smoothstep(-1156.,-1089.,wp.x);
 float wake=smoothstep(.34,.79,m.r*.65+n.a*.24+u.r*.18+edgeNoise*.087);
 vec3 cinder=mix(vec3(.076,.057,.061),vec3(.134,.124,.135),swale);
 cinder=mix(cinder,vec3(.139,.092,.142),wake*.78)*(.717+dt*.73+.432*f.b);
 float seam=smoothstep(.381,.532,abs(fract(p.y*.016+p.x*.017+v*2.1+.106*m.r+.038*dt)-.5));
 cinder*=.911+.105*n.g-.39*seam;
 cinder=mix(cinder,cinder*vec3(1.064,.674,1.383),seam*wake);
 cinder*=1.-.51*crown;
 al=mix(al,cinder,ash*(1.-dirt*.62)*(1.-.89*wet));
 relief-=seam*.065*ash;
 EMISSION=vec3(.023,.008,.041)*seam*wake*ash*(.13+night*.45);

 vec3 fn=normalize(face);
 float slope0=1.-max(0.,fn.y);
 float escarpment=smoothstep(.092,.432,slope0+dt*.10+max(wp.y,0.)*.00152);
 if(escarpment>.0){
    vec3 ax=pow(abs(fn),vec3(5.));
    ax/=max(.00001,ax.x+ax.y+ax.z);
    vec4 grain=texture(texture_noise,wp.zy*.063)*ax.x+
               texture(texture_noise,wp.xz*.063)*ax.y+
               texture(texture_noise,wp.xy*.063)*ax.z;
    vec2 proj=abs(fn.x)>abs(fn.z) ? wp.zy : wp.xy;
    if(fn.y>.764)proj=wp.xz;
    proj=vec2(proj.x*.172+proj.y*.033,proj.y*.227+proj.x*.058);
    vec3 facets=parting(proj+.187*(grain.rg-.5)+.073*(grain.ba-.5));
    float frost=smoothstep(68.,134.,wp.y+23.*(grain.g-.52));
    float mossy=smoothstep(.31,.83,grain.g*.52+n.b*.339+grain.a*.246)*fn.y;
    vec3 stone_face=stone(.367+.366*facets.y+.681*(grain.g-.476)+.487*(grain.a-.5))*vec3(.957,.98,1.012);
    stone_face*=.633+.233*facets.x+.206*facets.z+.382*(grain.b-.514);
    stone_face=mix(stone_face,green*.653,mossy*.436*(1.-frost));
    stone_face*=mix(vec3(1.),vec3(.753,.596,.777),ash*.792);
    al=mix(al,stone_face,escarpment);
    relief=mix(relief,.107*facets.y+.049*facets.x+.092*facets.z+.107*(grain.a-.5),escarpment);
 }
 // Powder accumulates on the upper ledges, not in vertical stripes.
 float glaze=smoothstep(85.,159.,wp.y+48.*dt+12.*(v-.51)-weather.z*14.);
 float dusting=smoothstep(.403,.912,fn.y+dt*.213);
 al=mix(al,vec3(.51,.545,.559)*(.918+.249*dt),dusting*glaze*(.718+.18*weather.z));
 al=mix(al,vec3(.311,.344,.328)*(.82+.227*dt+.31*high),weather.z*(1.-ash)*dusting*(1.-wet)*(.32-.15*dirt));
 al*=site.g;
 vec3 dp=dFdx(VERTEX),dq=dFdy(VERTEX);
 vec3 dx=cross(dq,NORMAL),dy=cross(NORMAL,dp);
 float det=dot(dp,dx);
 vec3 slope=sign(det)*(dFdx(relief)*dx+dFdy(relief)*dy);
 NORMAL=normalize(max(abs(det),.000001)*NORMAL-slope*.74);
 ALBEDO=al;
 SPECULAR=.21;
 ROUGHNESS=rough;
}
