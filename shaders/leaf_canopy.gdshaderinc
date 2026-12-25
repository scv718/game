// Row = size within the species. Choose a silhouette once per tree, not per
// camera or frame. A negative row is the original single-texture fallback.
uniform sampler2D foliage : source_color, filter_nearest_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float atlas_row = -1.0;

varying flat vec2 frame_cell;
varying flat vec3 leaf_tone;
varying flat float grove_tone;
varying flat float snow_cover;

float tree_hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(.1031,.1030,.0973));
	q += dot(q, q.yxz+33.33);
	return fract((q.x+q.y)*q.z);
}

void vertex() {
	vec3 extent = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 origin = MODEL_MATRIX[3].xyz;
	float seed = tree_hash(floor(origin.xz*2.));
	float growth = tree_hash(floor(origin.zx*3.)+vec2(.3,5.));
	float grove = tree_hash(floor(origin.xz*.045));
	leaf_tone = vec3(1.);
	grove_tone = grove;
	snow_cover = 0.;
	frame_cell = vec2(floor(seed*8.), atlas_row);
	if (atlas_row >= 0.) {
		extent.x *= .895 + .17*growth;
		float sunlight = .87 + .15*grove + .11*growth;
		leaf_tone = mix(vec3(.82,1.035,1.025), vec3(1.105,1.045,.79), grove) * sunlight;
	}
#ifdef FROSTED_BRANCHES
	float cold = smoothstep(688.,1120.,-origin.z);
	float altitude = smoothstep(96.-cold*42.,138.-cold*38.,origin.y+(grove-.5)*26.);
	snow_cover = altitude * (.63+.31*growth);
#endif
	mat4 billboard = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(origin,1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * billboard;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	float gust = sin(TIME*1.23 + dot(origin.xz,vec2(.07,.04))) +
		.31*sin(TIME*2.17+origin.z*.19+seed);
	VERTEX.x += .019*gust*pow(1.-UV.y,2.);
	VERTEX *= extent;
	// Give sloping terrain the depth of an upright tree. This changes depth
	// alone in the orthographic camera, with the trunk anchored to the soil.
	VERTEX.z += max(0., VERTEX.y) * smoothstep(.12, 1.2, origin.y) * .91;
}

void fragment() {
	vec4 leaf;
	if (atlas_row < 0.) {
		leaf = texture(foliage, UV);
	} else {
		// Keep the mip footprint within one cell even in the widest overview.
		float level = clamp(log2(max(fwidth(UV.y)*128.,.3))-.32,0.,4.);
		leaf = textureLod(foliage, (UV+frame_cell) / vec2(8.,6.), level);
	}
	vec3 rgb = leaf.rgb * tint.rgb * leaf_tone;
	float foliage_mask = smoothstep(.015,.12,leaf.g-max(leaf.r*.94,leaf.b*.86));
	float crown_layer = floor(clamp((1.-UV.y)*5.,0.,4.))/4.;
	float layer_light = clamp(.14+.61*grove_tone+.25*crown_layer,0.,1.);
	vec3 layered_tone = mix(vec3(.72,.99,.96),vec3(1.13,1.105,.69),layer_light);
	rgb = mix(rgb,rgb*layered_tone,foliage_mask*.68);
#ifdef FROSTED_BRANCHES
	float tip = smoothstep(.072,.23,leaf.g)*smoothstep(.01,.05,leaf.g-leaf.r*.86);
	float dust = snow_cover * tip * (1.-smoothstep(.65,.96,UV.y));
	rgb = mix(rgb, vec3(.51,.605,.63), dust);
#endif
	ALBEDO = rgb;
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = .45;
	ROUGHNESS = 1.;
}
