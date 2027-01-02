// 플레이어가 깐 길과 성 밖 건물의 마당(GroundTiles3D). 도시 바닥과 바깥 들판이 같은 목록을 그린다.
// 부르는 셰이더에 rand, soil, stone이 먼저 있어야 한다.
uniform vec4 lanes[128];
uniform float lane_half[128];
uniform float lane_paved[128];
uniform int lane_count=0;
vec3 sets(vec2 p,float n,float fw){
 vec2 q=p*vec2(1.34,1.98);
 float h=floor(q.y);
 q.x+=rand(vec2(2.,h))*1.49;
 q.x*=.90+rand(vec2(19.,h))*.26;
 vec2 index=floor(q);
 float b=rand(index);
 vec2 cell=abs(fract(q)-.5);
 float d=max(cell.x,cell.y);
 d=max(d,(cell.x+cell.y)*.571);
 float joint=smoothstep(.321,.505+fw*.17,d);
 float sh=1.13-joint*.59+.21*n-.124+.139*(fract(q.y)-.5);
 return vec3(mix(sh,.94,smoothstep(.153,.377,fw)),b,joint);
}
vec3 lay_lanes(vec3 al,vec2 xz,vec2 q,float edge_noise,float dt,float v,float grain,float fw){
 for(int i=0;i<lane_count;i++){
  vec2 ab=lanes[i].zw-lanes[i].xy,ap=xz-lanes[i].xy;
  float ld=length(ap-ab*clamp(dot(ap,ab)/max(dot(ab,ab),.0001),0.,1.))-lane_half[i]+edge_noise*.3;
  if(ld>.6)continue;
  vec3 road=soil(.62+dt*.6+(v-.5)*.8);
  if(lane_paved[i]>.5){
   vec3 cobble=sets(q,grain,fw);
   road=stone(.492+cobble.y*.315+dt*.25)*cobble.x;
  }
  al=mix(al,road,1.-smoothstep(-.5,.6,ld));
 }
 return al;
}
