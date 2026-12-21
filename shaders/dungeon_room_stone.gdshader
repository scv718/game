shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform bool crypt;
uniform bool boss;
uniform bool seal_floor;
uniform bool flooded;
uniform bool drain;
uniform bool moss;
uniform bool ashes;
uniform bool rift;
uniform int contact_count;
uniform vec2 contacts[12];
varying vec3 room;
varying vec3 local_normal;

float hash(vec2 q) {
    vec3 p = fract(q.xyx * vec3(.1031,.1030,.0973));
    p += dot(p,p.yzx+33.33);
    return fract((p.x+p.y)*p.z);
}
float noise(vec2 p) {
    vec2 a = floor(p);
    vec2 b = smoothstep(vec2(0.),vec2(1.),fract(p));
    return mix(mix(hash(a),hash(a+vec2(1,0)),b.x),
               mix(hash(a+vec2(0,1)),hash(a+vec2(1)),b.x),b.y);
}

float band(float d, float width) {
    return 1.-smoothstep(width,width+.024,abs(d));
}

float seal(vec2 p) {
    float r = length(p);
    float angle = atan(p.y,p.x);
    float k = 6.;
    float sector = 6.283185/k;
    float t = mod(angle+.5*sector,sector)-.5*sector;
    vec2 q = vec2(cos(t),abs(sin(t)))*r;
    float rings = max(band(r-2.10,.025),band(r-1.8,.041));
    rings = max(rings,max(band(r-.53,.023),band(r-1.704,.005)));
    float rays = band(q.y+.204*q.x-.345,.013)*smoothstep(.37,.51,r);
    float runes = band(abs(t)*r-.11,.018)*band(r-1.94,.066);
    runes = max(runes,band(r-1.94,.02)*band(abs(t)*r-.1,.09));
    float tick = band(sin(angle*k*2.),.13)*band(r-1.94,.054);
    float star = band(r*(.66+abs(sin(angle*k*.5)))-.285,.02);
    return max(max(max(rings,rays),max(runes,tick)),star);
}

float fault(float t, float seed) {
    vec2 cell = vec2(floor(t),seed);
    return mix(hash(cell),hash(cell+vec2(1.,0.)),fract(t))-.5;
}

float fracture(vec2 p) {
    float u = p.x;
    float seam = p.y+.29*u+.53*fault(u*2.1,3.)+.093*fault(u*8.1,2.);
    float branch = seam+.88*u+.33*fault(u*3.2,5.);
    float d = abs(seam)<abs(branch) ? seam : branch;
    float width = .029+.026*fault(u*3.6,4.);
    float cut = 1.-smoothstep(.002,width+.022,abs(d));
    float lip = 1.-smoothstep(.0,.036,abs(d+width+.03));
    return (.47*lip-.93*cut)*(1.-smoothstep(.56,1.88,abs(u)+.64*abs(p.y)));
}

float leaves(vec2 p) {
    vec2 cell = floor(p);
    vec2 q = fract(p)-.5;
    float a = hash(cell);
    q -= .29*(vec2(hash(cell+2.),hash(cell-2.))-.5);
    vec2 axis = vec2(cos(47.*a),sin(47.*a));
    vec2 leaf = vec2(dot(q,axis),dot(q,vec2(axis.y,-axis.x)));
    float d = abs(leaf.y)+.49*abs(leaf.x);
    return (1.-smoothstep(.093,.154,d))*step(.89,a);
}

void vertex() {
    room = VERTEX;
    local_normal = NORMAL;
}

