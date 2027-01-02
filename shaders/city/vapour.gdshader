shader_type spatial;
render_mode blend_mix,unshaded,depth_draw_never,cull_back,shadows_disabled;
uniform sampler2D texture_noise : repeat_enable,filter_linear_mipmap;
uniform float night=0.;
varying vec3 world;
uniform float pose_time=-1.;
void vertex(){
 float t=pose_time<0.?TIME:pose_time;
 float a=UV.y;
 float p=VERTEX.x*.16+VERTEX.z*.15;
 VERTEX.z-=a*a*(1.43+.87*sin(p+.95*t-7.8*a));
 VERTEX.x+=a*.528*sin(p+t*.87-6.23*a);
 VERTEX.y+=.542*a*sin(p+1.62*t-2.43*a);
 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
 vec2 u=vec2(-world.z+world.x*.37,world.y-.37*world.x);
 float t0=pose_time<0.?TIME:pose_time;
 u-=vec2(.67,1.63)*t0;
 vec4 p=texture(texture_noise,u*.0797);
 vec4 q=texture(texture_noise,u*.1433);
 float t=smoothstep(.21,.76,.56*p.x+.28*p.y+.16*q.r);
 float v=UV.y;
 float d=max(.0,dot(normalize(NORMAL),normalize(VIEW)));
 float shape=(1.-smoothstep(.162,.991,v))*smoothstep(.001,.12,v);
 ALBEDO=mix(vec3(.779,.754,.731),vec3(.246,.232,.204),clamp((UV2.y-.47)*1.01,.0,.89))*mix(1.,.236,night);
 ALPHA=clamp((.207+.657*t)*d*d*shape*.984,.0,.553);
}