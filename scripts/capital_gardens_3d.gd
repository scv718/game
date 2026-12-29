extends Node3D

## Decoration only. It can yield to a player road, a field, a moved service or
## a newly built wall without ever changing navigation or a plot's saved state.
const GardenPlan := preload("res://scripts/district_art/garden_plan.gd")
const LIME := preload("res://assets/production/capital/linden.res")
const BEECH := preload("res://assets/production/capital/copper_beech.res")
const YEW := preload("res://assets/production/capital/belfry_yew.res")
const ROSES := preload("res://assets/production/capital/rose_border.res")
const LILAC := preload("res://assets/production/capital/lilacs.res")
const FLOWERS := preload("res://assets/production/capital/wildflowers.res")
const PAVILION := preload("res://assets/production/capital/belvedere.res")
const ARBOR := preload("res://assets/production/capital/arbor.res")
const PARTERRE := preload("res://assets/production/capital/rosary.res")
const GALLERY := preload("res://assets/production/capital/gallery.res")
const EXCHANGE := preload("res://assets/production/capital/exchange.res")
const HALL := preload("res://assets/production/capital/summer_hall.res")
const ARMOUR_COURT := preload("res://assets/production/capital/armour_court.res")
const FRUIT_COURT := preload("res://assets/production/capital/fruit_court.res")
const RIDGES := preload("res://scripts/northern_terrain_3d.gd")
const WOODS := preload("res://scripts/natural_world_3d.gd")
const SHALE := preload("res://assets/production/capital/blue_shale.res")
const OXEYE := preload("res://assets/production/capital/oxeye.res")
const BROOM := preload("res://assets/production/capital/meadow_broom.res")
const SCREE := preload("res://assets/production/capital/ochre_scree.res")
const OATS := preload("res://assets/production/capital/wild_oats.res")
const DAISIES := preload("res://assets/production/capital/field_daisies.res")
const CROSS := PI / 2.0

signal refreshed

var use_district_plan := false
var _courts: Array[Rect2] = []
var _refresh_after := 0
var _plots: Array[Rect2] = []
var _doors: Array[Rect2] = []
var _lookouts := PackedVector4Array()
var _batches := {}
var _shadows := DistrictShadows.new()
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	add_child(_shadows)
	_random.seed = 2186
	_plan()
	_outskirts()
	_connect_world.call_deferred()
	request_refresh()


func _connect_world() -> void:
	var nav := get_tree().get_first_node_in_group(NavigationPolicy3D.SERVICE_GROUP)
	if nav != null and nav.has_signal("navigation_baked"):
		nav.connect("navigation_baked", request_refresh)

	# A new tower may arrive while the previous navmesh is still baking.
	# Clear its plot and update the approach with the next placement pass.
	var town := get_node_or_null("../../TownFill3D")
	if town != null:
		town.child_entered_tree.connect(_tower_changed)
		town.child_exiting_tree.connect(_tower_changed)


func _tower_changed(child: Node) -> void:
	if child.get_meta("town_kind", "") in ["watchtower", "mage_tower"]:
		request_refresh()


func set_streets(lots: Array[Rect2], paths: PackedVector4Array) -> void:
	_plots = lots
	_doors.clear()
	for p in paths:
		var size := Vector2(p.z, p.w)
		_doors.append(Rect2(Vector2(p.x, p.y) - size, size * 2.0))
	request_refresh()


func request_refresh() -> void:
	# Coalesce the placement, apron and nav updates. Spatial queries only run
	# after a change, when all collision shapes are inside the physics space.
	_shadows.dirty = true
	_refresh_after = Engine.get_physics_frames() + 2
	set_physics_process(true)