void fragment() {
    vec2 uv = room.xz+room.y*vec2(.44,1.17);
    float cloud = noise(uv*1.7);
    float pits = noise(uv*8.1+cloud*.89);
    float grain = noise(uv*30.);
    float patina = .48*cloud+.34*pits+.18*grain;
    float rough = .87;
    vec3 base = pow(COLOR.rgb,vec3(2.2));
    float metal = 0.;
    float light = .42+.42*cloud+.44*pits+.34*grain;
    vec3 ember = vec3(0.);
    if (UV.x > 1.5 && UV.x < 2.5) {
        float shadow = 0.;
        for (int i=0; i<contact_count; i++) {
            vec2 delta = (room.xz-contacts[i])*vec2(1.,1.35);
            shadow = max(shadow,1.-smoothstep(.035,.71,dot(delta,delta)));
        }
        light *= 1.-.64*shadow;
        float edge = smoothstep(2.39,4.47,-room.z)+smoothstep(7.28,9.67,abs(room.x));
        light *= 1.-min(.86,edge*.86);
        vec2 p = room.xz;
        vec2 lamp = vec2(abs(p.x)-(crypt ? 2.18 : 1.26),p.y+(crypt ? 3.49 : 4.82));
        vec2 outer = vec2(abs(p.x)-(crypt ? 7.96 : 8.4),p.y+(crypt ? 3.22 : 2.17));
        float pool = exp(-.54*dot(lamp,lamp))+exp(-.5*dot(outer,outer));
        light *= .57+.23*cloud;
        light *= mix(.64,1.,smoothstep(-.043,-.009,room.y));
        float top = smoothstep(.7,.97,local_normal.y);
        if (crypt) {
            float inlay = seal_floor ? seal(p)*smoothstep(.18,.62,patina)*top : 0.;
            base = mix(base,vec3(.16,.235,.21),inlay*.65);
            float wet = noise(p*vec2(3.,13.)+cloud*.68);
            float water = smoothstep(.47,.69,patina+.12*wet)*top;
            rough = mix(.81,.37,water);
            float streak = exp(-4.5*lamp.x*lamp.x)+.31*exp(-1.8*p.x*p.x);
            float ripple = smoothstep(.39,.88,wet)*streak*water*(1.-smoothstep(-2.6,2.,p.y));
            ember = vec3(.008,.087,.079)*(inlay*(.48+.15*sin(TIME*1.9-length(p)*1.6))+pool+1.42*ripple);
            light *= .94-.29*water;
        } else {
            float growth = smoothstep(.55,.78,patina+.24*edge+.13*smoothstep(1.5,3.4,p.y));
            base = mix(base,vec3(.055,.088,.019),growth);
            float cut = fracture(p+vec2(.48,-.24))+fracture(vec2(-p.y+.16,p.x-2.25));
            light *= max(.065,1.+cut);
            float litter = leaves(p*2.93)*smoothstep(.33,.64,cloud+.28*edge)*top;
            base = mix(base,vec3(.23,.147,.021),litter);
            float dust = noise(p*.86+cloud*.32);
            float beam = p.x+.91*p.y+.41;
            float sun = exp(-.24*beam*beam)*(.23+.77*smoothstep(.21,.68,dust));
            light *= .66+.53*dust+.64*sun;
            ember = vec3(.22,.057,.004)*pool*patina+vec3(.052,.079,.105)*sun*top*max(0.,1.+cut);
        }
        if (moss) {
            float patch = smoothstep(.28,.66,patina+edge*.15+.16*exp(-.3*p.x*p.x));
            base = mix(base,vec3(.07,.104,.019),patch*.91);
            ember += vec3(.011,.022,.002)*patch;
        }
        if (flooded || drain) {
            float v = p.y-.54*TIME;
            float roll = noise(vec2(p.x*3.3,v*8.));
            float lines = noise(vec2(p.x*5.8+roll,v*19.));
            float river = abs(p.x)-.91;
            float mask = drain ? 1.-smoothstep(-.03,.03,river) :
                smoothstep(.24,.49,patina-.073*abs(p.x)+.2*cloud+.16*roll);
            float rim = drain ? band(river-.13,.084) : .0;
            base = mix(base,vec3(.018,.061,.082),mask);
            base = mix(base,vec3(.14,.122,.105),rim);
            float glint = smoothstep(.56,.97,.49*roll+.51*lines);
            float ripples = band(sin(length(vec2(p.x,p.y+2.23))*9.-TIME*2.+roll),.12);
            ember += mask*(glint+.16*ripples)*vec3(.097,.25,.308);
            rough = mix(rough,.27,mask);
            if (drain) {
                float grate = step(.68,fract(p.y*4.4))*step(1.96,abs(p.y))*mask;
                base = mix(base,vec3(.064,.042,.033),grate);
                ember *= 1.-grate;
            }
        }
        if (ashes) {
            float ash = smoothstep(.23,.67,patina+.113*cloud);
            base = mix(base,vec3(.022,.015,.017),ash);
            ember += vec3(.51,.055,.006)*smoothstep(.79,.92,grain*pits)*ash;
        }
        if (rift) {
            float tear = abs(p.x-fault(p.y*1.67,8.)*.56-.109*fault(p.y*7.,9.));
            ember += (crypt ? vec3(.02,.36,.27) : vec3(.65,.108,.009))*exp(-tear*12.)*patina;
        }
        if (boss) {
            float edge_x = abs(p.x)+.034*(grain-.5);
            float gold = band(edge_x-1.56,.042)+band(edge_x-1.36,.012);
            float glyph = seal(p*1.54);
            if (crypt) {
                float arc = band(length(p)-2.48,.024)*smoothstep(.35,.64,patina);
                ember += vec3(.012,.16,.133)*(arc+.64*glyph)*top;
            } else {
                float trim = max(gold,.67*glyph)*top;
                vec3 rug = mix(vec3(.218,.009,.012),vec3(.61,.331,.072),trim);
                base = mix(base,rug,1.-smoothstep(1.65,1.69,edge_x));
                ember *= .25;
            }
        }
        ember *= 1.-.87*shadow;
    } else if (UV.x > .5 && UV.x < 1.5) {
        rough = .41+.27*patina;
        metal = .39;
        if (crypt) {
            ember += base*vec3(.21,.089,.04)*patina;
            base *= vec3(1.,.64,.56);
        }
        light *= 1.27;
    } else {
        light *= mix(.39,1.,smoothstep(-.11,.44,room.y));
        if (!crypt && UV.x<.5) {
            float lichen = smoothstep(.58,.79,patina+.12*local_normal.y);
            base = mix(base,vec3(.086,.113,.026),lichen*.84);
        }
    }
    float side = abs(room.x);
    if (room.z < -3.05) {
        float recess = smoothstep(2.18,3.54,side)*(1.-smoothstep(6.9,8.38,side));
        light *= mix(1.,.46,smoothstep(3.1,4.8,-room.z));
        light *= 1.-.56*recess;
        if (UV.x>6.5) {
            ember = vec3(1.74,.14,.009)*(.51+.36*sin(TIME*3.3+room.x*4.+room.z*17.));
        } else if (UV.x>5.5) {
            float current = noise(vec2(room.x*23.,room.y*8.+TIME*3.));
            ember = vec3(.065,.265,.36)*(.24+.92*current);
            rough = .23;
        } else if (UV.x>4.5) {
            ember = (crypt ? vec3(.022,.44,.33) : vec3(1.8,.44,.027))*(.68+.32*sin(TIME*1.9+room.x*1.6));
        }
        if (!crypt && room.z < -4.5) {
            float mist = smoothstep(5.4,11.32,-room.z);
            ember += vec3(.058,.159,.214)*mist;
            if (room.z < -9.9) {
                ember *= .46+.61*smoothstep(2.5,4.2,-room.y)+.19*cloud;
            }
            light *= 1.-.9*mist;
        }
    }
    float frame = (1.-.82*smoothstep(7.85,9.43,side))*(1.-.81*smoothstep(1.62,3.5,room.z));
    light *= frame;
    ember *= frame;
    ALBEDO = base*light;
    EMISSION = ember;
    ROUGHNESS = rough;
    METALLIC = metal;
}
