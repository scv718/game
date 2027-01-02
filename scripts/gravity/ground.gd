extends RefCounted
const Terrain = preload("res://scripts/northern_terrain_3d.gd")
const Nature = preload("res://scripts/natural_world_3d.gd")
const A := "res://assets/production/northern_terrain/"
const Profiles = [
	preload(A + "village_profile.json"),
	preload(A + "west_profile.json"),
	preload(A + "east_ridge_profile.json"),
	preload(A + "north_horizon_profile.json")
]
const BLOCK := CollisionLayers3D.MASK_ACTOR_SOLID
const RAD := NavigationPolicy3D.ACTOR_RADIUS_UNITS
const CORRECT := 2.5
const EPS := 0.0003
const UP := Vector3.UP
const OKAY := "ground"
const MARGIN := 0.08
var space: PhysicsDirectSpaceState3D:
	get:
		return door.get_world_3d().direct_space_state
var nav: RID
var door: Node3D
var floor_ray: PhysicsRayQueryParameters3D
var query: PhysicsShapeQueryParameters3D
var offsets: Array[Vector3] = []
var footprint: Array[Vector3] = []
var anchor: Vector3
var stand_off: float
## 문짝 줄에서 성벽 가운데 줄까지(문루가 깊다). 바깥 거리는 성벽에서 잰다.
var setback: float
var profiles: Array = []


func _init(g: Node3D):
	door = g
	nav = g.get_world_3d().navigation_map
	setback = setback_of(g)
	anchor = g.to_global(Vector3(0, 0, -72 - setback))
	stand_off = TownWall3D.STYLES.fortress.thick * FortressLayout3D.BUILDING_SCALE * 0.5 + RAD + 0.25
	for pr in Profiles:
		for tile in pr.data.patches:
			profiles.append(
				{
					"patches": [tile],
					"area": Rect2(tile.x, tile.z, (tile.width - 1) * tile.step, (tile.height - 1) * tile.step)
				}
			)
	floor_ray = PhysicsRayQueryParameters3D.create(UP, -UP, CollisionLayers3D.GROUND)
	floor_ray.hit_from_inside = true
	query = PhysicsShapeQueryParameters3D.new()
	var sphere = SphereShape3D.new()
	sphere.radius = RAD
	query.shape = sphere
	query.margin = 0.025
	query.collision_mask = BLOCK
	footprint.append(Vector3.ZERO)
	for i in 12:
		footprint.append(Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0)) * (RAD + MARGIN))
	for i in range(-10, 11):
		for j in range(-10, 11):
			var v = Vector3(i * 0.25, 0, j * 0.25)
			if v.length() <= CORRECT + EPS:
				offsets.append(v)
	offsets.sort_custom(func(a, b): return a.length_squared() < b.length_squared())


static func setback_of(g: Node3D) -> float:
	return FortressLayout3D.GATES[g.get_direction()].door_at if "passage_size" in g else 0.0


## 성벽 가운데 줄의 문 자리를 원점으로 한 좌표(바깥 = -Z).
func local(p: Vector3) -> Vector3:
	return door.to_local(p) + Vector3(0, 0, setback)


func height(xz: Vector2) -> float:
	var h := 0.0
	for mesh in profiles:
		if mesh.area.has_point(xz):
			h = maxf(h, Terrain._height_at(mesh.patches, xz))
	return h


func outside(p: Vector3) -> bool:
	return -local(p).z >= stand_off and not FortressLayout3D.inside_defenses(door, Vector2(p.x, p.z))


func on_map(p: Vector3) -> bool:
	return (
		WorldCoords3D.is_in_bounds_xz(p)
		and maxf(absf(p.x), absf(p.z)) < WorldCoords3D.WORLD_HALF_UNITS - RAD - MARGIN
	)


func water(p: Vector3) -> bool:
	return (
		absf(p.x - Nature.river_x(p.z)) <= Nature.river_width(p.z) * 0.5 + RAD + MARGIN
		or FortressLayout3D.in_stream(Vector2(p.x, p.z), RAD + MARGIN)
	)


