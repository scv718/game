// UV0 and original pigment are shared by live rigs, the inn, the yard and the ledger.
// Four data weights: painted skin, hair, steel, bronze. The remaining field is cloth/leather.
shader_type spatial;
render_mode specular_schlick_ggx;

uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec4 tint : source_color = vec4(1.);
uniform sampler2D layers : filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform bool mapped = false;
uniform float equipment = 0.;
uniform vec4 dye : source_color = vec4(1.);
uniform vec2 swatch = vec2(-1.);
uniform float ground_value = 0.;
uniform bool neck = false;
uniform bool indoor = false;
uniform bool portrait = false;
uniform float flash = 0.;
uniform float aegis = 0.;

uniform vec3 cloth_key = vec3(0.);
uniform vec3 cloth_shift = vec3(0.);
uniform vec3 hair_key = vec3(0.);
uniform vec3 hair_shift = vec3(0.);
uniform float blade_start = 0.;
varying vec2 blade_coord;
varying vec2 blade;
varying vec4 response;
const vec3 LUMA = vec3(.2126,.7152,.0722);

// Sample the existing blade coordinate, without moving the vertex or its normal.
void vertex() {
	blade_coord=vec2(0.);
	if (blade_start>0.) {
		float span=abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y*length(MODEL_MATRIX[1].xyz);
		float pixel=2.*abs((PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.)).w)/max(span,.001);
		blade_coord=vec2(VERTEX.y,smoothstep(.0036,.009,pixel));
	}
}

// Follow painted shadows of the selected dye. Fade before crossing into other trims.
float dye_weight(vec3 p, float v, vec3 key) {
	float l = dot(key,LUMA);
	vec3 d = (p-v)-(key-l);
	float hue = 1.-smoothstep(.033,.089,length(d));
	float value = 1.-smoothstep(.110,.230,abs(v-l));
	return hue*value*clamp(.63+.37*v/max(l,.08),.60,1.24);
}

void fragment() {
	vec3 pigment = texture(tex, UV).rgb * tint.rgb;
	vec4 w = mapped ? texture(layers, UV) : vec4(0.);
	float skin = neck ? 1. : w.r;
	float hair = w.g;
	float iron = w.b;
	float bronze = w.a;
	vec3 p = sqrt(max(pigment,vec3(0.)));
	float v = dot(p,LUMA);
	float sat = max(p.r,max(p.g,p.b))-min(p.r,min(p.g,p.b));
	float rest = 1.-clamp(hair+skin,0.,1.);
	float hide = smoothstep(.025,.135,p.r-p.b)*(1.-smoothstep(.24,.48,p.r-p.g))*(1.-smoothstep(.38,.68,v))*rest;
	if (equipment>0.) {
		// Retain the heraldry, bow stave and coloured crystals. Only yellow fittings are patinated.
		bronze = smoothstep(.10,.245,p.r-p.b)*smoothstep(.054,.14,p.g-p.b)*smoothstep(.32,.59,v);
		iron = equipment*(1.-bronze)*smoothstep(.10,.37,v)*(1.-smoothstep(.069,.196,sat))*(1.-smoothstep(.035,.11,p.r-p.b));
	}
	float metal = min(iron+bronze,1.);
	vec3 base = mix(vec3(v),p,.865+.17*smoothstep(.09,.32,sat));
	base = (base*vec3(.90,.892,.868)+vec3(.019,.014,.013))*(1.-.154*smoothstep(.595,.97,v));
	vec3 suede = p*vec3(.84,.739,.65)+vec3(.038,.025,.018);
	base = mix(base,suede,hide*.84);
	base = mix(base,p*vec3(.897,.876,.855)+vec3(.015,.012,.012),hair);
	// All original face strokes and specular dots are sampled directly, free from grain and colour masking.
	base = mix(base,p,skin);
	vec3 steel = vec3(.438,.444,.451)+(v-.493)*.675 + (p-v)*.29;
	base = mix(base,steel,iron);
	base = mix(base,vec3(.428,.297,.182)+(v-.686)*.579,bronze);
	if (swatch.x>=0.) {
		hide=swatch.x;
		metal=swatch.y;
		base=sqrt(dye.rgb);
		if (ground_value>0.) base += (v-ground_value)*.9;
	}
	if (cloth_key.g>0.) base+=cloth_shift*dye_weight(p,v,cloth_key)*rest;
	if (hair_key.g>0.) base+=hair_shift*dye_weight(p,v,hair_key)*hair*(1.-skin);
	blade=vec2(0.);
	if (blade_start>0.) {
		// Filter the bevel highlight before the thin edge and its dark side average to grey.
		float bevel=mix(smoothstep(.38,.53,v),.985,blade_coord.y);
		blade=vec2(smoothstep(blade_start,blade_start+.008,blade_coord.x),bevel);
	}
	vec4 tooth=texture(grain,UV*(float(textureSize(tex,0).x)/256.))-.5;
	float fibers=mix(tooth.r,tooth.g,hide);
	float texture_energy=mix(fibers*.064,tooth.b*.086+tooth.a*.158,metal);
	base+=texture_energy*(1.-skin)*mix(1.,.39,hair);
	base=max(base,vec3(.009));
	float rough=mix(mix(.91,.704,hide),.594,hair);
	rough=mix(rough,.802,skin);
	rough=mix(rough,.439+.095*bronze,metal);
	ROUGHNESS=clamp(rough+tooth.b*.061*(1.-skin)-tooth.a*.12*metal,.315,.98);
	SPECULAR=.29;
	ALBEDO=min(base*base,vec3(1.));
	float facing=clamp(dot(NORMAL,VIEW),0.,1.);
	float grazing=1.-facing;
	float guard=aegis*smoothstep(.21,.74,grazing*grazing);
	response=vec4(skin,hair,metal,grazing);
	// These terms are reserved for presentation lighting and the existing combat signals.
	// Normal outdoor night light is accumulated in light(), not baked into pigment.
	vec3 bounce=vec3(0.);
	if (portrait) {
		float key=clamp(.5+.5*dot(NORMAL,normalize(vec3(-.42,.68,.66))),0.,1.);
		float shine=pow(key,23.);
		bounce=ALBEDO*mix(vec3(.56,.59,.71),vec3(1.35,1.19,1.04),key)+metal*shine*.34;
		ALBEDO*=.08;
	} else if (indoor) {
		bounce=ALBEDO*vec3(.21,.16,.13)*(.85+skin*.79);
	}
	ALBEDO*=(1.-guard)*(1.-flash);
	EMISSION=mix(mix(bounce,vec3(.73,.88,1.),guard),vec3(.9,.15,.1),flash);
}

