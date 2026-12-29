extends RefCounted
## Use the existing ground material, including its runtime road arrays.
## Restore without changing the player road list or terrain assets.
const PAINT = preload("res://scripts/district_art/paving.gdshaderinc")
var previous: Shader
var trial: Shader
var field: Texture2D

func attach(material: ShaderMaterial, base: Shader, lanes: RefCounted) -> bool:
	if previous != null or base == null:
		return false
	var source := base.code
	var entry := "void fragment(){"
	var starts := "float ddirt = 1e9;"
	var stops := "vec2 d = (xz - center) / radius;"
	var overview := "if (village_overview_detail && vill > 0.0)"
	var gate := "if (max(abs(xz.x),abs(xz.y)) > 109."
	var apron := "col = gate_apron(xz, col, edge, mid);"
	var output := "ROUGHNESS = 1.0;"
	for marker in [entry, starts, stops, overview, gate, apron, output]:
		if source.count(marker)!=1:
			push_warning("District paving skipped on incompatible ground shader. Marker: "+marker)
			return false
	# The interior branch fully replaces the displaced fixed lanes and doorsteps.
	# The stock road, water, distant landscape and quarry still render outside.
	source = source.replace(entry, "#include \"%s\"\n%s"%[PAINT.resource_path,entry])
	source = source.replace(starts,"""float district_rough = 1.0;
	float district_level = 0.0;
	bool in_quarter = abs(xz.x) < 125.0 && abs(xz.y) < 116.0;
	"""+starts)
	var begin := "for (int i = 0; i < road_count; i++) {"
	var mouth := "float dplaza = length(xz - plaza.xy) - plaza.z;"
	var edge := "float dapron = 1e9;"
	if source.count(begin)!=1 or source.count(mouth)!=1 or source.count(edge)!=1:
		return false
	source=source.replace(mouth,"").replace(edge,"")
	source=source.replace(begin,mouth+"\n\t"+edge+"""
	if (in_quarter) {
		for (int i=0; i<apron_count; i++) {
			dapron=min(dapron,box_dist(xz,aprons[i]));
		}
		// GroundTiles3D appends user roads after the fixed town road list.
		// The village in the base shader paves both kinds of internal roads.
		float extra_lane = -1e9;
		for (int i = """+str(FortressLayout3D.ROADS.size())+"""; i < road_count; i++) {
			float inset = road_w[i] - seg_dist(xz,roads[i].xy,roads[i].zw);
			if (vill > .5 || road_paved[i] > .5) {
				extra_lane = max(extra_lane,inset);
			} else {
				ddirt = min(ddirt,-inset);
			}
		}
		col = quarter_paint(xz,col,mid,edge,big,dapron,extra_lane,district_rough,district_level);
		if (ddirt < 1.4 && dapron > .30 && sx >= stream_half) {
			float mask = 1.0 - smoothstep(-.65,.75,ddirt+(edge-.5)*1.6);
			vec3 track = use_tex > .5 ? texture(tex_road,xz/38.).rgb : mix(c_dirt,c_dirt_light,mid*.4);
			col = mix(col,track,mask);
		}
	} else {
	"""+begin)
	source=source.replace(stops,"}\n\t"+stops)
	source=source.replace(overview,"if (!in_quarter && village_overview_detail && vill > 0.0)")
	source=source.replace(gate,"if (max(abs(xz.x),abs(xz.y)) > 81.")
	source=source.replace(apron,"""vec2 offset = abs(xz.x)>abs(xz.y) ?
			vec2(xz.x<0.?-27.18:28.42,0.) : vec2(0.,xz.y<0.?-25.96:27.18);
		col = gate_apron(xz+offset, col, edge, mid);""")
	source=source.replace(output,"ROUGHNESS = district_rough;")
	source=source.replace("if (village_overview_detail) {\n\t\tNORMAL =", "if (in_quarter) {\n\t\tNORMAL = village_relief_normal(VERTEX,NORMAL,district_level);\n\t} else if (village_overview_detail) {\n\t\tNORMAL =")
	trial = Shader.new()
	trial.code = source
	if trial.get_shader_uniform_list().size() < 20:
		return false
	previous = material.shader
	field = lanes.bake()
	material.shader = trial
	material.set_shader_parameter("quarter_distances",field)
	return true

func restore(material: ShaderMaterial) -> void:
	if previous == null:
		return
	material.shader = previous
	previous = null
	trial = null
	field = null
