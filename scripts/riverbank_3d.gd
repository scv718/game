extends Node3D

## Batched plants and stones are visual only. Keep crossings and paths open.
enum { RUSH, SEDGE, SHINGLE, BAR, PADS, LILIES, MILK, BUTTERCUP, IRIS }
const KIT := preload("res://assets/production/landscape/riverbank.res")
const CLOSE_COUNT := IRIS + 1
const CHUNK := 164.0
const CREEK_BRIDGE := 22.08
const ZONES := preload("res://scripts/map_zones_3d.gd")
var _rng := RandomNumberGenerator.new()
var _batches := {}
var _pools := {}
var _far := false


func add_margin(p: Vector3, stone: bool, height: float, yaw: float) -> void:
	if not _crossing(p.z, false) and get_parent().clear_for_foliage(Vector2(p.x, p.z), 1.4):
		_place(Vector2(p.x, p.z), SHINGLE if stone else SEDGE, 0.73 * height, yaw)


func populate(world: Node3D) -> void:
	_rng.seed = 891428
	for sign_x: float in [-1.0, 1.0]:
		_bank(world, sign_x, false)
		_bank(world, sign_x, true)
	_flowers(world)
	var reeds := ShaderMaterial.new()
	reeds.shader = preload("res://shaders/riverbank_wind.gdshader")
	var lilies := reeds.duplicate() as ShaderMaterial
	lilies.set_shader_parameter("floating", true)
	for key: Vector3i in _batches:
		var transforms: Array = _batches[key]
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.mesh = KIT.get_item_mesh(key.z)
		if not _pools.has(key.z):
			_pools[key.z] = []
		_pools[key.z].append(mesh)
		mesh.instance_count = transforms.size()
		for i in transforms.size():
			mesh.set_instance_transform(i, transforms[i])
		var clump := MultiMeshInstance3D.new()
		clump.multimesh = mesh
		if key.z == LILIES or key.z == PADS:
			clump.material_override = lilies
		elif key.z != SHINGLE and key.z != BAR:
			clump.material_override = reeds
		clump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(clump)
	_batches.clear()


static func _crossing(z: float, creek: bool) -> bool:
	if creek:
		return absf(z - CREEK_BRIDGE) < 8.8
	return absf(z - 12.0) < 12.0 or absf(z - 350.0) < 17.0


func _bank(world: Node3D, side: float, creek: bool) -> void:
	var limit := 512.0 if creek else 1173.0
	var z := -limit
	while z < limit:
		z += _rng.randf_range(16.0, 39.0)
		if _crossing(z, creek):
			continue
		var stone := _rng.randf() < 0.29
		var drift := _rng.randf() < (0.27 if creek else 0.19) and not stone
		var count := _rng.randi_range(3, 7)
		var kind := RUSH if _rng.randf() < 0.53 else SEDGE
		for i in count:
			var v := z + _rng.randfn(0.0, 3.2)
			if _crossing(v, creek):
				continue
			var half_width: float = FortressLayout3D.STREAM_HALF if creek else world.river_width(v) * 0.5
			var center: float = world.tributary_center(v) if creek else world.river_x(v)
			var prop := kind
			var lip := _rng.randf_range(-0.53, 1.45)
			var size := _rng.randf_range(0.71, 1.36)
			if stone or (i == 0 and not drift and _rng.randf() < .53):
				prop = SHINGLE if i == 0 else BAR
				lip = _rng.randf_range(-0.89, 1.65)
				size *= 1.34 if i == 0 else 0.89
			elif drift and i < 4:
				prop = LILIES if i == 2 else PADS
				lip = -_rng.randf_range(1.35, 2.55 if creek else 3.46)
				size *= 1.21
			elif i % 3 == 0:
				prop = SEDGE
				lip += 1.41
			var p := Vector2(center + side * (half_width + lip), v)
			# Do not grow a wall of reeds across either confluence.
			if creek and absf(p.x - world.river_x(v)) < world.river_width(v) * 0.5 + 3.0:
				continue
			if not creek and absf(v) < 565.0 and absf(p.x - world.tributary_center(v)) < 7.8:
				continue
			_place(p, prop, size, _rng.randf_range(-1.5, 1.5))


func _flowers(world: Node3D) -> void:
	# Windblown patches in the wider gaps between forest belts. A valley
	# stays mostly one colour, with a few small outlying groups.
	const PATCHES := [
		Vector3(166, 579, 27), Vector3(48, 625, 28), Vector3(66, 739, 32),
		Vector3(200, 724, 24), Vector3(146, 814, 33), Vector3(-13, 539, 25),
		Vector3(57, 392, 16), Vector3(6, 446, 13), Vector3(78, 559, 25),
		Vector3(99, 385, 24), Vector3(149, 448, 33), Vector3(-67, 361, 18),
		Vector3(282, 140, 14), Vector3(96, -302, 21), Vector3(-103, -352, 24),
		Vector3(85, -510, 17), Vector3(-96, -611, 19), Vector3(-78, -823, 23),
		Vector3(456, -552, 19), Vector3(316, 167, 9), Vector3(280, 60, 24),
		Vector3(318, -17, 22), Vector3(208, 63, 14), Vector3(214, -54, 21),
		Vector3(183, 183, 15), Vector3(176, -122, 12), Vector3(-159, 143, 21),
	]
	for patch: Vector3 in PATCHES:
		var kind := _rng.randi_range(MILK, IRIS)
		for k in 5:
			var patch_center := Vector2(patch.x, patch.y) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(.2, 1.) * patch.z
			for j in _rng.randi_range(3, 7):
				var p := patch_center + Vector2(_rng.randfn(0., 3.3), _rng.randfn(0., 1.96))
				if not world.clear_for_foliage(p, 3.3) or FortressLayout3D.road_distance(p) < 3.0:
					continue
				if FortressLayout3D.in_mountain(p) or FortressLayout3D.in_field(p, 1.8) or FortressLayout3D.inside_town(p):
					continue
				if ((p - Vector2(122, 701)) / Vector2(56, 70)).length() < 1.0:
					continue
				_place(p, kind if k > 0 else MILK, _rng.randf_range(.81, 1.38), _rng.randf_range(-PI, PI))


func _place(p: Vector2, kind: int, size: float, yaw: float) -> void:
	if p.x > 258.0 and p.y > -630.0 and p.y < 32.0 and ZONES.trail_distance(p, ZONES.DUNGEON_TRAIL) < 6.75:
		return
	var key := Vector3i(floori(p.x / CHUNK), floori(p.y / CHUNK), kind)
	if not _batches.has(key):
		_batches[key] = []
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size)
	var height := 0.076 if kind == PADS or kind == LILIES else 0.009
	_batches[key].append(Transform3D(basis, Vector3(p.x, height, p.y)))


func _process(_delta: float) -> void:
	var view := get_viewport()
	var camera := view.get_camera_3d()
	if camera == null or camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		return
	var size := view.get_visible_rect().size
	var px := (size.y if camera.keep_aspect == Camera3D.KEEP_HEIGHT else size.x) / maxf(.01, camera.size)
	# Hysteresis prevents flicker as the tactical camera settles.
	var show_detail := px > (1.44 if visible else 1.67)
	if visible != show_detail:
		visible = show_detail
	var distant := px < (5.25 if _far else 4.70)
	if not visible or distant == _far:
		return
	_far = distant
	for kind: int in _pools:
		var chosen := KIT.get_item_mesh(kind + (CLOSE_COUNT if distant else 0))
		for batch: MultiMesh in _pools[kind]:
			batch.mesh = chosen
