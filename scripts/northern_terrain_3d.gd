extends Node3D

const TREE_STYLE := preload("res://scripts/pixel_tree_visual_3d.gd")
const ASSETS := "res://assets/production/northern_terrain/"
const VILLAGE_PROFILE := preload(ASSETS + "village_profile.json")
const VILLAGE_MESH := preload(ASSETS + "valley_ridges.glb")
const WEST_MESH := preload(ASSETS + "frontier_joined_range.glb")
const EAST_MESH := preload(ASSETS + "east_northern_range.glb")
const HORIZON_MESH := preload(ASSETS + "northern_open_pass.glb")

# Actors use the flat world plane. The first rise is walkable; higher slopes
# are scenery with a solid footprint shared by movement and building placement.
const WALKABLE_RISE := 1.8
const FOOTPRINT_HEIGHT := 4.2


func build(nature: Node3D, floor_material: ShaderMaterial) -> void:
	var village: Array = VILLAGE_PROFILE.data["patches"]
	var west := _profile("west_profile.json")
	var east := _profile("east_ridge_profile.json")
	var horizon := _profile("north_horizon_profile.json")

	var village_material := ShaderMaterial.new()
	village_material.shader = preload(ASSETS + "ridge_surface.gdshader")
	village_material.set_shader_parameter("meadow", preload(ASSETS + "meadow.png"))
	village_material.set_shader_parameter("meadow_marks", floor_material.get_shader_parameter("meadow_marks"))
	village_material.set_shader_parameter("tone_noise", floor_material.get_shader_parameter("terrain_noise"))
	village_material.set_shader_parameter("canopy_cover", floor_material.get_shader_parameter("canopy_cover"))
	_add_ridge(VILLAGE_MESH, "VillageRidges", village_material)

	var massif := floor_material.duplicate() as ShaderMaterial
	massif.set_shader_parameter("ridge_mode", 1)
	_add_ridge(WEST_MESH, "NorthwestRange", massif)
	_add_ridge(EAST_MESH, "NortheastRange", massif)
	var distant := floor_material.duplicate() as ShaderMaterial
	distant.set_shader_parameter("ridge_mode", 2)
	_add_ridge(HORIZON_MESH, "NorthernHorizon", distant)

	_add_outcrops(village + west + east, horizon, village_material)
	_add_footprints(village + west + east)
	var foliage := horizon + west + east + village
	_forest_massif(nature, self, foliage)
	_plant_outer_conifers(self, horizon)
	_add_light_snow(self)