func _plant(mesh: Mesh, x: float, z: float, yaw := 0.0, size := 1.0) -> void:
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size)
	var xf := Transform3D(basis, Vector3(x, 0.0, z))
	var bounds: AABB = xf * mesh.get_aabb()
	var rect := Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z).grow(.16)
	if mesh in [GALLERY, EXCHANGE, HALL, ARBOR, PAVILION, PARTERRE, ARMOUR_COURT, FRUIT_COURT]:
		_courts.append(rect)
	else:
		for court in _courts:
			if court.intersects(rect):
				return
	# Resolve the source plan before batching. Positions, bounds and later
	# construction / road checks must all refer to the same destination.
	if use_district_plan and absf(x) < 134.0 and absf(z) < 131.0 and GardenPlan.POINTS.has(mesh.resource_name):
		var placed := false
		for point: Vector4 in GardenPlan.POINTS[mesh.resource_name]:
			if Vector2(x, z).distance_squared_to(Vector2(point.x, point.y)) >= 0.0001:
				continue
			rect.position += Vector2(point.z - x, point.w - z)
			x = point.z
			z = point.w
			xf.origin = Vector3(x, 0, z)
			bounds = xf * mesh.get_aabb()
			placed = true
			break
		if not placed:
			return
	# Limit the visible instance set of a batch to one district.
	var cell := Vector2i(floori((x+40.)/80.), floori((z+40.)/80.))
	var key := "%s/%s" % [mesh.resource_name, cell]
	if not _batches.has(key):
		var group := MultiMeshInstance3D.new()
		group.name = mesh.resource_name + "Cluster"
		var models := MultiMesh.new()
		models.transform_format = MultiMesh.TRANSFORM_3D
		models.mesh = mesh
		group.multimesh = models
		add_child(group)
		_shadows.plots[group] = rect
		_batches[key] = {"group":group, "positions":[], "plots":[], "active":PackedInt32Array()}
	var batch: Dictionary = _batches[key]
	_shadows.plots[batch.group] = _shadows.plots[batch.group].merge(DistrictShadows.extent(bounds))
	batch.positions.append(xf)
	batch.plots.append(rect)


func on_player_road(plot: Rect2) -> bool:
	for road in get_parent().player_roads:
		var area := plot.grow(float(road[2]))
		var cut := AABB(Vector3(area.position.x, -.5, area.position.y), Vector3(area.size.x, 1., area.size.y))
		if cut.intersects_segment(Vector3(road[0].x, 0., road[0].y), Vector3(road[1].x, 0., road[1].y)) != null:
			return true
	return false


func _clear(plot: Rect2, query: PhysicsShapeQueryParameters3D, box: BoxShape3D, space: PhysicsDirectSpaceState3D) -> bool:
	for lot in _plots:
		if plot.intersects(lot):
			return false
	for path in _doors:
		if plot.intersects(path):
			return false
	if plot.position.x < -151.:
		for trail in _lookouts:
			var lot := plot.grow(1.6)
			var span := AABB(Vector3(lot.position.x,-.5,lot.position.y), Vector3(lot.size.x,1.,lot.size.y))
			if span.intersects_segment(Vector3(trail.x,0.,trail.y), Vector3(trail.z,0.,trail.w)) != null:
				return false
	if on_player_road(plot):
		return false
	var mid := plot.get_center()
	box.size = Vector3(plot.size.x, 3.5, plot.size.y)
	query.transform = Transform3D(Basis.IDENTITY, Vector3(mid.x, 1.7, mid.y))
	return space.intersect_shape(query, 1).is_empty()


func _physics_process(_delta: float) -> void:
	# A drop can be requested from physics_frame, before the space has
	# committed the old transform's removal. Let that step finish first.
	if Engine.get_physics_frames() < _refresh_after:
		return
	set_physics_process(false)
	_lookouts = get_parent().sync_lookout_trails()
	var space := get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	query.shape = box
	query.collision_mask = CollisionLayers3D.MASK_PLACEMENT_BLOCKERS
	query.collide_with_areas = true
	for batch: Dictionary in _batches.values():
		var active := PackedInt32Array()
		for i in batch.plots.size():
			if _clear(batch.plots[i], query, box, space):
				active.append(i)
		if active == batch.active:
			continue
		batch.active = active
		var mm: MultiMesh = batch.group.multimesh
		if mm.instance_count == 0 and not active.is_empty():
			mm.instance_count = batch.positions.size()
		mm.visible_instance_count = active.size()
		for i in active.size():
			mm.set_instance_transform(i, batch.positions[active[i]])
	refreshed.emit()


