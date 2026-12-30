extends Node3D
## Street fixtures, garden clearances and building surfaces.
## Does not create or move buildings, interactables, colliders or player roads.
const LanePlan = preload("res://scripts/district_art/lanes.gd")
const Paving = preload("res://scripts/district_art/paving.gd")
const Facades = preload("res://scripts/district_art/facades.gd")
const Goods = preload("res://scripts/district_art/street_goods.gd")
var lanes := LanePlan.new()
var paving := Paving.new()
var facades := Facades.new()
var fixtures: Array[Dictionary] = []
var _surface: ShaderMaterial
var _loaded := false
var _finished := false

var _batches: Array[Dictionary] = []
var _beds: Node
var covered: Array[String] = []

func dress_streets(ground:Node, base_shader:Shader) -> bool:
	if _loaded or not is_inside_tree():
		return false
	_surface = ground._material
	if not paving.attach(_surface,base_shader,lanes):
		return false

	var shared := ShaderMaterial.new()
	shared.shader = Goods.CLOTH
	for section in ["Market","Homes","Watch","Smith"]:
		var builder = Goods.new()
		builder.furnish(self,section,shared)
		var node:=get_child(-1) as MeshInstance3D
		_batches.append({"node":node,"original":node.mesh,"items":builder.bounds,"masked":0})
		for entry in builder.bounds:
			fixtures.append(entry)
	_beds=ground._gardens
	_shade_steps()
	_loaded = true
	_beds.refreshed.connect(_refresh_fixtures)
	_beds.request_refresh()
	return true

func dress_buildings(nodes:Array, original_meshes:Dictionary) -> int:
	if _finished:
		return 0
	_finished = true
	return facades.attach(nodes,original_meshes)

func _refresh_fixtures() -> void:
	var box:=BoxShape3D.new()
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=box
	query.collision_mask=CollisionLayers3D.MASK_PLACEMENT_BLOCKERS
	query.collide_with_areas=true
	var space:=get_world_3d().direct_space_state
	covered.clear()
	for group in _batches:
		var mask:=0
		for i in group.items.size():
			var entry:Dictionary=group.items[i]
			var plot:Rect2=entry.rect
			var pos:=plot.get_center()
			box.size=Vector3(plot.size.x,3.5,plot.size.y)
			query.transform=Transform3D(Basis.IDENTITY,Vector3(pos.x,1.7,pos.y))
			if _beds.on_player_road(plot) or not space.intersect_shape(query,1).is_empty():
				mask|=1<<i
				covered.append(entry.id)
		if group.masked!=mask:
			_show_subset(group,mask)

# Keep the original four draw groups. Only changed groups need a new index list.
func _show_subset(group:Dictionary,mask:int) -> void:
	group.masked=mask
	var node:MeshInstance3D=group.node
	var source:ArrayMesh=group.original
	node.visible=true
	if mask==0:
		node.mesh=source
		return
	var indices:=PackedInt32Array()
	var first:=0
	for i in group.items.size():
		var end:=first+int(group.items[i].triangles)*3
		if (mask & (1<<i))==0:
			for j in range(first,end):indices.append(j)
		first=end
	if indices.is_empty():
		node.visible=false
		return
	var arrays:=source.surface_get_arrays(0)
	arrays[Mesh.ARRAY_INDEX]=indices
	var visible_mesh:=ArrayMesh.new()
	visible_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	visible_mesh.surface_set_material(0,source.surface_get_material(0))
	node.mesh=visible_mesh

# These short, raised entrance steps are baked into seven garden props, not
# the road plane. Keep the joints, silhouettes and shadow geometry intact.
# Only exposed, horizontal cap stones change. Heights are in millimetres.
const STOOPS := {
	"Summer Hall": [79,81], "Exchange": [93,96], "Gallery": [91],
	"Arbor": [61], "Armour Court": [69], "Fruit Court": [73], "Belvedere": [58]
}

func _shade_steps() -> void:
	var dressed := {}
	for plot in _beds.get_children():
		if not plot is MultiMeshInstance3D:
			continue
		var batch: MultiMesh = plot.multimesh
		var source := batch.mesh as ArrayMesh
		if source == null or not STOOPS.has(source.resource_name):
			continue
		if not dressed.has(source):
			dressed[source] = _dress_steps(source, STOOPS[source.resource_name])
		batch.mesh = dressed[source]

func _dress_steps(source: ArrayMesh, levels: Array) -> ArrayMesh:
	# Each terrace is a continuous run of four-vertex caps above one mortar bed.
	# If a replacement asset has different attributes, preserve the whole asset.
	if source.get_surface_count() == 0:
		return source
	var attrs := source.surface_get_arrays(0)
	if attrs[Mesh.ARRAY_COLOR] == null or attrs[Mesh.ARRAY_NORMAL] == null:
		return source
	var points: PackedVector3Array = attrs[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = attrs[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = attrs[Mesh.ARRAY_COLOR]
	if RenderingServer.mesh_surface_get_format_attribute_stride(source.surface_get_format(0),points.size()) != 4:
		return source
	var result := source.duplicate() as ArrayMesh
	var i := 0
	while i < points.size():
		if normals[i].y < .999 or not levels.has(roundi(points[i].y*1000.)):
			i += 1
			continue
		var lo := points[i]
		var hi := lo
		var end := i+1
		while end < points.size() and absf(points[end].y-points[i].y)<.00005 and normals[end].y>.999:
			lo = lo.min(points[end])
			hi = hi.max(points[end])
			end += 1
		if end-i >= 16 and (end-i)%4 == 0:
			var rgba := PackedByteArray()
			for j in range(i,end,4):
				var center := (points[j]+points[j+1]+points[j+2]+points[j+3])*.25
				var reach := (points[j]-center).abs()
				var edge := (hi-center).min(center-lo) - reach
				var stone := colors[j].lerp(Color(.482,.429,.355),.50)
				if minf(edge.x,edge.z)<.045:
					stone *= Color(.875,.89,.91)
				for k in 4:
					rgba.append_array(PackedByteArray([stone.r8,stone.g8,stone.b8,colors[j+k].a8]))
			result.surface_update_attribute_region(0,4*i,rgba)
		i = end
	return result
