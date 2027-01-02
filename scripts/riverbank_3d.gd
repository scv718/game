extends Node3D

## The survey is sampled every half metre in increasing X. Each point is
## (x, centre_z, half_width_along_z), including the bend into the main river.
const BASIN := preload("res://assets/production/countryside/watershed.res")
const FORD_X := -170.0
const FORD_RADIUS := 6.5
const STEP := .5
const BANK_MARGIN := .5
const BLOCK_TOP := 3.0
const BLOCK_BASE := -1.0
static var stream: PackedVector3Array = BASIN.get_meta("stream")
static var boundary: PackedVector2Array = BASIN.get_meta("boundary")


static func section(x: float) -> Vector3:
	var u := clampf((x - stream[0].x) / STEP, 0.0, stream.size() - 1)
	var i := mini(floori(u), stream.size() - 2)
	return stream[i].lerp(stream[i + 1], u - i)


static func in_creek(p: Vector2, margin := 0.0) -> bool:
	if p.x < stream[0].x - 3.0 - margin or p.x > stream[-1].x + 10.0 + margin:
		return false
	var local := section(p.x)
	var dz := maxf(0.0, absf(p.y - local.y) - local.z)
	if p.x < stream[0].x or p.x > stream[-1].x:
		return p.distance_to(Vector2(local.x, local.y)) <= local.z + margin
	if dz <= 0.0:
		return true
	if margin <= 0.0:
		return false
	# A radius measured across a diagonal bank covers more than its Z projection.
	var lo := maxi(0, floori((p.x - margin - stream[0].x) / STEP))
	var hi := mini(stream.size() - 1, ceili((p.x + margin - stream[0].x) / STEP))
	for i in range(lo, hi + 1):
		var a := stream[i]
		var offset := maxf(0.0, absf(p.y - a.y) - a.z)
		if (p.x - a.x) * (p.x - a.x) + offset * offset <= margin * margin:
			return true
	return false


func populate(world: Node3D) -> void:
	# Preserve both main-river passages. Construction tests the original
	# five-metre strips. Navigation stays on the five-metre bridge deck.
	var faces := PackedVector3Array()
	var end: float = world.RIVER_END
	var bridge: float = world.ROYAL_BRIDGE_Z
	for interval in [Vector2(-1155.0, 5.0), Vector2(20.0, 335.0), Vector2(365.0, 1160.0)]:
		_join(faces, _main_banks(world, interval, 5.0, 0.0))
	_body(world, "RiverBlock", faces)
	for interval in [Vector2(-end, bridge - 2.5), Vector2(bridge + 2.5, 335.0), Vector2(365.0, end)]:
		_cut(world, "RiverNavigationCut", _main_banks(world, interval, 3.0, BANK_MARGIN))

	var channel := PackedVector3Array()
	for interval in [Vector2(stream[0].x, FORD_X - FORD_RADIUS), Vector2(FORD_X + FORD_RADIUS, stream[-1].x)]:
		_join(channel, _creek_banks(interval, 0.0))
		_cut(world, "StreamNavigationCut", _creek_banks(interval, BANK_MARGIN))
	_body(world, "StreamBlock", channel)


func _main_banks(world: Node3D, extent: Vector2, step: float, margin: float) -> Array:
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var steps := ceili((extent.y - extent.x) / step)
	for j in steps + 1:
		var z := lerpf(extent.x, extent.y, float(j) / steps)
		var center: float = world.river_x(z)
		var half: float = world.river_width(z) * .5 + margin
		a.append(Vector3(center - half, BLOCK_TOP, z))
		b.append(Vector3(center + half, BLOCK_TOP, z))
	return [a, b]


func _creek_banks(extent: Vector2, margin: float) -> Array:
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	var lo := roundi((extent.x - stream[0].x) / STEP)
	var hi := roundi((extent.y - stream[0].x) / STEP)
	var sampling := 3 if margin > 0.0 else 1
	if lo == 0:
		# The half-round spring extends upstream of the first centre point.
		# Give its end a finite width so the last wall is non-degenerate.
		var src := stream[0]
		var radius := src.z + margin
		for j in range(7, 0, -1):
			var angle := .5 * PI * float(j) / 7.25
			var x := src.x - radius * sin(angle)
			var dz := radius * cos(angle)
			a.append(Vector3(x, BLOCK_TOP, src.y + dz))
			b.append(Vector3(x, BLOCK_TOP, src.y - dz))
	for i in range(lo, hi + sampling, sampling):
		var v := stream[mini(i, hi)]
		a.append(Vector3(v.x, BLOCK_TOP, v.y + v.z + margin))
		b.append(Vector3(v.x, BLOCK_TOP, v.y - v.z - margin))
		if i >= hi:
			break
	return [a, b]


func _cut(parent: Node3D, label: String, banks: Array) -> void:
	var polygon: PackedVector3Array = banks[0]
	banks[1].reverse()
	polygon.append_array(banks[1])
	for i in polygon.size():
		polygon[i].y = 0.0
	var cut := NavigationObstacle3D.new()
	cut.name = label
	cut.avoidance_enabled = false
	cut.affect_navigation_mesh = true
	cut.carve_navigation_mesh = true
	cut.height = 8.0
	cut.vertices = polygon
	parent.add_child(cut)


func _join(faces: PackedVector3Array, banks: Array) -> void:
	var left: PackedVector3Array = banks[0]
	var right: PackedVector3Array = banks[1]
	_wall(faces, right[0], left[0])
	for i in left.size() - 1:
		faces.append_array(PackedVector3Array([left[i], right[i], left[i + 1],
			right[i], right[i + 1], left[i + 1]]))
		_wall(faces, left[i], left[i + 1])
		_wall(faces, right[i + 1], right[i])
	_wall(faces, left[-1], right[-1])


func _wall(faces: PackedVector3Array, a: Vector3, b: Vector3) -> void:
	var c := Vector3(a.x, BLOCK_BASE, a.z)
	var d := Vector3(b.x, BLOCK_BASE, b.z)
	# Keep both banks outward-facing for movement approaching from dry land.
	faces.append_array(PackedVector3Array([a, b, c, b, d, c]))


func _body(parent: Node3D, label: String, faces: PackedVector3Array) -> void:
	var volume := ConcavePolygonShape3D.new()
	volume.set_faces(faces)
	var collider := CollisionShape3D.new()
	collider.shape = volume
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = CollisionLayers3D.RESOURCE
	body.collision_mask = 0
	body.add_child(collider)
	parent.add_child(body)