## Small crowns of split stone follow the local fall line. Their feet stay
## inside the blocked ridge profiles. No additional gameplay obstacles.
func _add_outcrops(patches: Array, horizon: Array, ridge_material: ShaderMaterial) -> void:
	const SHELF := preload("res://assets/production/landscape/shelf.res")
	var rng := RandomNumberGenerator.new()
	rng.seed = 631145
	var material := ridge_material.duplicate() as ShaderMaterial
	material.set_shader_parameter("outcrop", true)
	var batches := {}
	for patch: Dictionary in patches:
		var grid := [patch]
		var pitch := 13 if float(patch["step"]) < 2.0 else 18
		var width := int(float(patch["width"]) * float(patch["step"]))
		var depth := int(float(patch["height"]) * float(patch["step"]))
		var corner := Vector2(patch["x"], patch["z"])
		for i in range(0, width, pitch):
			for j in range(0, depth, pitch):
				var p := corner + Vector2(i, j) + Vector2(rng.randf(), rng.randf()) * pitch
				if p.y < -1160.0:
					continue
				var h := _height_at(grid, p)
				if h < 5.5 or h > 57.0 or rng.randf() > .48:
					continue
				var grade := Vector2(
					_height_at(grid, p + Vector2(3,0)) - _height_at(grid, p - Vector2(3,0)),
					_height_at(grid, p + Vector2(0,3)) - _height_at(grid, p - Vector2(0,3))
				) / 6.0
				if grade.length() < .31 or grade.length() > .99:
					continue
				var scale_factor := rng.randf_range(.61, 1.41) * lerpf(.39,.97,smoothstep(5.5,25.,h))
				var s := Vector3(scale_factor*.84, scale_factor*rng.randf_range(.46, .85), scale_factor*rng.randf_range(.87, 1.5))
				var axis := Basis(Vector3.UP, PI - grade.angle() + rng.randf_range(-.42, .42))
				var position_3d := Vector3(p.x, h, p.y)
				var id := Vector2i(floori(p.x / 304.), floori(p.y / 304.))
				if not batches.has(id):
					batches[id] = []
				batches[id].append(Transform3D(axis.scaled_local(s), position_3d))
	# Anchor the two rapids and the pool at the foot of the spring. These
	# ledges are on the non-playable side of the northern camera boundary.
	const FALLS := [
		Vector3(329.7, -1185, .35), Vector3(344.4, -1193, .36),
		Vector3(318.8, -1200, .69), Vector3(318.3, -1205, .77),
		Vector3(334.7, -1203, .57), Vector3(328.1, -1207, .39),
		Vector3(311.8, -1212, .60), Vector3(324.2, -1213, .66),
		Vector3(319.2, -1220, .74), Vector3(306.3, -1224, .70),
		Vector3(310.2, -1227, .47), Vector3(316.9, -1230, .62),
		Vector3(304.3, -1233, .76), Vector3(305.6, -1239, .47),
		Vector3(291.2, -1244, .93), Vector3(298.3, -1251, .92),
		Vector3(285.9, -1255, .77), Vector3(288.4, -1265, .67)
	]
	for mark: Vector3 in FALLS:
		var p := Vector2(mark.x, mark.y)
		var h := _height_at(horizon, p)
		var axes := Basis(Vector3.UP, rng.randf_range(-1.3, .74))
		var basis := axes.scaled_local(Vector3(.69, .65, .89) * mark.z)
		var key := Vector2i(floori(p.x / 304.), floori(p.y / 304.))
		if not batches.has(key):
			batches[key] = []
		batches[key].append(Transform3D(basis, Vector3(p.x, h, p.y)))
	for id: Vector2i in batches:
		var spots: Array = batches[id]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = SHELF
		mm.instance_count = spots.size()
		for i in spots.size():
			mm.set_instance_transform(i, spots[i])
		var group := MultiMeshInstance3D.new()
		group.multimesh = mm
		group.material_override = material
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(group)


func _add_ridge(asset: PackedScene, label: String, material: ShaderMaterial) -> void:
	var ridge := asset.instantiate() as Node3D
	ridge.name = label
	add_child(ridge)
	for mesh: MeshInstance3D in ridge.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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
		var levels: Array = patch["levels"]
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
	return _height_at(VILLAGE_PROFILE.data["patches"], point)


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
		var data: Array = patch["levels"]
		var start := v*cols+u
		var up := lerpf(float(data[start]),float(data[start+1]),fi-float(u))
		var down := lerpf(float(data[start+cols]),float(data[start+cols+1]),fi-float(u))
		return lerpf(up,down,fj-float(v))
	return 0.0


func _tree_coverage(noise: FastNoiseLite, patch: Array, point: Vector2, h: float) -> bool:
	var ds := 2.8
	var dx := (_height_at(patch, point + Vector2(ds,0)) - _height_at(patch, point - Vector2(ds,0))) / (2.0*ds)
	var dz := (_height_at(patch, point + Vector2(0,ds)) - _height_at(patch, point - Vector2(0,ds))) / (2.0*ds)
	var slope := Vector2(dx,dz).length()
	var cover := noise.get_noise_2dv(point)
	return slope < lerpf(0.7, 1.21, clampf(cover+0.5,0.0,1.0)) and (h < 122.0 or cover > -0.11)


func _forest_cell(point: Vector2) -> Vector2i:
	return Vector2i(floori(point.x / 9.0), floori(point.y / 9.0))


