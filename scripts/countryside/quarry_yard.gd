extends "res://scripts/medieval_quarry_site_3d.gd"

## Scenery and collision of the site. The existing static workplace,
## payroll, transfer, upgrade and worker routines continue to own this site.
const Shapes := preload("res://assets/production/countryside/footprints.res")
const Trees := preload("res://scripts/pixel_tree_visual_3d.gd")


func _ready() -> void:
	var blockers := StaticBody3D.new()
	blockers.name = "QuarryObstacles"
	blockers.collision_layer = CollisionLayers3D.BUILDING
	blockers.collision_mask = 0
	blockers.add_to_group("terrain_footprints_3d")
	add_child(blockers)
	for guide: Array in Shapes.get_meta("quarry_obstacles"):
		var shape := BoxShape3D.new()
		shape.size = guide[1]
		var collider := CollisionShape3D.new()
		collider.name = guide[2]
		collider.shape = shape
		collider.transform = guide[0]
		blockers.add_child(collider)
	Trees.palette(self).install(self, "worksites", "quarry")
