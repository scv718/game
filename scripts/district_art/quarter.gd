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