func _tree(x: float, z: float, red := false, size := 1.) -> void:
	_plant(BEECH if red else LIME, x, z, _random.randf_range(-PI, PI), _random.randf_range(.929, 1.071) * size)


func _plan() -> void:
	# Raised but open-sided walks belong to the gardens. Their forecourts
	# meet the secondary lanes and are suppressed together under construction.
	_plant(ARMOUR_COURT, 39.015, 37.489, CROSS)
	_plant(FRUIT_COURT, 41.588, -36.519, CROSS)
	_plant(GALLERY, 96., 42.22, CROSS)
	_plant(GALLERY, 96., -36.12, CROSS)
	_plant(EXCHANGE, -41., -61.326, CROSS)
	_plant(HALL, -84., -38.489, CROSS)
	_plant(HALL, 41., -61.157, CROSS)
	_plant(PAVILION, -34., 65.45)
	_plant(PAVILION, 88., -63.19, PI, 1.124)
	_plant(ARBOR, 34., 65.145, 0., 1.162)
	_plant(ARBOR, -105., 45.53, PI, 1.172)
	_plant(ARBOR, 66., 44.961, PI, 1.22)
	_plant(ARBOR, -39., 45.215, PI, 1.22)
	for s in [-1.,1.]:
		_plant(PARTERRE, s*113.7, -35.37, 0., 1.019)
		for x in [22.,47.]:
			_plant(PARTERRE,x*s,66.81,0.,.822)
	# The processional route stays clear from the west gate to the manor.
	for s in [-1., 1.]:
		for x in [-119., -102., -91., -74., -55., -32., 24., 33., 56., 69.]:
			_plant(YEW, x, s * 5.53, 0., .84)
		for x in [-110., -82., -63., -43., 43., 49., 62.]:
			_plant(ROSES, x, s * 5.21, 0., .92)
		# An open green with the chapel and the drill court on opposite ends.
		for z in [62.5,76.,93.,109.,122.]:
			_tree(6.85*s,z,z==93.,1.04)
		for z in [69.5,101.,115.5]:
			_plant(ROSES, 6.78*s,z,CROSS,.959)
		for z in [-37., -55., -79., -95., -113.]:
			_plant(YEW, s*5.211, z, 0., .847)
		for z in [-64.,-104.]:
			_plant(LILAC, s*4.682, z, CROSS, .789)
		for x in [19., 34., 49.]:
			_tree(x*s,51.336,x==34.,.926)
		for x in [18.,32.,45.]:
			_tree(x*s,79.13,x==18.,.983)
			_plant(LILAC,x*s,88.76,0.,.943)
		for x in [72., 98., 115.]:
			_tree(s*x,51.235,x==72.,1.)
		for x in [36., 53., 69., 89., 111.]:
			_tree(x*s,-45.19,x==69.,1.)
		for x in [42., 76., 94.]:
			_plant(ROSES,s*x,-54.1,0.,.936)
		for x in [105., 89., 70.]:
			_plant(LILAC,s*x,60.05,0.,.932)
		for z in [16.,34.,-16.,-34.]:
			_plant(YEW, s*128.34, z, 0., 1.128)
		for z in [-56., -73.]:
			_tree(s*67.118,z,z==-73.)
	for s in [-1.,1.]:
		for x in [24., 40.]:
			_plant(ROSES,x*s,73.56,0.,1.155)
		for x in [23.,42.,54.]:
			_tree(x*s,-92.65,x==42.,1.048)
		_plant(LILAC,20.8,s*35.293, CROSS, .79)
	for p in [Vector2(-56.,-35.), Vector2(-78.,-35.), Vector2(-101.,-35.),
			Vector2(-106.,65.), Vector2(-77.,82.), Vector2(-43.,108.), Vector2(38.,109.),
			Vector2(78.,82.), Vector2(103.,70.), Vector2(-51.,33.), Vector2(-77.,34.),
			Vector2(-82.,-68.), Vector2(-97.,-77.), Vector2(77.,-80.)]:
		_tree(p.x, p.y, false, 1.113)
		_tree(p.x+5.453, p.y+4.131, false, .885)
		_plant(FLOWERS,p.x+2.861,p.y-2.957,.363)
	for p in [Vector2(76.,34.), Vector2(115.,39.), Vector2(62.,-36.),
			Vector2(105.,-66.), Vector2(-47.,-74.), Vector2(-94.,42.), Vector2(-44.,73.)]:
		_tree(p.x, p.y, true, 1.03)
	# Low borders and flowering trees around the two shopping courts.
	for p in [Vector2(25.459, 45.33), Vector2(51.358, 36.351), Vector2(65.772, 20.615),
			Vector2(66.143,-16.718), Vector2(33.724,-31.844)]:
		_tree(p.x,p.y,false,.856)
	for p in [Vector2(22.7,36.),Vector2(52.339,40.844),Vector2(69.157,-19.26),
			Vector2(62.618,23.73),Vector2(34.77,-38.525),Vector2(53.613,-39.857)]:
		_plant(FLOWERS,p.x,p.y,.56,.819)
	_plant(LILAC, 30.63, 37.912, CROSS,.971)
	_plant(ROSES, 55.867, 17.801, CROSS, .875)
	_plant(ROSES, 64.4, 31.644, CROSS, .816)
	_plant(LILAC, 62.689, -25.11, CROSS,.897)
	_plant(YEW, 53.1, 24.889, 0., 1.036)
	_plant(YEW, 32.393, -42.81, 0., 1.0)


