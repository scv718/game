extends RefCounted
## Standard round gate at the town's main approach. Local +Z faces
## town. The layout calls this "west", the HUD calls it the north gate.
## Library entries 0/30/70/100 are the gatehouse, +1/+2 are its leaves.
## Entries 200..207 are the four independent bays on either side.
const SHAPES := preload("res://scenes/visual/ward_gate.res")
const THRESHOLD := preload("res://assets/production/westmarch/west_threshold.res")
const CLEAR_WIDTH := 22.5
const MESH_LENGTH := 10.9
const GATE_HALF_SPAN := 24.75  # Half the passage plus one tower.
const BAYS := 4
const CURTAIN := preload("res://scenes/visual/ward_curtain.res")
const LONG_RUN := 13.9


class Surface extends MeshInstance3D:
	func _ready() -> void:
		var clock := get_node_or_null("/root/GameTime")
		if clock:
			clock.phase_changed.connect(_phase)
			_phase(clock.get_phase(), 0)

	func _phase(phase: int, _day: int) -> void:
		var clock := get_node_or_null("/root/GameTime")
		set_instance_shader_parameter(&"evening", 1.0 if clock and phase == clock.Phase.NIGHT else 0.0)


## SiegeTarget3D derives its cached attack box from visible meshes. A wider
## buttress must not change attack reach. Reuse the original section's local
## box even after moving, rotating or damaging it. Mounted devices keep their
## own real extents. Only intact pre-placed stone bodies receive this adapter.
class Section extends StaticBody3D:
	var face: MeshInstance3D
	var original: AABB
	var frame: Node3D

	func siege_bounds() -> AABB:
		if has_meta(SiegeTarget3D.META_BOUNDS):
			return get_meta(SiegeTarget3D.META_BOUNDS)
		var result := AABB(global_position, Vector3.ZERO)
		var found := false
		for child: VisualInstance3D in find_children("*", "VisualInstance3D", true, false):
			if not child.is_visible_in_tree() or child is Light3D or child is GPUParticles3D:
				continue
			var local := original if child == face else child.get_aabb()
			var body := frame if child == face and is_instance_valid(frame) else child
			var box := body.global_transform * local
			if box.size.length_squared() > 0.0001:
				result = result.merge(box) if found else box
				found = true
		set_meta(SiegeTarget3D.META_BOUNDS, result)
		return result


static func is_main_gate(gate: Gate3D, width: float) -> bool:
	return gate.get_direction() == "west" and is_equal_approx(width, CLEAR_WIDTH) \
			and gate.basis.z.dot(Vector3.RIGHT) > 0.9999


static func house(gate: Node3D, scale: float) -> MeshInstance3D:
	var shell := Surface.new()
	shell.name = "Gatehouse"
	gate.add_child(shell)
	var paving := BuildingDressing3D.add_detail(shell, THRESHOLD)
	paving.scale = Vector3.ONE * scale
	# Gate3D builds its house deferred, usually after the district ground.
	var districts := gate.get_tree().get_first_node_in_group("town_districts_3d") if gate.is_inside_tree() else null
	if districts:
		districts.quarter.paving.bind_threshold(paving)
	return shell


## Keep both pivots, including an in-progress swing, on a damage transition.
## Return true only when the caller must set the initial open/closed pose.
static func update(gate: Node3D, shell: Node3D, pivots: Array[Node3D], stage: int, hinge: Vector2) -> bool:
	(shell as MeshInstance3D).mesh = SHAPES.get_item_mesh(stage)
	if stage == 0:
		for pivot in pivots:
			pivot.hide()
			gate.remove_child(pivot)
			pivot.queue_free()
		pivots.clear()
		return false
	var initial := pivots.is_empty()
	for i in 2:
		if initial:
			var pivot := Node3D.new()
			pivot.name = "DoorPivotL" if i == 0 else "DoorPivotR"
			pivot.position = Vector3(-hinge.x if i == 0 else hinge.x, 0.0, hinge.y)
			var gate_leaf := Surface.new()
			gate_leaf.name = "Leaf"
			gate_leaf.set_instance_shader_parameter(&"ward_anchor", Vector4(pivot.position.x, 0, hinge.y, 1))
			pivot.add_child(gate_leaf)
			gate.add_child(pivot)
			pivots.append(pivot)
		(pivots[i].get_node("Leaf") as MeshInstance3D).mesh = SHAPES.get_item_mesh(stage + 1 + i)
	return initial


