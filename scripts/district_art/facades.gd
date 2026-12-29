extends RefCounted
## Material masks for the original vertex-painted Capital meshes. Only the
## artist's base surface is tagged. Lit windows, signs, spill and smoke are left alone.
const COAT = preload("res://scripts/district_art/facade.gdshader")
enum { ORIGINAL, STONE, TIMBER, BRASS, STEEL, LIME, PAVERS, CLAY, SLATE, COPPER, SAND, BRICK }
const SAMPLES := ["arcade","home0","home1","home2","home3","home4","home5","drill_ground","blacksmith"]
const SIZES := [20362,9291,9012,10932,8842,10431,10370,21877,11604]
const SWATCHES := {
	CLAY: [0xb64644,0x8c2d44,0x9c3443,0x902e39,0x70253a,0x812933,0x963049,0x942f3b,0xaa4240,0x892c36,
			0xc1633f,0x9c4835,0x913531,0xb05836,0xad523a,0xad4b31,0xb8573e,0xa95737,0xb4553c,
			0xa85525,0xcb8737,0xcd9044,0xbb7433,0xae6528,0xc37c2e,0xb7813d,0xb57931,0xa1642c],
	SLATE: [0x494a62,0x393951,0x404965,0x34374f,0x404461,0x3c3f57,0x3e4053,0x4b5368,0x43485e,
			0x333950,0x323447,0x434559,0x305e82,0x285773,0x1d4664,0x27537a],
	COPPER: [0x21756c,0x135252,0x27716a,0x206360,0x1b5860,0x2f7776],
	LIME: [0xd39f71,0xaec0b4,0xdbb98d,0xd2b690,0xe2b38a,0xc69870,0xc79461,0xd2af84,0xd5b181,0xdbbc92,0xebce9e],
	STONE: [0x88736a,0x766773,0x514759,0x747b86,0x737384,0x62697f,0x697587,0xa18a7b,0xb3a48d,0xbaa68f,0x978575,0x897970,0x676d80],
	TIMBER: [0x432737,0x89523a,0xc28b58,0x683933,0x70392d,0x553437,0x433439,0x514143,0x724234,0x603735,0x80503e,0xae763f,0x794433,0x693837],
	BRASS: [0xd48b39,0x975327,0xf2b950,0xe3b764,0xd0a055,0xbc8441,0xc78a32,0xffd991],
	STEEL: [0x20263b,0x394051],
	BRICK: [0x814437,0x974b3b,0xa34d3a,0x8e493a,0xa95642]
}
var tagged: Dictionary = {}
var _groups := {}
var _backup: Array = []
var _material: ShaderMaterial

func _init() -> void:
	for kind in SWATCHES:
		for source in SWATCHES[kind]:
			_groups[source]=kind
	_material=ShaderMaterial.new()
	_material.shader=COAT

# Membership is decided by source swatch for a whole face, never by clipping
# a vertex at a given roof height. Small, chamfered objects retain their full tint.
func _classify(model:String, rgb:int, first:int) -> int:
	if model=="drill_ground":
		if first<3600 and rgb not in [0xdfb883,0xe3b764]:
			return SAND
		if first>=3820 and first<7772:
			return PAVERS
	elif (model=="arcade" and first<1692) or (model=="blacksmith" and first<372):
		return PAVERS
	var slot:int=_groups.get(rgb,ORIGINAL)
	# The market's burgundy awning uses the same dye as the high clay tiles.
	# Porch canopies and chimney pots are separate from the residential roof.
	if slot in [CLAY,SLATE,COPPER]:
		if model=="arcade" and slot==CLAY:
			return ORIGINAL
		if model.begins_with("home") and first<6200:
			return ORIGINAL
		if ((model=="home0" and first>=9151) or (model=="home1" and first>=8872)
				or (model=="home5" and first>=10230)):
			return BRICK
	if slot==BRICK and model!="blacksmith":
		return TIMBER
	if slot==STEEL and model.begins_with("home") and rgb==0x394051:
		return STONE
	return slot

func attach(nodes: Array, sources: Dictionary) -> int:
	var table:={}
	for building in nodes:
		for visual:MeshInstance3D in building.find_children("*","MeshInstance3D",true,false):
			if not visual.is_visible_in_tree() or not visual.mesh is ArrayMesh:
				continue
			var input:ArrayMesh=sources.get(visual,visual.mesh)
			if not input.resource_path.begins_with("res://assets/production/capital/"):
				continue
			var id:=input.resource_path.get_file().get_basename()
			if id not in SAMPLES:
				continue
			if not table.has(id):
				table[id]=_prepare(id,input)
			if table[id]==null:
				continue
			var surface:=input.surface_find_by_name("base")
			_backup.append([visual,visual.mesh,surface,visual.get_surface_override_material(surface)])
			visual.mesh=table[id]
			visual.set_surface_override_material(surface,_material)
	return _backup.size()

