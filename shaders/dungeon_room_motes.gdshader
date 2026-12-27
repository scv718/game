shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
uniform bool crypt;
uniform vec3 depth_color : source_color = vec3(0.);
varying float fade;

void drift(inout vec3 point, int effect, float seed, out float alpha) {
    float phase = seed * 6.283185;
    float t = fract(TIME * .31 + seed);
    if (effect == 0) {
        point.x += .34 * cos(phase + TIME * .36);
        point.y += .076 * sin(phase + TIME * .64);
        alpha = .16 + .043 * sin(phase + TIME * .78);
    } else if (effect == 1) {
        alpha = .14 + .028 * sin(phase + TIME * .61);
    } else if (effect == 2) {
        t = fract(TIME * (1.17 + seed * .71) + seed);
        point.x += .26 * sin(phase) * t;
        point.z += .38 * t;
        point.y += t * (1. - t) * (.42 + .86 * seed);
        alpha = sin(3.14159 * t) * .91;
    } else if (effect == 3) {
        point.x += .13 * sin(phase + t * 7.);
        point.y += t * (1. + .69 * seed);
        alpha = sin(3.14159 * t) * .67;
    } else if (effect == 4) {
        t = fract(TIME * .67 + seed);
        point.xy += vec2(.19 * sin(t * 4. + phase) + .19 * t, 1.33 * t);
        alpha = sin(3.14159 * t) * .95;
    } else if (effect == 5) {
        alpha = .21 + .048 * sin(TIME * 1.47 + phase);
    } else if (effect == 6) {
        alpha = .16 + .74 * pow(.5 + .5 * sin(TIME * 2.14 + phase), 5.);
    } else {
        t = fract(TIME * (.43 + .18 * seed) + seed);
        point.xy += vec2((.16+.08*seed)*sin(phase+4.1*t),t*(.94+.19*seed));
        alpha = .39 * sin(3.14159*t);
    }
}

void vertex() {
    float phase = COLOR.g*6.283;
    fade = .13+.026*sin(phase+TIME*8.1);
    if (abs(COLOR.r - .5) < .01) {
        drift(VERTEX, int(round(COLOR.b * 255.)), COLOR.g, fade);
    } else if (crypt && COLOR.b>.9 && COLOR.r<.12) {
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
    bool custom = abs(COLOR.r - .5) < .01;
    if (custom) {
        int mode = int(round(COLOR.b * 255.));
        vec3 tint = length(depth_color) > .01 ? depth_color : ALBEDO;
        ALBEDO = tint;
        if (mode == 0) {
            float mist = sin(UV.x * 7. + COLOR.g * 18. + TIME) * .17;
            f = max(0., 1. - length(vec2(UV.x, UV.y + mist)));
            ALBEDO = mix(tint, vec3(.33, .38, .55), .28);
        } else if (mode == 1) {
            float mask = 1. - smoothstep(.03, 1., abs(UV.x));
            f = mask * smoothstep(-1., .44, UV.y) * (1. - smoothstep(.68, 1., UV.y));
            ALBEDO = length(depth_color) > .01 ? mix(tint, vec3(.93,.91,.85), .29) : vec3(.47,.76,1.);
        } else if (mode == 2) {
            ALBEDO = vec3(.57, 1.29, 1.45);
        } else if (mode == 3) {
            f = max(f, .83 * (1. - smoothstep(.04,.31,abs(length(UV) - .62))));
            ALBEDO = mix(tint, vec3(.68,.93,1.), .49);
        } else if (mode == 4) {
            ALBEDO = vec3(2.9, 1.23, .16);
        } else if (mode == 6) {
            vec2 spike = abs(UV);
            f = max(f, max(0.,1. - min(spike.x, spike.y) * 9. - max(spike.x, spike.y)));
            ALBEDO = vec3(1.39, 1.36, 1.61);
        } else if (mode == 7) {
            float wisp = sin(UV.y*5.4 - TIME*2.07 + COLOR.g*16.) * .24;
            vec2 q = vec2((UV.x+wisp) * (1.08-.29*UV.y), UV.y);
            f = 1. - smoothstep(.045,.95,length(q));
            ALBEDO = mix(vec3(.51,.61,.78),tint,.19);
        }
    } else if (crypt && COLOR.b>.9 && COLOR.r<.12) {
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
    if (!custom && length(depth_color) > .01) {
        ALBEDO = depth_color;
    }
    ALPHA = fade*f*f;
}
