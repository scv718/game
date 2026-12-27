shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform bool crypt;
uniform int depth = 0;
uniform vec3 depth_color : source_color = vec3(0.);
uniform bool boss;
uniform bool seal_floor;
uniform bool flooded;
uniform bool drain;
uniform bool moss;
uniform bool ashes;
uniform bool rift;
uniform bool portcullis;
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

// Inlaid metal in the eight deep boss rooms. No pulsing outline like a combat warning.
float medallion(vec2 p) {
    float r = length(p);
    float a = atan(p.y,p.x);
    float bezel = max(band(r-2.18,.033),band(r-1.83,.019));
    float cuts = band(sin(16.*a),.14) * band(r-2.,.079);
    float studs = band(sin(8.*a),.25) * band(r-2.,.037);
    float mark = 0.;
    if (depth == 15) {
        float wave = p.y-.2*sin(p.x*3.14);
        mark = max(band(wave,.052),band(abs(wave)-.61,.036));
        mark = max(mark,band(r-1.44,.022));
    } else if (depth == 20) {
        float cog = 1.14 + .34*smoothstep(-.69,.69,cos(10.*a));
        float spokes = band(sin(3.*a),.076)*band(r-.58,.271);
        mark = max(max(band(r-cog,.037),band(r-.88,.04)),max(spokes,band(r-.314,.07)));
    } else if (depth == 25) {
        float x = abs(p.x);
        float anvil = .43 + .83*(1.-smoothstep(-.32,.32,p.y)) + .38*smoothstep(.41,.93,p.y);
        float body = max(x-anvil,abs(p.y-.34)-.68);
        float edge = band(p.y+.356,.059)*step(x,1.27);
        float fire = abs(x-.49)+.56*abs(p.y+.77);
        float spark = x+.52*abs(p.y+1.06);
        mark = max(max(band(body,.052),edge),max(band(fire-.162,.036),band(spark-.192,.044)));
    } else if (depth == 30) {
        float edge = length(p-vec2(.19,-.14));
        mark = max(band(r-1.08,.039),band(edge-.94,.03)*step(r,1.08));
        mark = max(mark,band(sin(8.*a),.14)*band(r-1.394,.144));
    } else if (depth == 35) {
        vec2 jaw = p*vec2(.71,1.05);
        float teeth = abs(fract(2.4*jaw.x)-.5)*.74;
        mark = max(band(length(jaw)-1.11,.059),band(length(jaw)+teeth-.98,.034)*step(abs(jaw.x),.87));
    } else if (depth == 40) {
        vec2 orbit = vec2(.88*p.x+.475*p.y,1.96*p.y-1.06*p.x);
        vec2 second = vec2(.88*p.x-.475*p.y,1.96*p.y+1.06*p.x);
        mark = max(band(length(orbit)-1.52,.047),band(length(second)-1.52,.047));
        mark = max(mark,band(r-.398,.052));
    } else if (depth == 45) {
        vec2 q = vec2(abs(p.x)-.74,p.y);
        mark = max(band(length(q)-.807,.054),band(abs(q.x)+.49*abs(q.y)-.217,.033));
        mark = max(mark,band(r-1.27,.019)*smoothstep(.48,.87,abs(q.y)));
    } else {
        float t = abs(fract(a*1.9098593)-.5);
        float rays = band(r+1.43*t-1.52,.043)*smoothstep(.63,.81,r);
        mark = max(rays,max(band(r-.707,.074),band(r-.49,.029)));
    }
    return max(max(bezel,max(cuts,studs)),mark*(1.-smoothstep(1.52,1.77,r)));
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
    if (abs(UV.y) > .01) {
        float angle = UV.y * TIME * .104719755;
        vec2 axis = vec2(cos(angle), sin(angle));
        mat2 turn = mat2(axis, vec2(-axis.y, axis.x));
        VERTEX.xy = UV2 + turn * (VERTEX.xy - UV2);
        NORMAL.xy = turn * NORMAL.xy;
    }
    if (UV.x > 2.5 && UV.x < 3.5) {
        float breeze = sin(TIME * 1.17 + VERTEX.x * 1.62 + VERTEX.z);
        VERTEX.x += .031 * breeze * smoothstep(.17, .69, VERTEX.y);
    }
    if (UV.x > 3.5 && UV.x < 4.5 && VERTEX.z < -3.97) {
        VERTEX.z += .047 * sin(TIME * 1.25 + VERTEX.x * 6. + VERTEX.y * 2.12)
                    * (1. - smoothstep(.66, 2.3, VERTEX.y));
    }
    room = VERTEX;
    local_normal = NORMAL;
}