func base(p: Vector3) -> String:
	if not on_map(p):
		return "bounds"
	if absf(p.y) > 0.15:
		return "raised"
	if water(p):
		return "water"
	var xz := Vector2(p.x, p.z)
	if FortressLayout3D.inside_defenses(door, xz):
		return "inside"
	if FortressLayout3D.wall_distance(xz, door) < stand_off:
		return "threshold"
	if FortressLayout3D.in_mountain(xz, RAD + MARGIN):
		return "ridge"
	var max_h := 0.0
	for v in footprint:
		var f := p + v
		var h := height(Vector2(f.x, f.z))
		max_h = maxf(h, max_h)
		if h > Terrain.WALKABLE_RISE:
			return "ridge"
		floor_ray.from = f + UP * 0.42
		floor_ray.to = f - UP * 0.26
		var hit := space.intersect_ray(floor_ray)
		if hit.is_empty() or hit.normal.y < 0.95 or absf(hit.position.y - p.y) > 0.12:
			return "no_support"
	if max_h > 0.18:
		return "slope"
	query.transform = Transform3D(Basis.IDENTITY, p + UP * (RAD + 0.06))
	query.motion = Vector3.ZERO
	var hit_list := space.intersect_shape(query, 1)
	if not hit_list.is_empty():
		return "solid"
	if not nav.is_valid() or NavigationServer3D.map_get_iteration_id(nav) < 1:
		return "nav_pending"
	var here := NavigationServer3D.map_get_closest_point(nav, p)
	if WorldCoords3D.distance_xz(here, p) > 0.30 or absf(here.y - p.y) > 0.38:
		return "nav_edge"
	return OKAY


func route(p: Vector3, start: Vector3) -> bool:
	var path := NavigationServer3D.map_get_path(nav, start, p, true)
	if (
		path.size() < 1
		or WorldCoords3D.distance_xz(path[-1], p) > 0.30
		or WorldCoords3D.distance_xz(path[0], start) > 0.30
	):
		return false
	var prev := start
	for corner in path:
		var len := prev.distance_to(corner)
		var steps := maxi(1, ceili(len / 2.0))
		for i in range(1, steps + 1):
			var x := prev.lerp(corner, float(i) / float(steps))
			if not outside(x) or absf(x.y) > 0.38:
				return false
		prev = corner
	return true


func judge(p: Vector3, connected := true) -> String:
	if not outside(p):
		return "inside" if FortressLayout3D.inside_defenses(door, Vector2(p.x, p.z)) else "threshold"
	var a := base(p)
	if a != OKAY:
		return a
	if connected and not route(p, anchor):
		return "isolated"
	return OKAY


func drop_clear(air: Vector3, p: Vector3) -> bool:
	if air.y < p.y - EPS:
		return false
	query.transform = Transform3D(Basis.IDENTITY, air + UP * (RAD + 0.06))
	query.motion = Vector3.ZERO
	if not space.intersect_shape(query, 1).is_empty():
		return false
	if air.distance_squared_to(p) <= EPS:
		return true
	query.motion = p - air
	var cast := space.cast_motion(query)
	query.motion = Vector3.ZERO
	return cast.size() == 2 and cast[0] >= 1.0 - EPS


func resolve(air: Vector3, center: Vector3, radius: float, actor: CharacterBody3D = null) -> Vector3:
	# Same 1 mm clearance as the walking body. An exact y=0 sweep touches the floor.
	var foot := Vector3(air.x, 0.001, air.z)
	if (
		not is_instance_valid(door)
		or not outside(anchor)
		or not air.is_finite()
		or not center.is_finite()
		or not on_map(foot)
		or not outside(foot)
	):
		return Vector3.INF
	if (
		foot.distance_to(center) > radius + EPS
		or not nav.is_valid()
		or NavigationServer3D.map_get_iteration_id(nav) < 1
	):
		return Vector3.INF
	for off in offsets:
		var p := foot + off
		if p.distance_to(center) > radius + EPS or not drop_clear(p, p):
			continue
		floor_ray.from = p + UP * 0.42
		floor_ray.to = p - UP * 0.26
		var hit := space.intersect_ray(floor_ray)
		if hit.is_empty():
			continue
		p.y = hit.position.y + 0.001
		if judge(p) != OKAY:
			continue
		if not drop_clear(air, p):
			continue
		if actor != null and actor.test_move(actor.global_transform, p - actor.global_position):
			continue
		return p
	return Vector3.INF


func first_entry(a: Vector3, b: Vector3, c: Vector3, r: float) -> Vector3:
	var d := Vector2(b.x - a.x, b.z - a.z)
	var o := Vector2(a.x - c.x, a.z - c.z)
	if o.length_squared() <= r * r:
		return a
	var dist := d.length_squared()
	if dist < EPS * EPS:
		return Vector3.INF
	var proj := o.dot(d)
	var det := proj * proj - dist * (o.length_squared() - r * r)
	if det < 0:
		return Vector3.INF
	var t := (-proj - sqrt(det)) / dist
	return a.lerp(b, t) if (t >= 0.0 and t <= 1.0) else Vector3.INF
