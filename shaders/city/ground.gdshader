shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D texture_noise : repeat_enable,filter_linear_mipmap_anisotropic;
uniform sampler2D tracks : repeat_disable,filter_linear_mipmap;
uniform sampler2D estate : repeat_disable,filter_linear_mipmap;
uniform float night=0.;
varying vec3 wp;
void vertex(){wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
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
float sq(float v){return v*v;}
#include "res://shaders/city/lanes.gdshaderinc"
void fragment(){
 vec2 p=vec2(-wp.z,-wp.x);
 vec2 region=(p+vec2(256.,352.))/vec2(512.,704.);
 float fw=max(fwidth(p.x),fwidth(p.y));
 vec4 map=texture(tracks,region);
 vec4 site=texture(estate,region);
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
 float scuffed=map.a*(.82+.31*dt)+.23*smoothstep(.545,.88,n.g*.68+u.r*.32);
 float town=smoothstep(.33,.64,map.a);
 float high=clamp(.51+(n.g-.5)*1.91+(m.r-.5)*1.17+(m.b-.5)*.734,0.,1.);
 float swale=smoothstep(-.165,.401,(n.r-.522)*.842+(m.b-.51)*.833+(u.g-.5)*.52);
 green=mix(green,grass(high),.357)*(.811+high*.318+dt*.214);
 float dry=clamp(.074+scuffed*1.06+town*.253+(n.r-.5)*.522+dt*.264+swale*.237,0.,1.);
 vec3 al=mix(green,mix(brown,stone(.312+dt*.782),.248*town),dry);
 al*=1.-town*(.25+.111*dt);
 al*=.933+dt*.266+(n.g-.5)*.173+(u.a-.5)*.134;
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
 float wet_rut=clamp(axle*1.166*(1.117+.399*dt),0.,1.);
 vec3 dust=soil(.732+(m.g-.5)*1.18+.86*dt);
 dust*=.916+dt*.267+.137*smoothstep(-.22,.861,abs(lane))-.11*swale;
 dust=mix(dust,green*.944,spine*.867);
 dust=mix(dust,soil(.303+dt*.616)*(.54+.36*spot),wet_rut*.843);
 al=mix(al,dust,max(dirt,wet_rut));
 relief+=.088*spine-.083*axle+.06*smoothstep(.17,.413,axle)-.063*wet_rut;
 rough-=.184*wet_rut;
 float gravel=smoothstep(-3.16,-.91,edge)*(1.-smoothstep(-.17,3.55,edge));
 float bank=(site.b-.5)*30.;
 float wet=1.-smoothstep(-.58,4.73,bank+edgeNoise*1.33);
 al=mix(al,mix(soil(.31),stone(.54),.64)*(.76+.34*u.r+dt*.41),wet);
 al*=.63+.37*smoothstep(-.35,1.52,bank);
 rough-=wet*.22;
 float cob=(map.r-.5)*14.;
 vec2 wander=.116*(m.bg-.5)+.128*(u.rg-.5)+.042*(f.ga-.5);
 vec2 centre=p-vec2(-40.,16.);
 float plaza=1.-smoothstep(14.6,15.,length(centre));
 float rim=abs(length(centre)-9.33);
 float rim2=abs(length(centre)-13.24);
 vec2 polar=vec2(0.);
 if(plaza>.0)polar=vec2(atan(centre.y,centre.x+.00001)*66./(2.*3.141593),length(centre)*1.89);
 vec2 q=p+wander;
 vec3 pattern=vec3(1.,rand(floor(q*vec2(1.34,1.98))),0.);
 if(cob<2.71)pattern=sets(q,m.b,fw);
 if(plaza>0.)pattern=mix(pattern,sets(polar/vec2(1.34,1.98)+wander,m.b,fw),plaza);
 vec3 pavement=stone(.492+pattern.y*.315+(u.r-.5)*.42+dt*.25)*pattern.x;
 pavement*=.96+dt*.23;
 vec3 paving=mix(pavement,soil(.72),clamp(.137+(n.b-.5)*.26+scuffed*.171,0.,.65));
 float narrow=min(rim,rim2);
 float lip=max(1.-smoothstep(.281,.371,abs(cob+.54)),1.-smoothstep(.19,.29,narrow));
 float gutter=1.-smoothstep(.096,.191,abs(cob+1.145));
 float kerbline=1.-smoothstep(.046,.112,abs(cob+.902));
 float apron=1.-smoothstep(3.96,9.136,abs(p.y-56.));
 float ending=apron*smoothstep(56.,66.,abs(p.x));
 float threshold=1.-smoothstep(1.73,5.2,abs(p.y-(-30.)));
 ending=max(ending,threshold*smoothstep(63.,70.,p.x));
 float encroach=clamp(ending+smoothstep(.64,.92,site.a)*.363,0.,1.);
 lip*=1.-encroach;
 gutter*=1.-encroach;
 kerbline*=1.-encroach;
 paving*=1.019+(.211*m.g-.106);
 float lines=1.-smoothstep(.022,.084,abs(fract((p.x+p.y)*.769+u.g*.092)-.5));
 float joint=lines*lip;
 paving=mix(paving,stone(.68)*(.618+.335*pattern.x+.19*(m.r-.5)),lip);
 paving*=1.-joint*.431-kerbline*.298-gutter*.246;
 if(narrow<.57)paving*=.78+.22*lip;
 float flagstones=1.-smoothstep(-.211,.264,cob+edgeNoise*.247);
 float seam=1.-smoothstep(-.38,1.99,abs(cob+edgeNoise*.438));
 float wear=clamp(encroach*1.19*smoothstep(-6.31,.157,cob+edgeNoise*3.46)+walk*seam*.174+.075*seam,0.,1.);
 flagstones*=1.-wear;
 al=mix(al,brown*.714,seam*(1.-encroach)*.64);
 al=mix(al,paving,flagstones);
 relief=mix(relief,.102*pattern.x+.137*lip+.044*u.b-.093*gutter-.06*kerbline-.086*joint,flagstones);
 float smallsets=1.-smoothstep(.33,.471,max(abs(fract(p.x*2.073+u.a*.36)-.5),abs(fract(p.y*2.279+u.g*.27)-.5)));
 float tiny=smallsets*smoothstep(.65,.865,pattern.y*.377+u.g*.509+f.a*.222+walk*.08);
 float bands=smoothstep(.044,1.385,walk+seam+gravel+.136+axle*.22+wet*.776+.639*town);
 al=mix(al,stone(.386+dt*.887)*(.81+.392*f.r),bands*tiny*(1.-flagstones));
 relief+=bands*tiny*(1.-flagstones)*.113;
 float spots=smoothstep(.69,.80,f.r*.35+m.a*.65+gravel*.06+wet*.051);
 al=mix(al,stone(.582+dt*.46)*(.81+u.r*.53),spots*.77);
 relief+=spots*.057;
 al=lay_lanes(al,wp.xz,q,edgeNoise,dt,v,m.b,fw);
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