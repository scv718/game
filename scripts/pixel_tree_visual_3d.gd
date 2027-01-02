extends RefCounted

## Kept at the existing resource path for tree scenes, town scatter and ambience.
## Species are full-size meshes. Only the distant woodland uses a crown atlas.
const Palette := preload("res://scripts/countryside/landscape_materials.gd")
const WIND := Palette.DISTANT
const WINTER := Palette.DISTANT
const KINDS := [&"Fir2", &"Fir0", &"Fir1", &"Beech0", &"Birch", &"ElderOak"]


static func species_at(world_z: float) -> int:
	return 0 if world_z < 0.0 else 3


static func palette(owner: Node) -> Palette:
	if owner.is_inside_tree():
		var landscape := owner.get_tree().get_first_node_in_group("natural_world_3d")
		if landscape and landscape.get("materials") is Palette:
			return landscape.materials
		# Stand-alone farm and logging scenes have no terrain node. Share their
		# light materials per scene rather than constructing one per crop.
		var local := owner.get_tree().current_scene
		if local:
			if not local.has_meta("field_materials"):
				local.set_meta("field_materials", Palette.new(false))
			return local.get_meta("field_materials")
	return Palette.new(false)


static func mesh_for(variant: int, ash := false) -> ArrayMesh:
	if ash:
		return load(Palette.ROOT + "stones.res").get_meta("wild")["Deadwood" + str(posmod(variant, 6))]
	return load(Palette.ROOT + "woodland.res").get_meta("plants")[KINDS[posmod(variant, KINDS.size())]]


static func add_batch(parent: Node3D, transforms: Array, variant: int, ash := false) -> void:
	if transforms.is_empty():
		return
	var art := palette(parent)
	var shape := mesh_for(variant, ash)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = shape
	batch.instance_count = transforms.size()
	var height := shape.get_aabb().end.y
	for i in transforms.size():
		var xf: Transform3D = transforms[i]
		xf.basis = xf.basis.rotated(Vector3.UP, float(posmod(hash(xf.origin), 6283)) * .001).scaled(Vector3.ONE / height)
		batch.set_instance_transform(i, xf)
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = art.woodwork if ash else art.foliage
	parent.add_child(node)
