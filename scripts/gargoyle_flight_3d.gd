extends RefCounted
## Pounce moves the CharacterBody3D. The clip only poses the stone wings and limbs.

const LIFT := 0.40
const DIVE := 1.30
const LAND := 1.65
const HEIGHT := 3.8
const RANGE := 15.0
static var _shadow_mesh: PlaneMesh


static func destination(unit: CharacterBody3D, defenders: Array[Node3D]) -> Vector3:
	var here := unit.global_position
	if is_instance_valid(unit._weight_shift) or is_instance_valid(unit._pressure_shift):
		return Vector3.INF
	var goal: Vector3
	if not defenders.is_empty():
		# Do not skip a front defender to dive onto someone farther back.
		goal = defenders[0].global_position
	else:
		# The last surge can reach an already breached gate. Use its position
		# only as an exterior landmark. The slam deals no extra siege damage.
		if not unit._has_final:
			return Vector3.INF
		var gate: Node3D = unit._find_route_gate(unit._final_target, false)
		if gate == null:
			return Vector3.INF
		var town: bool = gate.has_method("front")
		var axis: Vector3 = gate.global_basis.z if town else unit.ENTRY_AXES[unit.direction]
		# The west gatehouse is 2.5 times wider than the other gates. Land
		# outside its roof silhouette in the defense camera, then walk in.
		var width: float = gate.passage_size.x if "passage_size" in gate else 9.0
		var depth := (gate.global_position - here).dot(axis)
		var least := WorldCoords3D.distance_xz(gate.global_position, gate.front()) + 3.0 if town else 5.0
		var clearance := clampf(depth - 10.0, least, maxf(least, width * 1.4))
		goal = gate.global_position - axis * clearance
		if depth <= clearance:
			return Vector3.INF
	goal.y = here.y
	var distance := here.distance_to(goal)
	if distance < 3.0 or distance > RANGE:
		return Vector3.INF
	# An open or destroyed door has no collider. Crossing it is still a ground move.
	if unit.get_tree().has_group("world3d"):
		if FortressLayout3D.inside_defenses(unit, Vector2(here.x, here.z)) or FortressLayout3D.inside_defenses(unit, Vector2(goal.x, goal.z)):
			return Vector3.INF
	if unit.test_move(unit.global_transform, goal - here):
		return Vector3.INF
	return goal


static func advance(unit: CharacterBody3D, origin: Vector3, mark: Vector3, seconds: float) -> bool:
	if unit.is_eclipse_bound() or is_instance_valid(unit._weight_shift) or is_instance_valid(unit._pressure_shift):
		return false
	if seconds <= LIFT:
		return true
	# Keep the advertised ground point fixed. Ease out of the crouch, carry
	# horizontal momentum through both strokes, then accelerate into the dive.
	var t := clampf((seconds - LIFT) / (LAND - LIFT), 0.0, 1.0)
	var next := origin.lerp(mark, t * t * (1.8 - 0.8 * t))
	var ground := unit.global_transform
	ground.origin.y = origin.y
	# Sweep the full ground footprint even at the crest. A palisade placed
	# after the warning must still stop the attack, including on a long tick.
	if unit.test_move(ground, next - ground.origin):
		return false
	var rise := 1.0 - pow(1.0 - clampf((seconds - LIFT) / 0.45, 0.0, 1.0), 2.0)
	var dive := clampf((seconds - DIVE) / (LAND - DIVE), 0.0, 1.0)
	next.y += HEIGHT * rise * (1.0 - dive * dive)
	if unit.test_move(unit.global_transform, next - unit.global_position):
		return false
	unit.global_position = next
	return true


## The body mesh has no dynamic shadow in the raid. Keep a soft footprint
## under the moving body, separate from the fixed orange landing ring.
static func project_shadow(warning: Node3D, foot: Vector3, height: float) -> void:
	if not is_instance_valid(warning) or height <= 0.0:
		return
	if _shadow_mesh == null:
		var fade := GradientTexture2D.new()
		fade.fill = GradientTexture2D.FILL_RADIAL
		fade.fill_from = Vector2(0.5, 0.5)
		fade.fill_to = Vector2(1.0, 0.5)
		fade.gradient = Gradient.new()
		fade.gradient.colors = PackedColorArray([Color(0.05, 0.025, 0.09, 0.72), Color(0.05, 0.025, 0.09, 0.0)])
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = fade
		_shadow_mesh = PlaneMesh.new()
		_shadow_mesh.size = Vector2(8.0, 5.4)
		_shadow_mesh.material = mat
	var shadow := warning.get_node_or_null(^"FlightShadow") as MeshInstance3D
	if shadow == null:
		shadow = MeshInstance3D.new()
		shadow.name = &"FlightShadow"
		shadow.mesh = _shadow_mesh
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		warning.add_child(shadow)
	shadow.global_position = foot + Vector3.UP * 0.055
	shadow.transparency = 0.3 * height / HEIGHT
