extends Node3D

## The visible relief and the navigation bands are cut from the same profile.
## The last sheet beyond the playable north boundary is scenery only.
const ASSETS := "res://assets/production/northern_terrain/"
const BASIN := preload("res://assets/production/countryside/watershed.res")
const WALKABLE_RISE := 1.8
const FOOTPRINT_HEIGHT := 4.2
static var _village: Array = BASIN.get_meta("profiles")


func build(nature: Node3D, floor_material: ShaderMaterial) -> void:
	var west := _profile("west_profile.json")
	var east := _profile("east_ridge_profile.json")
	_add_footprints(_village + west + east)
	if DisplayServer.get_name() != "headless" and floor_material:
		var materials = nature.materials
		var water := nature.get_node("Riverbank")
		var base := nature.get_node_or_null("../../GroundVisual") as MeshInstance3D
		materials.land_sheets(self, water, base)


func _profile(filename: String) -> Array:
	var data := load(ASSETS + filename) as JSON
	return data.data["patches"]


func _add_footprints(patches: Array) -> void:
	var body := StaticBody3D.new()
	body.name = "RidgeFootprint"
	body.collision_layer = CollisionLayers3D.BUILDING
	body.collision_mask = 0
	body.add_to_group("terrain_footprints_3d")
	add_child(body)
	var edge := float(WorldCoords3D.WORLD_HALF_UNITS)
	for patch: Dictionary in patches:
		var step := float(patch["step"])
		var start := Vector2(patch["x"], patch["z"])
		var cols := int(patch["width"])
		var rows := int(patch["height"])
		var levels = patch["levels"]
		for row in range(rows - 1):
			var z := start.y + row * step
			if z + step <= -edge or z >= edge:
				continue
			var run := -1
			for col in range(cols):
				var offset := row * cols + col
				# Sample the mean of the four corners of each profile cell.
				var blocks := col < cols - 1 and (
					float(levels[offset]) + float(levels[offset + 1])
					+ float(levels[offset + cols]) + float(levels[offset + cols + 1])
				) * 0.25 > WALKABLE_RISE
				if blocks and run == -1:
					run = col
				elif not blocks and run != -1:
					var left := maxf(-edge, start.x + run * step)
					var right := minf(edge, start.x + col * step)
					if right > left:
						_add_footprint_box(body, left, right, maxf(-edge, z), minf(edge, z + step))
					run = -1


func _add_footprint_box(body: StaticBody3D, left: float, right: float, north: float, south: float) -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(right - left, FOOTPRINT_HEIGHT, south - north)
	var collider := CollisionShape3D.new()
	collider.shape = box
	collider.position = Vector3((left + right) * 0.5, FOOTPRINT_HEIGHT * 0.5 - 0.08, (north + south) * 0.5)
	body.add_child(collider)


## TownFill and GroundTiles are added after the ridge forest. The flat-land
## scatterers use the same profile so they cannot poke through a slope.
static func village_height(point: Vector2) -> float:
	return _height_at(_village, point)


static func _height_at(patches: Array, point: Vector2) -> float:
	for patch in patches:
		var step_size := float(patch["step"])
		var fi := (point.x - float(patch["x"])) / step_size
		var fj := (point.y - float(patch["z"])) / step_size
		var cols := int(patch["width"])
		var rows := int(patch["height"])
		if fi < 0.0 or fj < 0.0 or fi >= float(cols-1) or fj >= float(rows-1):
			continue
		var u := floori(fi)
		var v := floori(fj)
		var data = patch["levels"]
		var start := v*cols+u
		var up := lerpf(float(data[start]),float(data[start+1]),fi-float(u))
		var down := lerpf(float(data[start+cols]),float(data[start+cols+1]),fi-float(u))
		return lerpf(up,down,fj-float(v))
	return 0.0
