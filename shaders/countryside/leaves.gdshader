shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
uniform sampler2D texture_noise : repeat_enable,filter_linear_mipmap;
uniform sampler2D leaf_cover : repeat_disable,filter_linear_mipmap;
uniform float night=0.;
uniform vec2 span=vec2(0.,1.);
uniform vec3 weather=vec3(0.);
varying float evergreen;
varying vec3 wp;
varying vec3 wn;
varying vec3 pigment;
varying float kind;
varying float oc;
varying float patch;
void vertex(){
    float key=fract(MODEL_MATRIX[3].x*.726+MODEL_MATRIX[3].z*.217);
    if(key*.78>=span.y || key*.78+.22<span.x)VERTEX=vec3(0.);
    int leaf=int(UV2.x);
    evergreen=step(7.5,INSTANCE_CUSTOM.x);
    if(leaf>=28 && leaf<=31 && VERTEX.y>.0){
        float swing=TIME*1.46+key*17.;
        VERTEX.x+=min(.041,.0043*VERTEX.y)*sin(swing+.58*VERTEX.y);
    }
    wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    pigment=COLOR.rgb;
    kind=UV2.x;
    oc=UV2.y;
    patch=key;
}
void fragment(){
    // Identical per-stem ranking and per-pixel tail in the three LODs.
    if(span.x>0. || span.y<1.){
        float rank=.78*patch+.22*fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
        if(rank<span.x || rank>=span.y)discard;
    }
    int k=int(kind);
    vec2 q=vec2(-wp.z+.39*wp.y,-wp.x+.53*wp.y);
    vec4 fine=texture(texture_noise,q*.643);
    float fade=0.;
    float d=0.;
    if(k>=28&&k<=31){
        vec2 size=max(fwidth(UV),vec2(.0001));
        fade=smoothstep(.027,.49,max(size.x,size.y));
        vec4 mask=texture(leaf_cover,UV,-.58);
        d=mask[k-28];
        float threshold=(k==28 ? .519 : .421)-fade*(k==28 ? .166 : .208);
        threshold+=.186*(smoothstep(.65,1.,UV.y)+smoothstep(.32,.52,abs(UV.x-.5)))-.057;
        if(k==28){
            // Distinct sprays at the tips, broken silhouettes in the middle distance.
            threshold+=.056+.153*smoothstep(.15,.451,abs(UV.x-.5))+.169*(fine.g-.5)+.259*(fine.b-.5);
            threshold+=.164*(1.-smoothstep(.05,.42,UV.y));
        }
        if(d<threshold) discard;
    }
    vec4 t=texture(texture_noise,q*.091);
    float slope=clamp(wn.y,0.,1.);
    float weight=(t.r-.5)*.69+(t.b-.51)*.39+(fine.g-.5)*.33+(fine.r-.5)*.31;
    float access=oc;
    vec3 al=pigment;
    float light=0.;
    if(k>=28&&k<=31){
        if(!FRONT_FACING)NORMAL=-NORMAL;
        vec3 worldUp=normalize((VIEW_MATRIX*vec4(0,1,0,0)).xyz);
        NORMAL=normalize(mix(NORMAL,worldUp,.237));
        float tex=clamp((.497+.802*d+weight*1.76),.314,1.621);
        al*=tex*mix(.897,1.28,patch)*mix(vec3(1.164,1.03,.881),vec3(.947,1.,.98),t.r);
        if(k==28){
            al*=mix(vec3(.892,.979,.957),vec3(1.23,1.129,.87),patch);
            al*=.89+.337*smoothstep(.35,.65,fine.r*.47+fine.g*.53);
            NORMAL=normalize(NORMAL+vec3(fine.rg-.5,fine.b-.5)*1.347);
            access=mix(access,.828,.328);
        }
        if(k==29)al*=vec3(.755,.814,.732);
        if(k==31)al*=vec3(1.015,1.,.908);
        access*=.981+fade*.14;
        light=.19;
    }else if(k==13||k==35){
        float vein=abs(fract(wp.x*.21+wp.z*.184+.551*wp.y+t.g*.351+fine.r*.084)-.5);
        float shade=smoothstep(.03,.095,vein);
        al*=.652+shade*.327+weight*1.43;
        al=mix(al,vec3(.105,.127,.055)*(.72+weight),smoothstep(.51,.84,t.r+.136*t.g)*slope*.93);
        access*=.74+.24*smoothstep(.02,1.37,wp.y);
        NORMAL=normalize(NORMAL+vec3(fine.rg-.5,t.b-.5)*.354);
    }else if(k==36){
        // A mottled, softer inner canopy with cool occlusion beneath the sprays.
        float leaf=smoothstep(.29,.74,fine.b*.42+fine.r*.58);
        al*=.589+weight*1.421+leaf*.511;
        al*=mix(vec3(.856,.924,.887),vec3(1.154,1.066,.87),patch);
        NORMAL=normalize(NORMAL+vec3(fine.rg-.5,fine.b-.5)*1.646);
        light=.115;
    }else if(k==32){
        al*=.664+weight*.5+.203*t.g;
    }else if(k==33){
        al*=.851+t.r*.36;
    }else{
        al*=.684+weight*1.321;
        al*=mix(vec3(.852,.894,.883),vec3(1.193,1.086,.837),patch);
        light=.089;
    }
    if((k>=28 && k<=31)||k==36){
        float evergreen_weight=max(evergreen,k==28 ? 1. : 0.);
        al*=vec3(1.)+weather.x*vec3(.07,.129,-.035);
        vec3 rust=mix(vec3(1.42,1.045,.561),vec3(2.26,.463,.319),smoothstep(.1,.92,patch));
        al*=mix(vec3(1.),rust,weather.y*(1.-evergreen_weight*.919));
        al=mix(al,vec3(.34,.383,.389)*(.97+weight),weather.z*.72*smoothstep(.11,.95,slope));
    }
    ALBEDO=clamp(al*access,vec3(.001),vec3(1.));
    ROUGHNESS=.944;
    SPECULAR=.195;
    EMISSION=ALBEDO*light*mix(1.,.239,night);
}