func _forest_massif(natural: Node3D, parent: Node3D, patch: Array) -> void:
	var occupancy := {}
	var noise := FastNoiseLite.new()
	noise.seed = 44813
	noise.frequency = 0.026
	for instance: MultiMeshInstance3D in natural.find_children("*", "MultiMeshInstance3D", true, false):
		var original := instance.multimesh
		var quad := original.mesh as QuadMesh if original != null else null
		if quad == null or not quad.material is ShaderMaterial:
			continue
		var sh := (quad.material as ShaderMaterial).shader
		if sh != TREE_STYLE.WIND and sh != TREE_STYLE.WINTER:
			continue
		var changed := false
		var retained: Array[Transform3D] = []
		for i in original.instance_count:
			var xf := original.get_instance_transform(i)
			var world := instance.to_global(xf.origin)
			var point := Vector2(world.x,world.z)
			var h := _height_at(patch,point)
			if h > 0.4:
				changed = true
				if h > 8.0 and not _tree_coverage(noise, patch, point, h):
					continue
				xf.origin = instance.to_local(world + Vector3.UP*h)
				occupancy[_forest_cell(point)] = true
			retained.append(xf)
		if not changed:
			continue
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = quad
		batch.instance_count = retained.size()
		for i in retained.size():
			batch.set_instance_transform(i,retained[i])
		instance.multimesh = batch
	var rng := RandomNumberGenerator.new()
	rng.seed = 714068
	var planted := [[],[],[]]
	for x_limits: Vector2i in [Vector2i(-841,-229),Vector2i(50,407)]:
		for z_limits: Vector2i in [Vector2i(-1080,-405), Vector2i(-1300,-1080)]:
			for x in range(x_limits.x,x_limits.y,10):
				for z in range(z_limits.x,z_limits.y,10):
					var point := Vector2(x,z) + Vector2(rng.randf_range(-4.6,4.6),rng.randf_range(-4.6,4.6))
					var h := _height_at(patch,point)
					var cover := noise.get_noise_2dv(point)
					var low_probability := lerpf(0.18,0.86,smoothstep(-0.36,0.38,cover))
					var joined_slope := absf(point.y+662.0) < 55.0 and point.x < -405.0 and point.x > -801.0
					if joined_slope:
						low_probability = maxf(low_probability,0.69)
					if h < 6.0 or rng.randf() > low_probability or occupancy.has(_forest_cell(point)):
						continue
					if not _tree_coverage(noise,patch,point,h):
						continue
					var variant := rng.randi_range(0, 2)
					var size := (9.5 + float(variant)*3.4)*rng.randf_range(0.86,1.12)
					if point.y < -1180.0 and absf(point.x - natural.river_x(point.y)) < 13.0:
						continue
					planted[variant].append(Transform3D(Basis.from_scale(Vector3.ONE*size),Vector3(point.x,h,point.y)))
					occupancy[_forest_cell(point)] = true
	for i in planted.size():
		TREE_STYLE.add_batch(parent,planted[i],i)


func _plant_outer_conifers(parent: Node3D, patch: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 441729
	var noise := FastNoiseLite.new()
	noise.seed = 91932
	noise.frequency = 0.021
	var planted := [[],[],[]]
	for x in range(-1030,785,19):
		for z in range(-1443,-1303,19):
			var point := Vector2(x,z)+Vector2(rng.randf_range(-7,7),rng.randf_range(-7,7))
			var h := _height_at(patch,point)
			var density := .39*maxf(0.2,1.0+(noise.get_noise_2dv(point)*1.9))
			density *= 1.0-smoothstep(1310.0,1455.0,-point.y)
			if h < 19.0 or h > 142.0 or rng.randf() > density or not _tree_coverage(noise,patch,point,h):
				continue
			var variant := rng.randi_range(0,2)
			var scale := (9.4+float(variant)*3.5)*rng.randf_range(.85,1.05)
			planted[variant].append(Transform3D(Basis.from_scale(Vector3.ONE*scale),Vector3(point.x,h,point.y)))
	for i in planted.size():
		TREE_STYLE.add_batch(parent,planted[i],i)


func _add_light_snow(parent: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(.69,.72,.72)
	mat.vertex_color_use_as_albedo = true
	var flake := QuadMesh.new()
	flake.size = Vector2(2.17,2.17)
	flake.material = mat
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0,0.19,0.79,1.0])
	fade.colors = PackedColorArray([Color(1,1,1,0),Color(1,1,1,.49),Color(1,1,1,.42),Color(1,1,1,0)])
	for x in [-626.0,227.0]:
		var emitter := CPUParticles3D.new()
		emitter.position = Vector3(x,240.0,-1187.0)
		emitter.amount = 30
		emitter.lifetime = 14.0
		emitter.preprocess = 14.0
		emitter.fixed_fps = 30
		emitter.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		emitter.emission_box_extents = Vector3(92.0,29.0,61.0)
		emitter.gravity = Vector3(.10,-.69,.025)
		emitter.direction = Vector3(.7,-1.0,0.0)
		emitter.spread = 23.0
		emitter.initial_velocity_min = 1.4
		emitter.initial_velocity_max = 3.9
		emitter.scale_amount_min = .7
		emitter.scale_amount_max = 1.38
		emitter.color_ramp = fade
		emitter.mesh = flake
		emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(emitter)