float sunbeam(vec2 p) {
    float u = p.x + p.y * .63;
    float light = exp(-.25*u*u) * (.57 + .43 * noise(vec2(u*2.7, .49*p.y)));
    float bars = smoothstep(.05, .19, abs(sin(u * 2.08 - .56)));
    return light * (.46 + .54 * bars);
}

vec3 backdrop(vec3 stone, vec2 at, float patina) {
    vec2 p = at * vec2(.39,.95);
    float clouds = noise(p + vec2(TIME*.043,0.));
    float haze = noise(2.9*p - vec2(TIME*.057,clouds));
    float filament = 1. - smoothstep(.02, .44, abs(.72*clouds + .28*haze - .6));
    vec3 base = stone * (.11 + .32*clouds);
    if (depth <= 35) {
        float shaft = noise(vec2(at.x*1.37 - .49*at.y + .12*TIME, .31*clouds));
        base += vec3(.022,.27,.26) * filament * (.16 + .63 * shaft * shaft);
    } else if (depth <= 40) {
        base += vec3(.195,.071,.31) * filament * filament * (.27 + haze);
        base += vec3(.33,.48,.76) * smoothstep(.81,.97,patina);
    } else {
        base += depth_color * (.05 + .17*filament) * smoothstep(-2.6,-.64,-at.y - 3.);
    }
    return base;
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
            float d = dot(delta,delta);
            shadow = max(shadow, .55 * exp(-d*2.65) + .45 * exp(-d*14.));
        }
        light *= 1.-.64*shadow;
        float edge = smoothstep(2.4,4.1,-room.z)+smoothstep(7.28,9.67,abs(room.x));
        light *= 1.-min(.86,edge*.86);
        vec2 p = room.xz;
        vec2 lamp = vec2(abs(p.x)-(crypt ? 2.18 : 1.26),p.y+(crypt ? 3.49 : 4.82));
        vec2 outer = vec2(abs(p.x)-(crypt ? 7.96 : 8.4),p.y+(crypt ? 3.22 : 2.17));
        float pool = exp(-.54*dot(lamp,lamp))+exp(-.5*dot(outer,outer));
        light *= .57+.23*cloud;
        light *= mix(.64,1.,smoothstep(-.043,-.009,room.y));
        float top = smoothstep(.7,.97,local_normal.y);
        if (crypt && depth <= 10) {
            float inlay = seal_floor ? seal(p)*smoothstep(.18,.62,patina)*top : 0.;
            base = mix(base,vec3(.16,.235,.21),inlay*.65);
            float wet = noise(p*vec2(3.,13.)+cloud*.68);
            float water = smoothstep(.47,.69,patina+.12*wet)*top;
            rough = mix(.81,.37,water);
            float streak = exp(-4.5*lamp.x*lamp.x)+.31*exp(-1.8*p.x*p.x);
            float ripple = smoothstep(.39,.88,wet)*streak*water*(1.-smoothstep(-2.6,2.,p.y));
            ember = vec3(.008,.087,.079)*(inlay*(.48+.15*sin(TIME*1.9-length(p)*1.6))+pool+1.42*ripple);
            light *= .94-.29*water;
        } else if (depth <= 10) {
            float growth = smoothstep(.55,.78,patina+.24*edge+.13*smoothstep(1.5,3.4,p.y));
            base = mix(base,vec3(.055,.088,.019),growth);
            float cut = fracture(p+vec2(.48,-.24))+fracture(vec2(-p.y+.16,p.x-2.25));
            // The woven runner covers cracks in the stone underneath.
            if (boss) {
                cut *= smoothstep(1.65,1.69,abs(p.x)+.034*(grain-.5));
            }
            light *= max(.065,1.+cut);
            float litter = leaves(p*2.93)*smoothstep(.33,.64,cloud+.28*edge)*top;
            base = mix(base,vec3(.23,.147,.021),litter);
            float dust = noise(p*.86+cloud*.32);
            float sun = sunbeam(p) * (.34+.66*smoothstep(.21,.68,dust));
            light *= .66+.53*dust+.64*sun;
            ember = vec3(.22,.057,.004)*pool*patina+vec3(.052,.079,.105)*sun*top*max(0.,1.+cut);
        } else {
            vec2 source = vec2(abs(p.x) - 2.14, p.y + 3.36);
            float torch = exp(-.81 * dot(source, source));
            float center = exp(-.29*p.x*p.x - .34*(p.y+3.11)*(p.y+3.11));
            float damp = smoothstep(.43,.77,patina+.09*edge);
            float bounce = (.036 * center + .069 * torch + .027 * pool) * (.5+.78*damp);
            ember = depth_color * bounce * top;
            rough = mix(.88, .53, damp);
            light *= .81 + .34 * cloud;
            if (depth >= 21 && depth <= 25) {
                base = mix(base,vec3(.042,.025,.029),.52*damp);
            }
        }
        if (portcullis) {
            float z = p.y + 3.95;
            float width = 1. + .11*z;
            float u = (p.x + .235*z)/width;
            float shadow_width = .043 + .014*z;
            float gaps = smoothstep(.036,.036 + shadow_width,abs(fract(u/.28) - .5)*.28);
            float soft = smoothstep(0.,1.,z) * (1.-smoothstep(1.,6.,z));
            float cast = soft * (1.-smoothstep(1.67,2.15,abs(u))) * top * (.57+.39*patina);
            vec3 beam = crypt ? vec3(.043,.126,.172) : vec3(.215,.12,.047);
            light *= 1. - cast * (1.-gaps) * .49;
            ember += beam * gaps * cast * (.34+.54*cloud);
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
            float glint = smoothstep(.53,.96,.49*roll+.51*lines);
            vec2 from_inlet = vec2(p.x,p.y+3.25);
            float ripples = band(sin(length(from_inlet)*11.-TIME*2.7+roll),.16);
            float wake = exp(-.45 * length(from_inlet));
            vec3 reflected = depth == 13 ? vec3(.18,.44,.16) : vec3(.09,.29,.37);
            float offset = abs(p.x) - 2.15;
            float streak = exp(-1.4*p.x*p.x)+.41*exp(-3.*offset*offset);
            float shimmer = glint*(.29+.57*streak+.43*wake)+.27*ripples*wake;
            ember += mask*reflected*shimmer;
            rough = mix(rough,.32,mask);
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
        if (depth > 10) {
            float top_face = top * (1.0 - shadow);
            float radius = length(p);
            float pulse = .74 + .22*sin(TIME*1.6-radius*3.);
            if (depth <= 15) {
                float gutter = band(abs(p.x)-2.05,.085);
                ember += depth_color*gutter*top_face*(.08+.08*sin(p.y*7.-TIME*3.));
            } else if (depth <= 20) {
                float across = abs(p.x + .17*p.y);
                float rail = abs(across - .93);
                float offset = fract(p.y * 1.34) - .5;
                float sleeper = band(offset,.13) * step(across,1.28);
                float stain = smoothstep(.32,.63,patina);
                float wood = .64 + .45*noise(vec2(across*3.,p.y*32.));
                base = mix(base,vec3(.069,.034,.018)*wood,sleeper*.93);
                base = mix(base,vec3(.034,.027,.023),band(rail,.099));
                base = mix(base,mix(vec3(.25,.165,.091),vec3(.126,.103,.087),stain),band(rail,.053));
                ember += vec3(.084,.066,.049) * band(across-.895,.008) * top_face;
                float nail = 1.-smoothstep(.008,.043,length(vec2(rail-.155,offset)));
                base = mix(base,vec3(.26,.174,.094),nail);
                rough = mix(rough,.31,band(rail,.06));
                if (depth == 18) {
                    float frost = exp(-.46*dot(p + vec2(.31,3.),p + vec2(.31,3.)));
                    ember += vec3(.016,.23,.34)*frost*top_face*(.51+patina);
                }
            } else if (depth <= 25) {
                float heat = abs(abs(p.x)-1.55-.22*fault(p.y*2.,12.)-.09*fault(p.y*12.,5.));
                ember += vec3(1.,.095,.006)*exp(-heat*17.)*patina*top_face*pulse;
            } else if (depth <= 30) {
                float x = abs(p.x) + .012*(grain-.5);
                float seam = abs(fract(p.y*1.62)-.5);
                float thread = band(abs(x-1.36) + seam*.16 - .059,.007);
                float gold = max(thread, max(band(x-1.22,.016),band(x-1.50,.028)));
                vec3 rug = mix(vec3(.112,.009,.028),vec3(.48,.23,.064),gold);
                base = mix(base,rug*(.74+.46*patina),1.-smoothstep(1.52,1.6,x));
                if (depth == 30) {
                    float shadow_path = 1. - smoothstep(.64,1.94,length(p * vec2(.8,1.05)));
                    light *= 1.-.48*shadow_path;
                }
            } else if (depth <= 35) {
                ember += depth_color*smoothstep(.57,.8,patina)*(.1+.23*edge)*pulse*top_face;
            } else if (depth <= 40) {
                float orbit = band(radius-2.58,.014)+band(length(p*vec2(.66,1.)) - 1.14,.022);
                ember += depth_color*(orbit*.16+smoothstep(.94,.99,grain)*.54)*top_face;
            } else {
                float tear = abs(p.x-.48*fault(2.*p.y,5.)-.1*fault(9.*p.y,5.));
                ember += depth_color*(exp(-tear*8.)*.5+band(abs(p.x)-2.6,.023)*.14)*pulse*top_face;
            }
            if (depth % 5 == 0) {
                vec2 q = p + vec2(0.,.205);
                float plate = (1.-smoothstep(2.21,2.29,length(q)))*top;
                float mark = medallion(q)*(.42+.58*smoothstep(.22,.61,patina));
                vec3 alloy = mix(vec3(.26,.155,.08),depth_color,.33);
                vec3 tarnish = vec3(.039,.031,.044)+depth_color*.025;
                base = mix(base,mix(tarnish,alloy,mark),plate);
                rough = mix(rough,.73-.24*mark,plate);
                metal = .29*plate;
                ember = mix(ember,alloy*(.021+.274*mark),plate);
            }
        }
        float bevel = smoothstep(.012,.06,-room.y);
        light *= 1. - .25 * bevel;
        ember *= (1.-.89*shadow) * (1.-.51*bevel);
    } else if (UV.x > .5 && UV.x < 1.5) {
        metal = .39;
        if (crypt && depth <= 10) {
            ember += base*vec3(.21,.089,.04)*patina;
            base *= vec3(1.,.64,.56);
        }
        float polish = smoothstep(.42,.86,patina);
        rough = mix(.57,.29,polish);
        light *= 1.17 + .19 * polish;
        ember += base * (.041 + .083 * max(0.,local_normal.y));
    } else {
        light *= mix(.39,1.,smoothstep(-.11,.44,room.y));
        if (UV.x > 3.5 && UV.x < 4.5) {
            float fold = sin(17.*room.x+room.y*1.23);
            light *= .91+.14*fold+.18*patina;
        }
        if (!crypt && UV.x<.5 && depth <= 10) {
            float lichen = smoothstep(.58,.79,patina+.12*local_normal.y);
            base = mix(base,vec3(.086,.113,.026),lichen*.84);
        }
    }
    float side = abs(room.x);
    if (room.z < -3.05) {
        float recess = smoothstep(2.18,3.54,side)*(1.-smoothstep(6.9,8.38,side));
        light *= mix(1.,.46,smoothstep(3.1,4.8,-room.z));
        light *= 1.-.56*recess;
        if (UV.x>13.5) {
            float dust = noise(room.xy*vec2(2.,3.)-vec2(TIME*.12,0.));
            float rays = noise(vec2(4.32*room.x - 1.67*room.y,1.26));
            float glow = (.25 + .53*dust + .34*rays) * (1. - .67*smoothstep(.62,1.91,room.y));
            ember = base * glow;
            light = 0.;
            rough = 1.;
        } else if (UV.x>12.5) {
            float banding = noise(uv * vec2(19.,5.) + 2.2*cloud);
            ember = base * (.41 + 1.22*banding + .32*patina);
            rough = .22;
        } else if (UV.x>11.5) {
            float sheet = noise(vec2(room.x*9. + .3 * pits,room.y*2.9 + TIME*1.19));
            float heat = smoothstep(.25,.89,.59*sheet+.41*patina);
            ember = mix(vec3(.54,.033,.003), vec3(2.53,.89,.054), heat);
            rough = .38;
        } else if (UV.x>10.5) {
            float facet = clamp(dot(local_normal, vec3(-.46,.59,.62)),.0,1.);
            float shimmer = pow(max(0.,cos(3.17*room.x+room.y*3.8-TIME*1.03)), 12.);
            ember = base * (.24 + .47*facet + .22*patina + .37*shimmer);
            light *= .62;
            rough = .2;
        } else if (UV.x>9.5) {
            ember = backdrop(base,room.xy,patina);
            light = 0.;
        } else if (UV.x>8.5) {
            float scroll = room.y*3.4 + TIME*2.22;
            float flow = noise(vec2(room.x*17. + cloud*.48,scroll));
            float spray = noise(vec2(room.x*31.,scroll*1.84));
            float foam = 1. - smoothstep(.03,.27,room.y);
            ember = base * (.19+.76*flow*flow+.32*spray) + vec3(.21,.36,.4)*spray*foam;
            rough = .19;
        } else if (UV.x>7.5) {
            ember = base*(.65+.36*patina+.22*sin(TIME*2.2+room.x*1.4+room.y));
        } else if (UV.x>6.5) {
            ember = vec3(1.74,.14,.009)*(.51+.36*sin(TIME*3.3+room.x*4.+room.z*17.));
        } else if (UV.x>5.5) {
            float current = noise(vec2(room.x*23.,room.y*8.+TIME*3.));
            ember = vec3(.065,.265,.36)*(.24+.92*current);
            rough = .23;
        } else if (UV.x>4.5) {
            ember = (crypt ? vec3(.022,.44,.33) : vec3(1.8,.44,.027))*(.68+.32*sin(TIME*1.9+room.x*1.6));
        }
        if (depth >= 31 && room.z < -6. && UV.x < 7.5) {
            float far = smoothstep(6., 10.8, -room.z);
            ember += (.018 + .075*far) * mix(depth_color,vec3(.18,.24,.53),.34);
            light *= .32;
        }
        if (!crypt && room.z < -4.5 && depth <= 10) {
            float mist = smoothstep(5.4,11.32,-room.z);
            ember += vec3(.058,.159,.214)*mist;
            if (room.z < -9.9) {
                ember *= .46+.61*smoothstep(2.5,4.2,-room.y)+.19*cloud;
            }
            light *= 1.-.9*mist;
        }
    }
    float frame = (1.-.78*smoothstep(7.85,9.56,side))*(1.-.75*smoothstep(1.42,3.6,room.z));
    light *= frame;
    ember *= frame;
    ALBEDO = base*light;
    EMISSION = ember;
    ROUGHNESS = rough;
    METALLIC = metal;
}
