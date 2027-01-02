shader_type spatial;
render_mode blend_mix,depth_draw_never,diffuse_burley,specular_schlick_ggx;
uniform sampler2D texture_noise : repeat_enable,filter_linear_mipmap_anisotropic;
uniform float night=0.;
uniform vec3 weather=vec3(0.);
varying vec2 world;
void vertex(){
    world=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
void fragment(){
    float t=TIME;
    // Flow coordinates transition at the mouth. Screen position never drives a ripple.
    float bank=smoothstep(.46,.992,UV.x);
    float wake=COLOR.r;
    float crossing=COLOR.g;
    float pool_edge=COLOR.b;
    vec2 drift=normalize(UV2);
    vec2 cross_bank=vec2(drift.y,-drift.x);
    vec2 p=world*.127;
    // Keep the stream continuous even after long sessions. Drift only within a short blend cycle.
    float t0=mod(t,19.);
    float t1=mod(t+9.5,19.);
    float dissolve=abs(t0/9.5-1.);
    vec4 slow=texture(texture_noise,world*.0091);
    vec4 swale=texture(texture_noise,p*.184+slow.rb*.083);
    vec4 fan=texture(texture_noise,(p-.041*t*vec2(.65,1.))*.67+swale.rg*.073);
    vec2 q=p+(fan.ba-.5)*.069;
    vec2 speed=.082*drift+.034*cross_bank*(fan.r-.54);
    vec2 q0=q-t0*speed;
    vec2 q1=q-t1*speed;
    vec4 rip=mix(texture(texture_noise,q0*.941),texture(texture_noise,q1*.941),dissolve);
    vec2 sweep=(fan.rg-.5)*.123;
    vec4 riff=mix(texture(texture_noise,(q0-.022*t0*drift)*2.11+sweep),texture(texture_noise,(q1-.022*t1*drift)*2.11+sweep),dissolve);
    float pool=clamp(.717*swale.r+.483*slow.g+.241*fan.g-.154,0.,1.);
    float shoal=clamp(bank+.29*(rip.r-.5)+.372*(fan.b-.5)+crossing*.337+.103*wake,0.,1.);
    vec3 low=mix(vec3(.028,.067,.077),vec3(.061,.132,.137),pool);
    vec3 centre=mix(low,vec3(.053,.107,.106),.332*(1.-UV.y));
    vec3 stone=vec3(.151,.162,.121)*(.85+.36*rip.g);
    vec3 al=mix(centre,stone,shoal*.93);
    al*=.679+.27*rip.r+.32*fan.g+.13*riff.g;
    float ridges=rip.g*.417+riff.r*.276+fan.b*.297+.22*(rip.a-.5);
    float crest=smoothstep(.651,.814,ridges);
    float weir=smoothstep(.622,.828,ridges+.119*crossing+.061*rip.g);
    float lace=smoothstep(.326,.74,riff.r*.757+rip.g*.192+fan.a*.131);
    float thrust=clamp(wake+.214*pool_edge*(1.-bank),.0,1.);
    float surf=smoothstep(.537,.879,thrust*(.423+lace*.649)+.243*rip.r);
    float foam=weir*(.127+.081*shoal+.184*crossing)+surf*.353+thrust*lace*.214;
    // Long translucent streaks trace the current. Break up the tails at the outside of a bend.
    vec2 v0=vec2(dot(q0,drift)*.762,dot(q0,cross_bank)*4.33);
    vec2 v1=vec2(dot(q1,drift)*.762,dot(q1,cross_bank)*4.33);
    float glint=mix(texture(texture_noise,v0+.074*rip.r).r,texture(texture_noise,v1+.074*rip.r).r,dissolve);
    foam+=smoothstep(.716,.869,glint)*(.113+.227*thrust+.116*pool_edge);
    al*=vec3(.974,.985,.966)+.063*fan.r-.173*thrust;
    al=mix(al,vec3(.461,.534,.489),min(.793,crest*.132+foam*.887));
    al=mix(al,al*vec3(1.05,1.09,1.22),weather.z*.77);
    ALBEDO=al;
    EMISSION=al*.059*(1.-.54*night);
    ROUGHNESS=.389+.175*shoal+.041*rip.a;
    SPECULAR=.305;
    float bump=(rip.g-.5)*.041+(riff.a-.5)*.019+(fan.b-.5)*.033+foam*.047;
    vec3 dx=dFdx(VERTEX),dy=dFdy(VERTEX);
    vec3 cx=cross(dy,NORMAL),cy=cross(NORMAL,dx);
    float det=dot(dx,cx);
    NORMAL=normalize(max(abs(det),.000001)*NORMAL-sign(det)*(dFdx(bump)*cx+dFdy(bump)*cy));
    ALPHA=clamp(.981-.447*shoal-.141*crossing+.126*weir,.319,1.);
}
