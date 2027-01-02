shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D texture_noise : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float night=0.0;
// Editable after import, in linear light. No change to vertex noise or weathering.
uniform vec3 slate_colour=vec3(1.);
uniform vec3 lichen_colour=vec3(1.);
uniform vec3 shake_colour=vec3(1.);
uniform vec3 tile_colour=vec3(1.);
uniform vec3 straw_colour=vec3(1.);
// Farm crops only: 0 off, otherwise ripeness. Unripe fruit stays leaf green.
instance uniform float crop=0.;
instance uniform vec3 roofing=vec3(1.);
instance uniform vec3 masonry=vec3(1.);
instance uniform vec3 limewash=vec3(1.);
varying vec3 wp;
varying vec3 wn;
varying vec3 pigment;
varying float kind;
varying float oc;
void vertex(){
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
 int mid=int(floor(UV2.x+.05));
 // Same for rocks: the shadow copy is slightly smaller.
 if(IN_SHADOW_PASS && mid==13)VERTEX-=NORMAL*.4;
 if(mid==11 || mid==20){
   float t=TIME;
   // The UV0 bias stores the distance from the lashing or crossbar.
   float root=clamp(UV.x,0.,1.);
   if(mid==11){
     float pulse=wp.x*.54+wp.z*1.47+wp.y*.29-t*3.97;
     float free_edge=root*root*(2.-root);
     VERTEX.x+=(sin(pulse)*.274+.085*sin(pulse*2.3+2.134))*free_edge;
     VERTEX.y+=.122*free_edge*sin(pulse*.97+.623);
     VERTEX.z-=.097*free_edge*sin(pulse+1.15);
   }else{
     float phase=wp.x*3.3+wp.z*2.1+wp.y*.6;
     float flutter=sin(phase-t*8.32)+.48*sin(t*16.3+wp.y*4.93+phase);
     VERTEX.x+=flutter*.065;
     VERTEX.y+=.137*flutter;
     VERTEX.z-=.078*sin(phase*.88+t*6.2);
   }
   wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 }
 vec3 stain=vec3(1.);
 if(mid==4||mid==15)stain=slate_colour*roofing;
 else if(mid>=37&&mid<=42)stain=(mid<39?lichen_colour:(mid<41?shake_colour:straw_colour))*roofing;
 else if(mid==44||mid==45)stain=tile_colour*roofing;
 else if(mid==46)stain=masonry;
 else if(mid==0||mid==1||mid==22)stain=masonry;
 else if(mid==3)stain=limewash;
 if((mid==4||mid==15||(mid>=37&&mid<=42)||mid==44||mid==45)&&INSTANCE_CUSTOM.a>.53){
   stain*=INSTANCE_CUSTOM.rgb;
 }
 pigment=COLOR.rgb*stain;
 if(crop>0. && (mid==17 || mid==31)){
   vec3 ripe=mid==31?vec3(.36,.25,.095):mix(vec3(dot(pigment,vec3(.3,.59,.11))),pigment,.62)*.85;
   pigment=mix(vec3(.12,.145,.06),ripe,crop);
 }
 kind=UV2.x;
 oc=UV2.y;
}
float salt(vec2 p){
 vec3 a=fract(p.xyx*vec3(0.1031,0.1030,0.0973));
 a+=dot(a,a.yzx+33.33);
 return fract((a.x+a.y)*a.z);
}
vec3 course(vec2 uv, float tex, float breakup,float qual) {
 vec2 q=uv+vec2(tex-.5,breakup-.5)*.153;
 float row=floor(q.y);
 float rnd=salt(vec2(row,13.));
 q.x=(q.x+1.18*mod(row,2.)+1.2*rnd)/(1.95+rnd*.73);
 vec2 ind=floor(q);
 float v=salt(ind);
 vec2 edge=min(fract(q),1.-fract(q))*vec2(2.26,1.);
 float d=min(edge.x,edge.y);
 d=min(d,.73*(edge.x+edge.y)-.025);
 float blend=1.-smoothstep(.002,.043+qual*.63,d);
 float shadow=.53+.10*breakup;
 float height=smoothstep(.026,.144+qual*.29,d);
 float highlight=(1.-smoothstep(.008,.129+qual*.41,1.-fract(q.y)))*.13;
 float fade=smoothstep(.26,.77,qual);
 float value=mix((.78+v*.39+highlight)*(1.-shadow*blend),.91,fade);
 return vec3(value,mix(height,1.,fade),v);
}
void fragment(){
 int k=int(floor(kind+.05));
 vec2 coords=UV;
 float fw=clamp(max(fwidth(coords).x,fwidth(coords).y),.012,1.);
 vec2 q=vec2(-wp.z+.29*wp.y,-wp.x+.71*wp.y);
 vec4 tex=texture(texture_noise,q*.0417);
 vec4 fine=texture(texture_noise,q*.154);
 vec4 grime=texture(texture_noise,q*.013);
 vec3 base=pigment;
 vec3 al=base;
 float rough=.853;
 float bump=.0;
 float metal=0.;
 float dirt=0.;
 vec3 e=vec3(0.);
 float a=max(.002,oc);
 float wear=(tex.r-.5)*.38+(fine.g-.5)*.225+(grime.r-.5)*.22+(fine.b-.5)*.15;
 float tilt=clamp(wn.y,0.,1.);
 if(k==0||k==1||k==3||k==13||k==14||k==22||k==27||k==46){
   al*=1.+wear*1.23;
   al*=mix(vec3(1.175,1.109,1.043),vec3(1.064,1.025,.993),tilt);
   if(k==1){
     float pore=smoothstep(.689,.829,fine.b*.77+tex.b*.38);
     al*=.927+tex.g*.119+fine.g*.073-.264*pore;
     bump+=tex.g*.051-.022*pore;
   }
   bump+=tex.g*.036+fine.g*.026+fine.b*.006;
   if(k==0||k==14||k==22){
     vec2 st=coords*vec2(1.05,1.135);
     if(k==14){st=coords*vec2(1.33,1.25);}
     if(k==22){st=coords*vec2(1.68,1.96);}
     vec3 ash=course(st,tex.g,fine.r,fw);
     al*=ash.x*mix(vec3(.973,.966,.982),vec3(1.023,1.,.962),ash.z);
     bump+=ash.y*.086+ash.z*.034;
   }
   if(k==46){
     vec3 noble=course(coords*vec2(1.33,1.41),tex.g,fine.r,fw);
     al*=mix(.996,noble.x,.565)*vec3(1.06,1.139,1.219);
     bump+=noble.y*.047+noble.z*.018;
   }
   if(k==13){
     float plane=wp.y*.352+wp.x*.083+wp.z*.118+tex.r*.167+tex.g*.047+grime.b*.241;
     float stratum=abs(fract(plane)-.5);
     float seam=mix(smoothstep(.012,.054,stratum),.93,smoothstep(.04,.137,fwidth(plane)));
     float split=abs(fract(wp.z*.134+wp.x*.071+tex.b*.128+grime.r*.511)-.5);
     float fracture=1.-smoothstep(.007,.046,split);
     al*=.566+seam*.221+fine.r*.31-.168*fracture;
     al*=vec3(.991,1.007,1.088);
     bump-=.095*fracture;
     bump+=seam*.042+tex.g*.047;
     // Snow catches only the upper shelves. Near the valley floor the same
     // split stone keeps its mossy cap and the authored rock colour.
     float drifts=smoothstep(84.,154.,wp.y+42.*(grime.r-.5)+21.*(tex.g-.5)+9.*(fine.b-.5));
     float shelf=smoothstep(.39,.89,tilt+.31*(tex.r-.5)+.11*(fine.g-.5));
     al=mix(al,vec3(.102,.118,.064),smoothstep(.41,.935,tex.r+.21*tex.g)*tilt*.84*(1.-drifts));
     al=mix(al,vec3(.613,.647,.674)*(.852+.23*tex.g+.073*fine.a),.839*drifts*shelf);
     bump*=1.-.47*drifts*shelf;
   }
   if(k==3){
     al*=.92+fine.r*.145;
     al*=1.-max(0.,grime.r+tex.b*.65-1.05)*.49;
   }
   dirt=1.-smoothstep(.07,3.106+(tex.r-.5)*1.98,wp.y);
   al*=1.-.32*dirt;
   al=mix(al,vec3(.074,.087,.044),clamp(((grime.r-.32)*.86+tex.g*.56)*dirt,0.,.58));
   rough=.865+wear*.4;
 }else if(k==2||k==23){
   vec2 t=vec2(coords.x,coords.y);
   if(k==23)t=vec2(coords.y,coords.x);
   vec4 g=texture(texture_noise,vec2(t.x*.0273,(t.y+tex.r*.149)*.354));
   float line=abs(fract(t.y*13.6+g.g*1.68+g.r*3.2)-.5);
   float split=smoothstep(.026,.109,line);
   al*=(.77+g.r*.33+g.g*.206+wear*.7)*mix(.82,1.,split);
   bump=g.g*.037+split*.011;
   if(k==23){
     float board=floor(t.y/.58);
     float crack=abs(fract(t.y/.58+.50)-.50);
     float open=smoothstep(.007,.069+fw*.32,crack);
     al*=(.88+salt(vec2(board,1.))*.235)*(.44+.61*open);
     bump+=open*.047;
   }
   al*=.68+.32*smoothstep(-.1,1.97,wp.y);
   rough=.794+g.g*.146;
 }else if(k==4||k==15||(k>=37&&k<=42)){
   bool slate=(k==4||k==15||k==37||k==38);
   bool split=(k==39||k==40);
   bool surface=(k==4||k==37||k==39||k==41);
   float fade=smoothstep(.11,.52,fw);
   float step0=slate?.582:(split?.948:.794);
   float wid=slate?.796:(split?.637:.249);
   vec2 st=coords/vec2(wid,step0);
   float row=floor(st.y);
   st.x+=mod(row,2.)*.491+salt(vec2(row,0.))*.187;
   float noise=salt(floor(st));
   vec2 f=fract(st);
   float seam=smoothstep(.012,.074+fw*.159,min(f.x,1.-f.x));
   float end=1.-smoothstep(.83,.983,f.y);
   if(slate){
     rough=.763+tex.r*.157;
     al*=mix(vec3(.657,.683,.742),vec3(1.105,1.083,.991),night)*(.923+grime.g*.187);
     al*=1.+wear*.706;
     if(k==37||k==38){
        float moss=smoothstep(.446,.792,grime.r*.74+tex.r*.236+fine.r*.114);
        al=mix(al*1.103,al*vec3(.619,.685,.398),moss*.793);
        bump+=moss*.021;
     }
     if(surface){
        al*=mix((.661+.368*seam)*(.688+.306*end)*(.884+noise*.291),.975,fade);
        bump+=seam*.021+end*.042;
     }
     // Hemispherical skylight on upward-facing slate. Midnight uses only the rig.
     a=mix(a,.652+.432*a,.458*(1.-night));
     e=al*(1.-night)*(.096+.216*(1.-tilt));
   }else if(split){
     vec4 g=texture(texture_noise,coords*vec2(.511,.059));
     float saw=smoothstep(.227,.716,g.g*.681+g.r*.316);
     al*=(.758+noise*.35+.19*saw)*(1.+wear*.794);
     al*=mix((.438+.631*seam)*(.754+.294*end),.946,fade*.933);
     al*=vec3(.887,.891,.887);rough=.876;
     bump+=.046*seam+.029*end+.016*saw;
     e=al*.094*(1.-night);
   }else{
     vec4 straw=texture(texture_noise,coords*vec2(.512,.052));
     float sheaf=straw.g*.584+straw.r*.348+fine.r*.196;
     float ridge=.54+.436*cos((st.y*.61+sheaf*.159)*6.283);
     al*=vec3(.957,.941,.909)*(.582+sheaf*.838+ridge*.106+wear*.813);
     bump+=ridge*.016+sheaf*.031;rough=.967;
   }
   bump+=tex.g*.023+fine.r*.017;
 }else if(k==44||k==45){
   vec2 q0=coords/vec2(.653,.514);
   q0.x+=.5*mod(floor(q0.y),2.);
   vec2 f=fract(q0);
   float soft=smoothstep(.094,.422,fw);
   float brown=salt(floor(q0));
   float flute=sin(3.141593*f.x);
   float patina=smoothstep(.283,.742,grime.g*.53+tex.r*.27+grime.b*.20);
   float lichen=smoothstep(.595,.779,grime.r*.66+tex.r*.214+fine.b*.126);
   al*=.914+.158*patina+.081*tex.g-.066*fine.r;
   al=mix(al,al*vec3(.742,.869,.918),lichen*.74);
   float seam=smoothstep(.004,.16+fw*.439,min(f.x,1.-f.x));
   float tip=1.-smoothstep(.837,.994,f.y);
   float depth=(.597+.312*seam+.14*flute)*(.623+.377*tip);
   al*=mix(vec3(0.891,.812,.876),vec3(1.004,.947,.968),night)*(1.+wear*.718);
   if(k==44){
     al*=mix(depth*(.845+brown*.334),.91+(.5-salt(floor(q0/vec2(3.,4.))))*.065,soft);
     bump+=mix(.052*tip+.019*seam+.019*flute,.003,soft);
   }else{bump+=.026*flute;}
   e=al*(1.-night)*.115;
   bump+=tex.g*.023+fine.r*.016; rough=.831;
 }else if(k==47||k==48){
   float patina=smoothstep(.42,.85,mix(tex.r,grime.b,.48)+.18*(fine.b-.44));
   al=mix(al*vec3(1.29,1.02,.76),vec3(.088,.132,.114),patina*(k==47?.72:.31));
   if(k==48)al*=.73;
   else al*=vec3(1.16,1.151,1.087);
   metal=.68-.25*patina;rough=.392+.21*tex.g;
   bump=.015*tex.g;
 }else if(k==49||k==50){
   al*=k==49?vec3(.73,.61,.94):vec3(.4,1.,.74);
   e=k==49?vec3(.526,.301,.877)*(.115+1.05*night):vec3(.178,.87,.406)*(.92+1.4*night);
   e*=.73+.44*tex.g;rough=.39;
 }else if(k==51||k==52){
   float glint=smoothstep(.529,.774,tex.g*.58+.42*fine.r);
   if(k==51){
     vec2 u=wp.xz*vec2(.174,.431);
     float crest=.047*sin(3.62*u.x+tex.g*7.724)+.038*cos(9.611*u.y+4.123*tex.b);
     float foam=smoothstep(.048,.087,crest)*glint;
     al*=vec3(.911,1.073,.972)*(.538+.539*tex.b+.247*glint);
     e=(1.-night)*vec3(.063,.095,.101)*(.31+.61*glint+1.03*foam);
     bump=tex.r*.069+crest*.74;
   }else{
     vec3 eye=normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);
     float pane=pow(clamp(dot(reflect(-eye,normalize(wn)),normalize(vec3(-.661,.714,.212))),.0,1.),3.);
     float streak=smoothstep(.71,.93,cos(.7*wp.y+wp.z*1.88+wp.x*.83+tex.g*.161));
     al*=vec3(.663,.799,.633)*(.706+tex.b*.586);
     al+=vec3(.164,.188,.213)*(pane*1.521+streak*.372);
     e=(1.-night)*vec3(.091,.119,.127)*(.3+.61*glint+1.12*pane);
     bump=tex.r*.015;
   }
   rough=.255;metal=.125;
 }else if(k==5){
   metal=.59;rough=.52+tex.g*.32;al*=.85+tex.r*.26+fine.b*.24;
 }else if(k==6){
   rough=.995;al*=.68+tex.r*.41;
 }else if(k==7||k==8||k==20||k==21||k==16){
   float lightness=clamp((tex.g-.5)*.85+.91,0.,1.);
   if(k==8||k==20){
     e=(k==20 ? vec3(1.,.21+.12*tex.g,.045)*lightness*(.94+1.28*a) : vec3(1.,.417,.11)*lightness*mix(.94,3.1,night));
     if(k==20){
        float t=TIME;
        e*=1.+.184*sin(wp.z*2.6+wp.x*1.8+t*10.3)+.117*sin(wp.y*3.23-t*15.7);
     }
     al*=.13;
   }else{
     al*=.487+.65*tex.g;rough=.42;
     if(k==21||k==7){
       al=mix(al*vec3(.617,.689,.735),al,night);
       e=vec3(1.,.458,.12)*1.663*night*lightness;
       if(k==7&&a<.605)e*=.46+.801*a+(grime.r-.52)*.627;
     }
   }
 }else if(k==9||k==17||k==26){
   rough=.988;
   al*=.732+tex.r*.282+tex.g*.158+fine.b*.126;
   if(k==26){
     al*=vec3(1.071,1.,.933)*(.923+wear*.698);
     al=mix(al,vec3(.171,.139,.103),smoothstep(.436,.91,tex.r*.801+fine.r*.272)*.79);
     bump+=tex.g*.094+fine.r*.039;
   }
   al*=k==17?.81:1.;
   e=al*mix(.125,.047,night);
 }else if(k==43){
   float cloud=tex.b*.56+grime.r*.48;
   float sky=smoothstep(.32,.73,cloud+.12*(fine.g-.5));
   al=mix(al,vec3(.243,.181,.102),.518);
   al*=.787+sky*.297;
   rough=.333+fine.r*.053;
   e=al*vec3(.11,.191,.289)*(.451+sky);
   bump=tex.g*.003+fine.r*.001;
 }else if(k==18||k==25){
   vec2 flow=vec2(coords.x*3.91,coords.y*.268);
   vec4 current=texture(texture_noise,flow*.162+tex.gr*.09);
   vec4 pool=texture(texture_noise,flow*.047+vec2(.27,.75));
   float bank=smoothstep(.41,.98,abs(coords.x)*.921+.117*current.r+.056*tex.r);
   float wave=current.g*.52+fine.g*.184+tex.g*.177+pool.r*.255;
   if(k==25){
     al*=1.154;rough=.52;bump=.031;
   }else{
     vec3 middle=al*vec3(.567,.854,1.024);
     vec3 shoal=al*vec3(1.426,1.337,1.108);
     al=mix(middle,shoal,bank*.77+wave*.259)*(.633+.643*wave);
     float glint=smoothstep(.752,.921,wave+.032*current.b);
     al=mix(al,vec3(.244,.288,.292),glint*.629);
     rough=.386+pool.b*.13;
     bump+=tex.g*.021+current.g*.043+fine.r*.011;
   }
   e=al*vec3(.056,.105,.118);
 }else{
   al*=1.+wear;
   bump=tex.g*.021;
   rough=.952;
 }
 vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
 vec3 cx=cross(dy,NORMAL),cy=cross(NORMAL,dx);
 float det=dot(dx,cx);
 vec3 slope=sign(det)*(dFdx(bump)*cx+dFdy(bump)*cy);
 NORMAL=normalize(max(abs(det),.000001)*NORMAL-slope*.66);
 ALBEDO=clamp(al*a,vec3(0.),vec3(1.));
 METALLIC=metal;
 ROUGHNESS=clamp(rough,.19,1.);
 SPECULAR=k==43?.442:(k==4||k==15||k>=37)?.23:.33;
 EMISSION=e*a;
}
