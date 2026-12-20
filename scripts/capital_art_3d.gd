extends RefCounted

## World-space models for the town. Keep the imported transforms and collision
## at the root so construction, selection and the walkable footprint stay aligned.
const CASTERS := &"capital_shadow_casters_3d"
const BASIN := preload("res://assets/production/capital/sunwell.res")
const ROSETTE := preload("res://assets/production/capital/rose_paving.res")
const PROPS := {
	"bridge": preload("res://assets/production/capital/footbridge.res"),
	"svc_alchemy": preload("res://assets/production/capital/athenaeum.res"),
	"svc_expedition": preload("res://assets/production/capital/outfitter.res"),
	"svc_bathhouse": preload("res://assets/production/capital/thermal.res"),
	"svc_kitchen": preload("res://assets/production/capital/cookhouse.res"),
	"svc_infirmary": preload("res://assets/production/capital/hospice.res"),
	"svc_training": preload("res://assets/production/capital/drill_ground.res"),
	"svc_runesmith": preload("res://assets/production/capital/aether.res"),
	"svc_memorial": preload("res://assets/production/capital/chapel.res"),
	"svc_warehouse": preload("res://assets/production/capital/stores.res"),
	"svc_smithy": preload("res://assets/production/capital/blacksmith.res"),
	"svc_trading": preload("res://assets/production/capital/arcade.res"),
	"svc_engineer": preload("res://assets/production/capital/guildhall.res"),
	"fountain": BASIN,
	"hedge": preload("res://assets/production/capital/ivy.res"),
	"statue": preload("res://assets/production/capital/herald.res"),
	"lamp": preload("res://assets/production/capital/bed_light.res"),
	"bench": preload("res://assets/production/capital/garden_seat.res"),
	"royal_planter": preload("res://assets/production/capital/rose_pot.res"),
}
const HOMES := {
	"stonehouse": [
		preload("res://assets/production/capital/home0.res"),
		preload("res://assets/production/capital/home1.res"),
	],
	"house": [
		preload("res://assets/production/capital/home2.res"),
		preload("res://assets/production/capital/home3.res"),
		preload("res://assets/production/capital/home4.res"),
		preload("res://assets/production/capital/home5.res"),
	],
	"shack": [preload("res://assets/production/capital/home6.res")],
	"longhouse": [preload("res://assets/production/capital/home7.res")],
}
const STALLS := [
	preload("res://assets/production/capital/fruit.res"),
	preload("res://assets/production/capital/flowers.res"),
	preload("res://assets/production/capital/silk.res"),
	preload("res://assets/production/capital/bread.res"),
]


static func _world_size(root: Node3D, mesh: Mesh, shadow := true) -> MeshInstance3D:
	var part := BuildingDressing3D.add_detail(root, mesh)
	part.scale = Vector3.ONE / root.scale
	if shadow:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if root.is_inside_tree(): # Construction ghosts are prepared off tree.
			part.add_to_group(CASTERS)
	return part


static func _replace(root: Node3D, mesh: Mesh) -> MeshInstance3D:
	for old: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		old.hide()
	return _world_size(root, mesh)


static func next_home(tree: SceneTree, kind: String, current: Node = null) -> int:
	var count := 0
	for house in tree.get_nodes_in_group("houses_3d"):
		if house != current and house.get_meta("town_kind", "") == kind and not house.is_queued_for_deletion():
			count += 1
	return count


static func home(root: Node3D, kind: String, variant := 0) -> void:
	var models: Array = HOMES[kind]
	_replace(root, models[variant % models.size()])


static func doorway(dressing: Node3D) -> void:
	if dressing != null:
		_replace(dressing.get_node("EntranceTorch"), PROPS["lamp"])


static func estate(parent: Node3D) -> void:
	# The paths belong to the estate gates even after the keep moves.
	var gardens := BuildingDressing3D.add_detail(parent, preload("res://assets/production/capital/parterre.res"))
	gardens.position = Vector3(FortressLayout3D.ESTATE_REF.x, 0.0, FortressLayout3D.ESTATE_REF.y)
	gardens.rotation.y = PI * 0.5


static func has_display(kind: String) -> bool:
	return kind == "stall" or PROPS.has(kind)


static func dress(root: Node3D, kind: String, pos: Vector3) -> void:
	if kind == "stall":
		_replace(root, STALLS[int(pos.x > 0.0) + 2 * int(pos.z > 0.0)])
		return
	_replace(root, PROPS[kind])
	if kind == "fountain":
		_world_size(root, ROSETTE, false)


const CORE_MODELS := {
	"inn": [
		preload("res://assets/production/capital/inn1.res"),
		preload("res://assets/production/capital/inn2.res"),
		preload("res://assets/production/capital/inn3.res"),
	],
	"grocery": [
		preload("res://assets/production/capital/grocery1.res"),
		preload("res://assets/production/capital/grocery2.res"),
		preload("res://assets/production/capital/grocery3.res"),
	],
	"equipment": [
		preload("res://assets/production/capital/equipment1.res"),
		preload("res://assets/production/capital/equipment2.res"),
		preload("res://assets/production/capital/equipment3.res"),
	],
	"tavern": [
		preload("res://assets/production/capital/taproom1.res"),
		preload("res://assets/production/capital/taproom2.res"),
		preload("res://assets/production/capital/taproom3.res"),
	],
	"keep": [
		preload("res://assets/production/capital/residence1.res"),
		preload("res://assets/production/capital/residence2.res"),
		preload("res://assets/production/capital/residence3.res"),
	]
}


static func core_facade(imported: Node3D, kind: String, level: int) -> void:
	if not CORE_MODELS.has(kind):
		return
	# The imported scene owns the level identifier, the mesh-based collision
	# and siege bounds. Keep the new roof and gardens out of those bounds.
	var visual := imported.get_parent() as Node3D
	var display := visual.get_node_or_null("TownExterior") as MeshInstance3D
	if display == null:
		display = MeshInstance3D.new()
		display.name = "TownExterior"
		visual.add_child(display)
		display.add_to_group(CASTERS)
	display.mesh = CORE_MODELS[kind][clampi(level, 1, 3) - 1]
	display.transform = Transform3D(imported.transform.basis.orthonormalized(), imported.position)
	imported.hide()