# Individual mats are short enough to see a unit over. Place a loose group at a
# time, keeping the same clear strip for the player, the garrison and the carts.
func _bank(mesh: Mesh, x: float, z: float, angle: float, count: int, size: float) -> void:
	var slope := angle + _random.randf_range(-1.25,1.25)
	var along := Vector2(cos(slope), -sin(slope))
	var across := Vector2(-along.y, along.x)
	var dry := mesh == SCREE or (x < -144. and z > -115.)
	var fringe := OATS if dry else DAISIES
	var anchor := size*_random.randf_range(.706,1.325)
	var pieces := _random.randi_range(2,count+1)
	for j in pieces:
		var p := Vector2(x,z)
		var weight := anchor
		var art := mesh
		if j > 0:
			var offset := floorf((j+1.)*.5) * (1. if j%2 == 1 else -1.)
			p += along*offset*_random.randf_range(1.71,5.267)*size
			p += across*_random.randf_range(-4.88,4.544)*size
			if j != 1 or _random.randf() > .323:
				art = fringe
			weight *= _random.randf_range(.46,.838) if art == fringe else _random.randf_range(.493,.711)
		var margin := 3.43*weight
		if FortressLayout3D.road_distance(p) < margin + .82 or RIDGES.village_height(p) > .06:
			continue
		if not WOODS.clear_for_foliage(p, margin+.72):
			continue
		_plant(art, p.x, p.y, _random.randf_range(-PI,PI), weight)


