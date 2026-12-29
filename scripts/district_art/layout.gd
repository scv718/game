extends Node3D
## Place the initial lots once, before the navigation bake and save baseline.
## Subsequent moves and saved transforms always belong to the player.
const SPACING := FortressLayout3D.DISTRICT_SPACING
const ESTATE_SHIFT := Vector2(-19.8, 0)
const ESTATE_RECT := Rect2(78.0, -21.0, 42.0, 42.0)
# World X, Z, yaw in degrees. Six houses use their fixed appearance IDs.
const LOTS := {
	"keep": Vector3(79.45, 0.0, -90),
	"tavern": Vector3(-33.52, -12.24, 0),
	"inn": Vector3(-30.0, 14.88, 180),
	"grocery": Vector3(38.64, -12.24, 0),
	"equipment": Vector3(33.68, 14.88, 180),
	"svc_alchemy": Vector3(-67.6, -12.24, 0),
	"svc_expedition": Vector3(-86.75, -12.24, 0),
	"svc_kitchen": Vector3(-53.52, 14.88, -180),
	"svc_infirmary": Vector3(-79.04, 14.88, -180),
	"svc_bathhouse": Vector3(-64.0, 54.5, -180),
	"svc_runesmith": Vector3(32.48, -69.36, -90),
	"svc_warehouse": Vector3(-11.36, -56.48, 90),
	"svc_trading": Vector3(-44.0, -45.5, 90),
	"svc_smithy": Vector3(11.36, -56.48, -90),
	"svc_engineer": Vector3(11.36, -79.36, -90),
	"svc_training": Vector3(-86.75, 38.0, -180),
	"svc_memorial": Vector3(-48.24, 67.6, -180),
	"home0": Vector3(27.85, 28.65, -90),
	"home1": Vector3(45.5, 36.25, -90),
	"home2": Vector3(-10.75, 25.5, 90),
	"home4": Vector3(10.25, 24.0, -90),
	"home3": Vector3(26.75, 46.0, -90),
	"home5": Vector3(9.3, 43.25, -90),
}
var quarter := preload("res://scripts/district_art/quarter.gd").new()
var roof_palette: Dictionary = {}
var vertex_roofs: Dictionary = {}

func wall_rings() -> Array:
	var rings := FortressLayout3D.RINGS.duplicate(true)
	for ring in rings:
		var outer: bool = ring.name == "town_wall"
		for list in [ring.points, ring.gates]:
			for i in list.size():
				list[i] = list[i] * SPACING if outer else list[i] + ESTATE_SHIFT
		if not outer:
			ring.ref += ESTATE_SHIFT
	return rings

func install(town, ground) -> void:
	add_child(quarter)
	var compact := is_in_group("town_districts_3d")
	if compact:
		_place_lots(town)
		ground.district_roads = FortressLayout3D.ROADS.duplicate(true)
		for road in ground.district_roads:
			road[0] = place_xz(road[0])
			road[1] = place_xz(road[1])
		ground._upload_roads(ground._material)
		ground._material.set_shader_parameter("village", FortressLayout3D.VILLAGE * SPACING)
		var estate: Vector4 = ground._material.get_shader_parameter("estate")
		estate.x += ESTATE_SHIFT.x
		ground._material.set_shader_parameter("estate", estate)
		town.refresh_aprons()
	if DisplayServer.get_name() == "headless":
		return
	if compact:
		if not quarter.dress_streets(ground, ground._material.shader):
			push_error("District ground shader could not be installed")
	finish_roofs()
	quarter.dress_buildings(blocks(), {})
	roof_palette.clear()
	vertex_roofs.clear()

func _place_lots(town) -> void:
	for n in town.get_children():
		if n is MultiMeshInstance3D:
			compact_foliage(n)
		elif n is Node3D and n.name != "TownFillBody" and not n.has_meta("town_kind"):
			var pos := xz(n.global_position)
			if pos.length() > 17.0:
				n.global_position = with_xz(n.global_position, place_xz(pos))
	for n in blocks():
		var key := str(n.get_meta("town_kind", n.get("core_type")))
		if n.is_in_group("houses_3d"):
			for part in n.find_children("*", "MeshInstance3D", true, false):
				if part.mesh:
					var model: String = part.mesh.resource_path.get_file().get_basename()
					if LOTS.has(model):
						key = model
						break
		if not LOTS.has(key):
			continue
		var pose: Vector3 = LOTS[key]
		n.global_position = Vector3(pose.x, n.global_position.y, pose.y)
		n.global_rotation_degrees = Vector3(0, pose.z, 0)
		SiegeTarget3D.forget_bounds(n)
	for i in town._aprons.size():
		var rect: Rect2 = town._aprons[i]
		town._aprons[i] = Rect2(place_xz(rect.get_center()) - rect.size / 2.0, rect.size)

func blocks() -> Array:
	return get_tree().get_nodes_in_group("core_buildings_3d") + get_tree().get_nodes_in_group("town_buildings_3d")

func xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func with_xz(v: Vector3, p: Vector2) -> Vector3:
	return Vector3(p.x, v.y, p.y)

func is_estate(p: Vector2) -> bool:
	return ESTATE_RECT.grow(0.1).has_point(p)

func place_xz(p: Vector2) -> Vector2:
	if is_estate(p):
		return p + ESTATE_SHIFT
	if FortressLayout3D.inside_town(p):
		return p * SPACING
	return p

