shader_type spatial;
render_mode skip_vertex_transform,cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D colours : source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D normals : source_color,filter_linear_mipmap,repeat_disable;
uniform float weight=1.;
uniform vec3 weather=vec3(0.);
varying float evergreen;
uniform float night=.0;
varying vec2 atlas;
varying float chroma;
void vertex(){
    vec3 foot=MODEL_MATRIX[3].xyz;
    float w=INSTANCE_CUSTOM.z;
    float h=INSTANCE_CUSTOM.w;
    vec3 pos=foot+INV_VIEW_MATRIX[0].xyz*VERTEX.x*w+vec3(0.,VERTEX.y*h,0.);
    evergreen=step(7.5,INSTANCE_CUSTOM.x);
    atlas=(UV+INSTANCE_CUSTOM.xy)/vec2(16.,8.);
    chroma=fract(foot.x*.726+foot.z*.217);
    VERTEX=(VIEW_MATRIX*vec4(chroma*.78>=weight ? foot:pos,1.)).xyz;
}
void fragment(){
    float mask=fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
    if(.78*chroma+.22*mask>=weight)discard;
    vec4 c=texture(colours,atlas,-.381);
    if(c.a<.393)discard;
    NORMAL=normalize(texture(normals,atlas,-.381).rgb*2.-1.);
    ALBEDO=c.rgb*mix(.916,1.114,chroma);
    float canopy=smoothstep(.004,.035,c.g-c.b);
    vec3 autumn=mix(vec3(1.42,1.045,.561),vec3(2.26,.463,.319),smoothstep(.1,.92,chroma));
    ALBEDO*=vec3(1.)+weather.x*vec3(.07,.129,-.035)*canopy;
    ALBEDO*=mix(vec3(1.),autumn,weather.y*canopy*(1.-evergreen*.919));
    ALBEDO=mix(ALBEDO,vec3(.306,.348,.353),weather.z*canopy*.39*max(0.,NORMAL.y+.26));
    ROUGHNESS=.944;
    SPECULAR=.195;
    EMISSION=ALBEDO*.136*mix(1.,.239,night);
}
