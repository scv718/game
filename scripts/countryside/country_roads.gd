extends Node3D

## The approach uses the same service volume, foothill seed, walkable rise
## and bridge centre as the existing map. The track itself is part of the soil.
const Materials := preload("res://scripts/countryside/landscape_materials.gd")
const DUNGEON_CENTER := Vector2(501, -614)
# The map overlay can use this route without preloading the old art library.
const DUNGEON_TRAIL := [
	Vector2(382, 9.9), Vector2(398, 8.4), Vector2(397, -36), Vector2(351, -105),
	Vector2(306, -178), Vector2(283, -239), Vector2(292, -310),
	Vector2(325, -385), Vector2(363, -457), Vector2(393, -526),
	Vector2(421, -562), Vector2(473, -575), Vector2(495, -582),
	Vector2(508, -593), Vector2(508, -600), Vector2(505.6, -606),
]
const SEED := 551208


func build(nature: Node3D, materials: Materials) -> void:
	var bridge := Node3D.new()
	var z: float = nature.ROYAL_BRIDGE_Z
	bridge.name = "RiverBridge"
	bridge.position = Vector3(nature.river_x(z), 0.0, z)
	# The trestle and its fittings use the original 30 m reference span.
	# Its axes describe the crossing even for actors approaching diagonally.
	bridge.scale = Vector3.ONE * (nature.river_width(z) + 10.0) / 30.0
	add_child(bridge)
	materials.install(bridge, "worksites", "crossing")
	materials.install(self, "outlands", "wayside")
	materials.install(self, "outlands", "approach")
	materials.install(self, "outlands", "trails")
	var c := Vector3(DUNGEON_CENTER.x, 0, DUNGEON_CENTER.y)
	var ruins := Node3D.new()
	ruins.name = "DungeonEntrance"
	ruins.position = c
	add_child(ruins)
	var stones := Node3D.new()
	stones.name = "OldKeep"
	stones.position = -c
	ruins.add_child(stones)
	materials.install(stones, "outlands", "ruins")
	_ruins_foothill(materials.land)

	var entrance := ServiceInteractable3D.new()
	entrance.name = "DungeonEntranceInteract"
	entrance.prompt = "북동쪽 폐허 · 원정 준비"
	entrance.service_type = "svc_expedition"
	entrance.collision_layer = CollisionLayers3D.INTERACTABLE
	entrance.collision_mask = 0
	entrance.position = c + Vector3(0, 8, 0)
	var shape := BoxShape3D.new()
	shape.size = Vector3(22, 16, 22)
	var volume := CollisionShape3D.new()
	volume.shape = shape
	entrance.add_child(volume)
	add_child(entrance)


func _ruins_foothill(material: ShaderMaterial) -> void:
	var source := PlaneMesh.new()
	source.size = Vector2(126, 86)
	source.subdivide_width = 42
	source.subdivide_depth = 30
	var arrays := source.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = SEED + 3
	noise.frequency = 0.107
	for i in vertices.size():
		var v := vertices[i]
		var left := 1.0 - (Vector2(v.x + 18, v.z + 5) / Vector2(45, 30)).length()
		var right := 1.0 - (Vector2(v.x - 26, v.z - 1) / Vector2(31, 21)).length()
		var height := maxf(left * 17.0, right * 11.0)
		height += noise.get_noise_2d(v.x, v.z) * 4.0
		v.y = maxf(0.0, height - 1.5)
		# Keep the arch recess and the approach visibly open.
		if absf(v.x) < 12.0:
			v.y *= 1.0 - smoothstep(-2.0, 14.0, v.z)
		vertices[i] = v
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	var raw := ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var surface := SurfaceTool.new()
	surface.create_from(raw, 0)
	surface.generate_normals()
	var outcrop := MeshInstance3D.new()
	outcrop.name = "DungeonFoothill"
	outcrop.mesh = surface.commit()
	outcrop.material_override = material
	# Leave the foot just below the meadow, without coplanar ground faces.
	outcrop.position = Vector3(DUNGEON_CENTER.x, -.061, DUNGEON_CENTER.y - 16.0)
	outcrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(outcrop)
	_foothill_footprint(outcrop.position + Vector3.UP * .061, vertices, source.subdivide_width + 2, source.subdivide_depth + 2)


func _foothill_footprint(center: Vector3, vertices: PackedVector3Array, cols: int, rows: int) -> void:
	var body := StaticBody3D.new()
	body.name = "DungeonFoothillFootprint"
	body.position = center
	body.collision_layer = CollisionLayers3D.BUILDING
	body.collision_mask = 0
	body.add_to_group("terrain_footprints_3d")
	var step := absf(vertices[1].x - vertices[0].x)
	var row_depth := absf(vertices[cols].z - vertices[0].z)
	for row in rows - 1:
		var run := -1
		for col in cols:
			var i := row * cols + col
			var blocked := col < cols - 1 and (
				vertices[i].y + vertices[i + 1].y + vertices[i + cols].y + vertices[i + cols + 1].y
			) * 0.25 > 1.8
			if blocked and run == -1:
				run = col
			elif not blocked and run != -1:
				var collision := CollisionShape3D.new()
				var shape := BoxShape3D.new()
				shape.size = Vector3((col - run) * step, 4.2, row_depth)
				collision.shape = shape
				collision.position = Vector3((vertices[row * cols + run].x + vertices[i].x) * 0.5, 2.02,
					(vertices[i].z + vertices[i + cols].z) * 0.5)
				body.add_child(collision)
				run = -1
	add_child(body)
