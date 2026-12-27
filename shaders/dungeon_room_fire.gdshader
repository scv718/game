shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform bool crypt;
uniform vec3 depth_color : source_color = vec3(0.);
void vertex() {
    float t = UV.x;
    float phase = UV.y;
    float h = COLOR.g*t;
    VERTEX.x += h*t*(.17*sin(5.6*TIME+phase+t*4.)+.095*cos(9.4*TIME+phase));
    VERTEX.y += h*(.111*sin(7.8*TIME+phase)-.04+.067*cos(11.2*TIME+phase*2.));
    VERTEX.z += h*.093*sin(TIME*4.+t*2.+phase);
}
void fragment() {
    vec3 edge = crypt ? vec3(.002,.31,.46) : vec3(1.19,.038,.002);
    vec3 body = crypt ? vec3(.037,1.98,1.46) : vec3(3.65,.89,.024);
    vec3 heart = crypt ? vec3(1.6,3.4,2.78) : vec3(4.2,2.87,.47);
    ALBEDO = mix(mix(body,edge,smoothstep(.24,.95,UV.x)),heart,COLOR.r*(1.-UV.x*.76));
    if (length(depth_color) > .01) {
        ALBEDO = mix(depth_color*(2.5-2.1*UV.x),vec3(2.8)+depth_color,COLOR.r*(1.-UV.x));
    }
}