## Called while assembling the town ring, before the piece enters the
## scene. Player-built walls and other rings continue to use their own models.
static func fit(piece: StaticBody3D, main: Vector2, ends: int = 0) -> void:
	if piece.get_script() != null or piece.has_meta("player_wall"):
		return
	var span := float(piece.get_meta("wall_length"))
	if span <= 0.0:
		return
	if piece.basis.z.dot(Vector3.RIGHT) < 0.9999:
		if main.is_equal_approx(FortressLayout3D.TOWN_GATES[0] * FortressLayout3D.DISTRICT_SPACING):
			_fit_curtain(piece, span, ends)
		return
	var first_center := GATE_HALF_SPAN + span * 0.5
	var local := piece.position - Vector3(main.x, 0.0, main.y)
	var offset := local.dot(piece.basis.x)
	var slot := roundi((absf(offset) - first_center) / span)
	if slot < 0 or slot >= BAYS or absf(local.x) > 0.02:
		return
	if absf(absf(offset) - first_center - slot * span) > 0.02:
		return
	var stock := piece.get_child(0) as Node3D
	if not stock or not stock.has_meta("wall_visual"):
		return
	var bounds := AABB()
	for part: MeshInstance3D in stock.find_children("*", "MeshInstance3D", true, false):
		var local_xf := part.transform
		var p := part.get_parent()
		while p != piece:
			local_xf = (p as Node3D).transform * local_xf
			p = p.get_parent()
		var box := local_xf * part.get_aabb()
		bounds = bounds.merge(box) if bounds.has_volume() else box
	if not bounds.has_volume():
		return
	piece.set_script(Section)
	var section := piece as Section
	# Compensate for the art scale in local space so damage tilt and sink
	# still move the original attack box along with the visible wall.
	var stretch := span / MESH_LENGTH
	bounds.position.x /= stretch
	bounds.size.x /= stretch
	section.original = bounds
	var panel := Surface.new()
	panel.name = "Curtain"
	# Only stretch the facing. Siege bounds still use the original wall mesh.
	panel.scale.x = stretch
	panel.mesh = SHAPES.get_item_mesh(200 + slot + (BAYS if offset > 0 else 0))
	panel.set_instance_shader_parameter(&"ward_anchor", Vector4(offset, 0, 0, 0))
	panel.set_meta("wall_visual", true)
	section.face = panel
	stock.free()
	section.add_child(panel)
	section.move_child(panel, 0)


## Keep the stock scaled pivot. Its original mesh bounds remain authoritative
## for targeting, even on a diagonal after sinking or tilting a damaged bay.
static func _fit_curtain(piece: StaticBody3D, span: float, ends: int) -> void:
	var stock := piece.get_child(0) as Node3D
	if not stock or not stock.has_meta("wall_visual"):
		return
	var bounds := AABB()
	for part: MeshInstance3D in stock.find_children("*", "MeshInstance3D", true, false):
		var local_xf := part.transform
		var parent := part.get_parent()
		while parent != stock:
			local_xf = (parent as Node3D).transform * local_xf
			parent = parent.get_parent()
		var box := local_xf * part.get_aabb()
		bounds = bounds.merge(box) if bounds.has_volume() else box
	if not bounds.has_volume():
		return
	piece.set_script(Section)
	var section := piece as Section
	section.frame = stock
	section.original = bounds
	for part in stock.get_children():
		part.free()
	var panel := Surface.new()
	panel.name = "Curtain"
	var nominal := LONG_RUN if span >= 12.0 else MESH_LENGTH
	panel.scale = Vector3(span / nominal, 1, 1) / stock.scale
	panel.mesh = CURTAIN.get_item_mesh(ends + (4 if span >= 12.0 else 0))
	var arc := piece.position.dot(piece.basis.x)
	panel.set_instance_shader_parameter(&"ward_anchor", Vector4(arc, 0, 0, 0))
	section.face = panel
	stock.add_child(panel)
