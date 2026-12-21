shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
uniform bool crypt;
varying float fade;
void vertex() {
    float phase = COLOR.g*6.283;
    fade = .13+.026*sin(phase+TIME*8.1);
    if (crypt && COLOR.b>.9 && COLOR.r<.12) {
        fade = .19;
    } else if (COLOR.b>.9 && !crypt) {
        fade = .094+.024*sin(phase+TIME*.93);
    } else if (COLOR.r>.85) {
        float t = fract(TIME*.73+COLOR.g);
        VERTEX.y += t*(crypt ? .96 : 1.26);
        VERTEX.x += t*(.32*sin(TIME*3.+phase)+.16);
        fade = sin(t*3.14159)*(crypt ? .56 : .96);
    } else if (COLOR.r>.5) {
        VERTEX.x += .35*sin(phase+TIME*.62);
        VERTEX.y += .19*sin(TIME+phase);
        fade = .26+.24*sin(TIME*1.32+phase);
    } else if (COLOR.r>.2) {
        VERTEX.x += .56*cos(phase+TIME*.49);
        VERTEX.y += .085*sin(phase+TIME*.76);
        fade = (crypt ? .145 : .055)+.029*sin(phase+TIME*1.14);
    }
}
void fragment() {
    float f = max(0.,1.-length(UV));
    ALBEDO = crypt ? vec3(.06,1.,.84) : vec3(1.,.255,.024);
    if (crypt && COLOR.b>.9 && COLOR.r<.12) {
        float v = UV.y*.5+.5;
        float phase = COLOR.g*6.28+2.7*v-TIME*1.35;
        float u = UV.x+.29*sin(phase)+.15*cos(2.21*phase+v);
        float wisp = 1.-smoothstep(.0,.6,abs(u));
        f = (wisp+.28)*(1.-v)*smoothstep(0.,.12,v)*(1.-smoothstep(.56,1.,abs(UV.x)));
        ALBEDO = vec3(.03,.88,.63);
    } else if (COLOR.b>.9 && !crypt) {
        ALBEDO = vec3(.42,.73,1.);
        f = (1.-smoothstep(.02,1.,abs(UV.x)))*smoothstep(-1.,.46,UV.y);
    } else if (COLOR.r>.2 && COLOR.r<.5) {
        ALBEDO = crypt ? vec3(.067,.8,.65) : vec3(.26,.19,.12);
        f *= .8+.2*sin(11.*UV.x+3.*UV.y+TIME*.92);
    }
    ALPHA = fade*f*f;
}