func _prepare(id:String, source:ArrayMesh) -> ArrayMesh:
	var base:=source.surface_find_by_name("base")
	if base<0 or source.surface_get_array_len(base)!=SIZES[SAMPLES.find(id)]:
		push_warning("Quarter: mesh changed for "+id+"; keeping source.")
		return null
	var made:=ArrayMesh.new()
	var audit:={}
	for surface in source.get_surface_count():
		var arrays:=source.surface_get_arrays(surface)
		if surface==base:
			var colors:PackedColorArray=arrays[Mesh.ARRAY_COLOR]
			var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
			var tags:=PackedVector2Array()
			var coords:=PackedVector2Array()
			coords.resize(colors.size())
			coords.fill(Vector2(.5,.5))
			var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
			var mapped:=0
			if arrays[Mesh.ARRAY_TEX_UV2]!=null or colors.size()!=arrays[Mesh.ARRAY_VERTEX].size():
				push_warning("Quarter: incompatible vertex data "+id)
				return null
			tags.resize(colors.size())
			var count:=0
			var conflict:=0
			var kind:int
			for i in range(0,indices.size(),3):
				var a:=indices[i]
				var b:=indices[i+1]
				var c:=indices[i+2]
				var rgb:=colors[a].to_rgba32()>>8
				kind=_classify(id,rgb,mini(a,mini(b,c)))
				var info:=Vector2(float(kind),float(SAMPLES.find(id)+1))
				if (kind in [CLAY,SLATE,COPPER,PAVERS,TIMBER,BRASS,STEEL]
						and i+5<indices.size() and b==a+2 and c==a+1 and indices[i+3]==a
						and indices[i+4]==a+3 and indices[i+5]==b):
					_quad_uv(coords,vertices,normals[a],a,kind)
					mapped+=1
				tags[a]=info
				tags[b]=info
				tags[c]=info
				audit[kind]=audit.get(kind,0)+1
				count+=1
			for i in range(0,indices.size(),3):
				if tags[indices[i]]!=tags[indices[i+1]] or tags[indices[i]]!=tags[indices[i+2]]:
					conflict+=1
			if conflict>0:
				push_warning("Quarter: mixed face tags for "+id+": "+str(conflict))
				return null
			arrays[Mesh.ARRAY_TEX_UV2]=tags
			arrays[Mesh.ARRAY_TEX_UV]=coords
			tagged[id]={"faces":count,"mapped":mapped,"groups":audit,"mixed":conflict}
		made.add_surface_from_arrays(source.surface_get_primitive_type(surface),arrays)
		made.surface_set_material(surface,source.surface_get_material(surface))
		made.surface_set_name(surface,source.surface_get_name(surface))
	made.custom_aabb=source.custom_aabb
	return made

# Map the original two triangles as one face. No diagonal seams and no
# arbitrary cuts across the painted shingles. Tiny irregular triangles stay flat.
func _quad_uv(coords:PackedVector2Array, v:PackedVector3Array, normal:Vector3, first:int, kind:int) -> void:
	var right:=Vector3.FORWARD if absf(normal.x)>absf(normal.z) else Vector3.RIGHT
	var up:=Vector3.UP
	if absf(normal.y)>.92 or kind not in [CLAY,SLATE,COPPER]:
		right=(v[first+1]-v[first]).normalized()
		up=(v[first+3]-v[first]).normalized()
	elif absf(normal.x)>.05 and absf(normal.z)>.05:
		right=normal.cross(Vector3.UP).normalized()
	var low:=Vector2.INF
	var high:=-Vector2.INF
	for j in range(first,first+4):
		var point:=Vector2(v[j].dot(right),v[j].dot(up))
		low=low.min(point)
		high=high.max(point)
		coords[j]=point
	var extent:=(high-low).max(Vector2.ONE*.0001)
	for j in range(first,first+4):
		coords[j]=(coords[j]-low)/extent

func restore() -> void:
	for rec in _backup:
		if is_instance_valid(rec[0]):
			rec[0].mesh=rec[1]
			rec[0].set_surface_override_material(rec[2],rec[3])
	_backup.clear()
	tagged.clear()