func compact_foliage(visual: MultiMeshInstance3D) -> void:
	if visual.multimesh == null or DisplayServer.get_name() == "headless":
		# Dummy rendering has no MultiMesh vertex buffer to copy. The Vulkan run
		# checks the actual foliage separately from headless collision tests.
		return
	var mm: MultiMesh = visual.multimesh.duplicate()
	var moved := false
	for i in mm.instance_count:
		var item := mm.get_instance_transform(i)
		var world_pos := visual.to_global(item.origin)
		var p := xz(world_pos)
		var at := place_xz(p)
		if at == p:
			continue
		item.origin = visual.to_local(with_xz(world_pos, at))
		mm.set_instance_transform(i, item)
		moved = true
	if moved:
		visual.multimesh = mm

func tinted_roof(original: StandardMaterial3D, swatch: Color) -> StandardMaterial3D:
	var key := "%d:%s" % [original.get_instance_id(), swatch.to_html()]
	if roof_palette.has(key):
		return roof_palette[key]
	var copy := original.duplicate() as StandardMaterial3D
	if original.albedo_texture == null:
		copy.albedo_color = swatch
	else:
		var data := original.albedo_texture.get_image()
		if data == null or data.is_empty():
			return original
		if data.is_compressed() and data.decompress() != OK:
			return original
		data.convert(Image.FORMAT_RGBA8)
		var average := 0.0
		for y in data.get_height():
			for x in data.get_width():
				average += data.get_pixel(x, y).v
		average = maxf(average / float(data.get_width() * data.get_height()), 0.03)
		for y in data.get_height():
			for x in data.get_width():
				var sample := data.get_pixel(x, y)
				var value := clampf(swatch.v * sample.v / average, 0.018, 0.97)
				data.set_pixel(x, y, Color.from_hsv(swatch.h, swatch.s, value, sample.a))
		data.generate_mipmaps()
		copy.albedo_texture = ImageTexture.create_from_image(data)
		copy.albedo_color = Color.WHITE
	roof_palette[key] = copy
	return copy

func recolor_colored_mesh(mesh: ArrayMesh) -> ArrayMesh:
	var key := mesh.get_instance_id()
	if vertex_roofs.has(key):
		return vertex_roofs[key]
	var result := ArrayMesh.new()
	var touched := 0
	var bounds := mesh.get_aabb()
	var ceiling := bounds.position.y + maxf(1.25, bounds.size.y * 0.40)
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var material := mesh.surface_get_material(surface)
		if material is StandardMaterial3D and material.vertex_color_use_as_albedo and mesh.surface_get_name(surface) == "base":
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for i in mini(vertices.size(), mini(normals.size(), colors.size())):
				if vertices[i].y < ceiling or normals[i].y < 0.30:
					continue
				var c := colors[i]
				var cool := c.h > 0.36 and c.h < 0.84 and c.s > 0.25 and c.v < 0.8
				var warm := (c.h < 0.11 or c.h > 0.94) and c.s > 0.42 and c.v < 0.82
				if not cool and not warm:
					continue
				var tone := Color("756d60") if cool else Color("8b5344")
				tone.v = clampf(c.v * (0.91 if cool else 0.88), 0.07, 0.73)
				colors[i] = c.lerp(tone, 0.88)
				touched += 1
			arrays[Mesh.ARRAY_COLOR] = colors
		result.add_surface_from_arrays(mesh.surface_get_primitive_type(surface), arrays)
		result.surface_set_material(surface, material)
		result.surface_set_name(surface, mesh.surface_get_name(surface))
	vertex_roofs[key] = result if touched > 0 else mesh
	return vertex_roofs[key]

func finish_roofs() -> void:
	var village := get_tree().get_nodes_in_group("town_buildings_3d") + get_tree().get_nodes_in_group("core_buildings_3d")
	for building: Node3D in village:
		var kind := str(building.get_meta("town_kind", building.get("core_type")))
		if kind in ["keep", "barracks", "watchtower", "mage_tower"]:
			continue

		for mesh: MeshInstance3D in building.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null or not mesh.is_visible_in_tree():
				continue
			if mesh.mesh is ArrayMesh and mesh.mesh.resource_path.begins_with("res://assets/production/capital/"):
				if mesh.mesh.resource_path.get_file().get_basename() in quarter.Facades.SAMPLES:
					continue
				var changed_mesh := recolor_colored_mesh(mesh.mesh)
				if changed_mesh != mesh.mesh:
					mesh.mesh = changed_mesh
				continue
			for index in mesh.mesh.get_surface_count():
				var original := mesh.get_active_material(index) as StandardMaterial3D
				if original == null:
					continue
				var material_name := original.resource_name.to_lower()
				if not ("roof" in material_name):
					continue
				var red := "terra" in material_name or "red" in material_name or kind in ["svc_kitchen", "svc_farm", "tavern"]
				var tone := Color("8d5a48") if red else Color("6f695e")
				if "dark" in material_name or "shadow" in material_name:
					tone = tone.darkened(0.23)
				elif "light" in material_name or "highlight" in material_name:
					tone = tone.lightened(0.14)
				var updated := tinted_roof(original, tone)
				if updated == original:
					continue
				mesh.set_surface_override_material(index, updated)
