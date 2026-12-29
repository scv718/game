extends RefCounted
## One flight owns one descent. A disappearing projector cannot release a captured attack.

const Ground := preload("res://scripts/gravity/ground.gd")
const Flight := preload("res://scripts/gargoyle_flight_3d.gd")
const DURATION := 0.35
var ground: Ground
var center: Vector3
var radius: float
var start: Vector3
var goal: Vector3
var age := 0.0
var pose: float
var corrected := false


static func projector(tree: SceneTree) -> Node:
	# All mounts cover the same north approach. Overlap never doubles the force.
	for orb in tree.get_nodes_in_group("gravity_orbs_3d"):
		if orb.projecting():
			return orb
	return null


static func covered(actor: CharacterBody3D) -> bool:
	var orb := projector(actor.get_tree())
	if orb == null:
		return false
	var p := actor.global_position
	p.y = 0.0
	return p.distance_to(orb.center) <= orb.RADIUS and orb.ground.judge(p) == Ground.OKAY


func capture(actor: CharacterBody3D, previous: Vector3, seconds: float) -> bool:
	var orb := projector(actor.get_tree())
	if orb == null:
		return false
	ground = orb.ground
	center = orb.center
	radius = orb.RADIUS
	var entry := ground.first_entry(previous, actor.global_position, center, radius)
	if not entry.is_finite():
		return false
	# Prefer the current footprint. A long physics tick may already have left the far side.
	start = actor.global_position
	goal = ground.resolve(start, center, radius, actor)
	if not goal.is_finite():
		start = entry
		goal = ground.resolve(start, center, radius, actor)
	if not goal.is_finite():
		return false
	pose = seconds
	actor.global_position = start
	orb.pulse = 1.0
	return true


func advance(actor: CharacterBody3D, delta: float) -> bool:
	age = minf(age + delta, DURATION)
	if is_equal_approx(age, DURATION):
		age = DURATION
	var fraction := age / DURATION
	var pos := actor.global_position
	if not ground.drop_clear(pos, goal) or (age >= DURATION and ground.judge(goal) != Ground.OKAY):
		if corrected:
			return false
		var alternative := ground.resolve(pos, center, radius, actor)
		if not alternative.is_finite():
			return false
		corrected = true
		goal = alternative
	var next := goal if age >= DURATION else start.lerp(goal, fraction * fraction)
	if actor.test_move(actor.global_transform, next - pos):
		return false
	actor.global_position = next
	actor.update_special_motion("Pounce", lerpf(pose, Flight.LAND, fraction))
	return true
