extends RefCounted
## Use the existing ground material, including its runtime road arrays.
## Restore without changing the player road list or terrain assets.
const PAINT = preload("res://scripts/district_art/paving.gdshaderinc")
var previous: Shader
var trial: Shader
var field: Texture2D
var _sill: MeshInstance3D
var _layers: int

func bind_threshold(sill: MeshInstance3D) -> void:
	_sill = sill
	_layers = sill.layers
	if previous != null:
		sill.layers = 0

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
	# The old cross-street reaches 0.62 m past the compact shader boundary.
	var fixed_lanes := """if (abs(xz.x)<127. && xz.y> -89.0 && xz.y<87.) {
		for (int i = 0; i < 9; i++) {
			dpave = min(dpave, box_dist(xz, civic_lanes[i]));
		}
	}"""
	var output := "ROUGHNESS = 1.0;"
	for marker in [entry, starts, stops, overview, gate, apron, fixed_lanes, output]:
		if source.count(marker)!=1:
			push_warning("District paving skipped on incompatible ground shader. Marker: "+marker)
			return false
	# The interior branch fully replaces the displaced fixed lanes and doorsteps.
	# The stock road, water, distant landscape and quarry still render outside.
	source = source.replace(fixed_lanes, "")
	source = source.replace(entry, "#include \"%s\"\n%s"%[PAINT.resource_path,entry])
	source = source.replace(starts,"""float district_rough = 1.0;
	float district_level = 0.0;
	vec2 edge_depth = max(quarter_gates.xw - xz, xz - quarter_gates.yz);
	bool in_quarter = abs(xz.x) < 125.0 && abs(xz.y) < 116.0
		&& (min(abs(xz.x),abs(xz.y)) >= 27.0 || max(edge_depth.x,edge_depth.y) < 6.0);
	float extra_lane = -1e9;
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
		for (int i = """+str(FortressLayout3D.ROADS.size())+"""; i < road_count; i++) {
			float inset = road_w[i] - seg_dist(xz,roads[i].xy,roads[i].zw);
			if (vill > .5 || road_paved[i] > .5) {
				extra_lane = max(extra_lane,inset);
			} else {
				ddirt = min(ddirt,-inset);
			}
		}
	} else {
	"""+begin)
	source=source.replace(stops,"}\n\t"+stops)
	source=source.replace(overview,"if (!in_quarter && village_overview_detail && vill > 0.0)")
	# Merge the street and gate footprints before drawing the stone once.
	source=source.replace(gate,"if (in_quarter || max(abs(xz.x),abs(xz.y)) > 81.")
	source=source.replace(apron,"""col = quarter_paint(xz,col,mid,edge,big,dapron,extra_lane,in_quarter,district_rough,district_level);
		if (in_quarter && ddirt < 1.4 && dapron > .30 && sx >= stream_half) {
			float mask = 1.0 - smoothstep(-.65,.75,ddirt+(edge-.5)*1.6);
			vec3 track = use_tex > .5 ? texture(tex_road,xz/38.).rgb : mix(c_dirt,c_dirt_light,mid*.4);
			col = mix(col,track,mask);
		}""")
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
	var gates := FortressLayout3D.TOWN_GATES
	material.set_shader_parameter("quarter_gates", Vector4(gates[0].x, gates[1].x, gates[2].y, gates[3].y) * FortressLayout3D.DISTRICT_SPACING)
	# The sill is still inside the same gate attack box. Suppress only its draw.
	if is_instance_valid(_sill):
		_sill.layers = 0
	return true

func restore(material: ShaderMaterial) -> void:
	if previous == null:
		return
	if is_instance_valid(_sill):
		_sill.layers = _layers
	material.shader = previous
	previous = null
	trial = null
	field = null