void light() {
	float skin=response.r;
	float hair=response.g;
	float metal=response.b;
	float edge=response.a;
	float nl=dot(NORMAL,LIGHT);
	float wrap=.076+.29*skin+.051*hair;
	float incidence=max(0.,(nl+wrap)/(1.+wrap));
	vec3 radiance=LIGHT_COLOR*(1./PI);
	float visibility=ATTENUATION;
	float moon=0.;
	if (LIGHT_IS_DIRECTIONAL) {
		// Transition with the actual key light, including dusk, shade and viewports with no game clock.
		moon=smoothstep(.23,.5,1.-LIGHT_COLOR.r/max(LIGHT_COLOR.b,.0001))*(indoor?0.:1.);
		float pale=smoothstep(.09,.72,dot(ALBEDO,LUMA));
		visibility=mix(visibility,1.,.43*skin);
		float soft=mix(.495+.39*incidence,.271+.139*incidence,pale);
		incidence=mix(incidence,soft,(.88+.07*pale)*skin*(1.-moon));
		incidence*=1.-.19*hair*(1.-moon);
	}
	if (!LIGHT_IS_DIRECTIONAL && !indoor) radiance*=vec3(1.65,1.41,1.18);
	float facet=LIGHT_IS_DIRECTIONAL ? blade.x*(1.-moon) : 0.;
	incidence*=1.-.75*facet*(1.-blade.y);
	DIFFUSE_LIGHT+=radiance*incidence*visibility*(1.-metal*.31);
	// Normalised reflection lobe. Coarser cloth has a broad weak response; iron and leather reflect local flames.
	vec3 h=normalize(VIEW+LIGHT);
	float nh=max(dot(NORMAL,h),0.);
	float r2=ROUGHNESS*ROUGHNESS;
	float a2=r2*r2;
	float f=(nh*a2-nh)*nh+1.;
	float gloss=a2/max(.001,f*f)*max(nl,0.)/(1.55+2.35*max(nl,0.));
	float shine=mix(.023+.015*hair,.177,metal)*(1.-.76*skin);
	vec3 highlight=radiance*gloss*shine*visibility;
	if (facet>0.) {
		// A cool polished bevel. Only sunlight contributes, with the usual shadow attenuation.
		float exposed=dot(ALBEDO*radiance*(incidence*(1.-metal*.31))+highlight,LUMA);
		float reflectance=clamp(.82-exposed,0.,.64);
		highlight+=facet*blade.y*radiance*visibility*vec3(.58,.73,.92)*reflectance*(.81+.19*nh);
	}
	if (moon>0.) {
		// A soft exposure floor plus a grazing blue rim. No expanded silhouette or second pass.
		float dark=1.-smoothstep(.011,.141,dot(ALBEDO,LUMA));
		float silver=smoothstep(.407,.935,edge);
		float lightness=(.89+.39*skin+.174*metal)*(1.-.555*dark);
		vec3 colour=max(ALBEDO-vec3(dot(ALBEDO,LUMA)),vec3(0.));
		DIFFUSE_LIGHT+=(vec3(.254,.232,.182)+colour*vec3(.32,.236,.162))*moon*lightness;
		highlight+=moon*(vec3(.0009,.0018,.0033)*dark+vec3(.072,.121,.188)*silver*(1.-.125*dark));
	}
	SPECULAR_LIGHT+=highlight*(1.-flash);
}