func _outskirts() -> void:
	# East creek. Leave the open sight line from the castle to the bridge.
	for p in [Vector2(152.,-18.), Vector2(169.,-1.4),Vector2(152.,24.),Vector2(180.,34.5),
			Vector2(174.,-34.),Vector2(157.,-49.),Vector2(214.,11.),Vector2(235.,40.)]:
		_bank(OXEYE,p.x,p.y,1.173,3,1.067)
	for p in [Vector2(155.,-7.),Vector2(174.,3.5),Vector2(158.,18.6),Vector2(165.,41.),
			Vector2(237.,14.3),Vector2(254.,36.),Vector2(267.,-2.)]:
		_bank(BROOM,p.x,p.y,.18,3,.869)
	# West garrison and patrol. Patrol paths are checked again after moves.
	for p in [Vector2(-154.,-28.1),Vector2(-149.,29.),Vector2(-164.,46.),Vector2(-180.,-47.),
			Vector2(-182.,68.),Vector2(-190.,20.),Vector2(-191.,-67.),Vector2(-215.,-19.),
			Vector2(-211.,53.),Vector2(-203.,-95.),Vector2(-227.,85.),Vector2(-250.,28.),
			Vector2(-260.,-14.),Vector2(-179.,-113.),Vector2(-167.,103.),Vector2(-151.,-72.)]:
		_bank(SCREE,p.x,p.y,1.19,4,1.061)
	for p in [Vector2(-156.,10.4),Vector2(-181.,-13.),Vector2(-161.,-60.),Vector2(-159.,79.),
			Vector2(-218.,-58.),Vector2(-206.,39.),Vector2(-152.,-41.),Vector2(-196.,97.)]:
		_bank(BROOM,p.x,p.y,.742,3,.86)
	# North face. Pale strata and campanula continue the blue tone of the pass.
	for p in [Vector2(11.,-144.),Vector2(-23.,-145.),Vector2(-9.,-161.),Vector2(17.,-176.),
			Vector2(7.,-210.),Vector2(-8.,-228.),Vector2(-14.,-187.),Vector2(19.,-258.),
			Vector2(-27.,-287.),Vector2(7.,-311.),Vector2(-25.,-338.),Vector2(-7.,-360.)]:
		_bank(SHALE,p.x,p.y,1.387,4,1.197)
	# South meadows. Break the long straight road with alternating patches.
	for p in [Vector2(-13.,152.), Vector2(21.,145.),Vector2(12.,177.), Vector2(-11.,189.),
			Vector2(29.,203.),Vector2(20.,237.),Vector2(-21.,249.),Vector2(15.,278.),
			Vector2(-48.,170.),Vector2(52.,164.),Vector2(97.,137.),Vector2(-83.,141.)]:
		_bank(OXEYE,p.x,p.y,1.127,4,1.157)
	for p in [Vector2(10.,162.),Vector2(-16.,191.),Vector2(17.,199.),Vector2(-8.,221.),
			Vector2(12.,251.),Vector2(-7.,277.),Vector2(77.,149.),Vector2(-66.,148.)]:
		_bank(BROOM,p.x,p.y,1.76,3,.914)


# An orthographic camera with a deep far plane can include the whole city
# in the shadow pass even when the player is looking at the mountains.
# Follow the active camera (also the separate, paused village overview).
class DistrictShadows extends Node:
	const ART := preload("res://scripts/capital_art_3d.gd")
	var plots := {}
	var dirty := true
	var _previous := Rect2()

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = 80  # After the camera controller, before PixelView3D.
		set_process(DisplayServer.get_name() != "headless")

	func _process(_delta: float) -> void:
		var view := _ground_window(get_viewport().get_camera_3d())
		if (not dirty and view.has_area() == _previous.has_area()
				and _previous.grow(8.0).encloses(view) and view.grow(8.0).encloses(_previous)):
			return
		dirty = false
		_previous = view
		for group: MultiMeshInstance3D in plots:
			_cast(group, view, plots[group])
		for model: MeshInstance3D in get_tree().get_nodes_in_group(ART.CASTERS):
			_cast(model, view, extent(model.global_transform * model.get_aabb()))

	static func extent(bounds: AABB) -> Rect2:
		# At 13 degrees the longest shadow reaches 4.34 x the height. Allow
		# another 2 x for camera tilt and 24 units for terrain, snap and panning.
		var rect := Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
		return rect.grow(maxf(0.0, bounds.end.y) * 6.5 + 24.0)

	static func _cast(model: GeometryInstance3D, view: Rect2, reach: Rect2) -> void:
		var cast := not view.has_area() or view.intersects(reach)
		var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if model.cast_shadow != mode:
			model.cast_shadow = mode

	static func _ground_window(camera: Camera3D) -> Rect2:
		if camera == null or camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
			return Rect2()
		var ray := camera.project_ray_normal(Vector2.ZERO)
		if ray.y > -0.45:
			return Rect2()
		var screen := camera.get_viewport().get_visible_rect()
		var window := Rect2()
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			var origin := camera.project_ray_origin(screen.position + corner * screen.size)
			var hit := origin - ray * (origin.y / ray.y)
			var point := Vector2(hit.x, hit.z)
			window = Rect2(point, Vector2.ZERO) if corner == Vector2.ZERO else window.expand(point)
		return window
