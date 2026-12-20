extends RefCounted

const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
static var _cue: ArrayMesh
static var _split: ArrayMesh
static var _edge: ArrayMesh
static var _dust: ArrayMesh


static func guard(caster: Node3D) -> MeshInstance3D:
	if _cue == null:
		var g := Geo.new()
		for side in [0.0, PI]:
			g.arc(2.55, 0.88, side - 1.16, 2.32, Color("19717200"), Color("2ce0cda0"))
			g.arc(2.4, 0.21, side - 1.24, 2.48, Color("32c7aa"), Color("efffee"))
			g.arc(2.78, 0.11, side - 0.61, 1.22, Color("73ffe7"), Color("fffddb"))
			var p := X.rotated(Y, side)
			g.shard(p * 1.56, p * 2.6, Z * 0.38, Color("08625e"), Color("ddfff1"))
		_cue = g.bake()
	var mark := Geo.make(caster, _cue, &"PressureGuard", caster.global_position, Basis.IDENTITY)
	mark.top_level = true
	return mark


static func track(mark: MeshInstance3D, ally: Node3D, from: Vector3, t: float) -> void:
	var side := (ally.global_position - from).cross(Y)
	var radius := 1.18 - smoothstep(0.0, 1.0, t) * 0.27
	mark.global_transform = Transform3D(Geo.flat(side).scaled_local(Vector3(radius, 1, radius)), ally.global_position + Y * 0.16)
	mark.set_instance_shader_parameter(&"opacity", 0.74 + 0.26 * sin(t * PI))


static func strike(caster: Node3D, ally: Node3D) -> void:
	var cb := Geo.view(caster)
	var dir := (ally.global_position - caster.global_position).slide(Y).normalized()
	var point := caster.global_position + Y * 2.35 + dir * 1.45
	var model := caster.get("_model3d") as Node3D
	if model != null:
		var shield := model.get("shield_hand") as Node3D
		if is_instance_valid(shield) and shield.is_visible_in_tree():
			point = shield.global_position
		else:
			point = Contact.tip(model)
	Contact.burst(caster.get_parent(), point + cb.z * 1.55, "steel", 0.67)


static func hit(enemy: Node3D, direction: Vector3, blocked: bool) -> void:
	var at := Contact.impact(enemy, 2.38, 1.8)
	Contact.burst(enemy.get_parent(), at, "sun", 0.63 if blocked else 0.48)
	if blocked:
		return
	if _edge == null:
		var g := Geo.new()
		for sign_z in [-1.0, 1.0]:
			var p := Z * float(sign_z)
			g.motion(-0.04, 1.0, X * 0.17 + p * 0.42)
			g.shard(p * 0.22 - X * 1.15, X * 0.08 + p * 1.23, (X - p) * 0.15, Color("329d98"), Color("cdfde9"))
		_edge = g.bake()
	Geo.play(enemy.get_parent(), _edge, &"PressureBreak", enemy.global_position + Y * 0.21, Geo.flat(direction), 0.19)


static func line(enemy: Node3D) -> MeshInstance3D:
	if _split == null:
		var g := Geo.new()
		g.glow(X * 0.5, X * 0.55, Z * 1.48, Color("208b8dc2"))
		var points := [O, X * 0.29 - Z * 0.14, X * 0.46 + Z * 0.08, X * 0.66 - Z * 0.10, X]
		for i in points.size():
			var p: Vector3 = points[i]
			g.rail(p - Z * 0.26, p + Z * 0.26, Color("096d6e"), Color("f4ffe6"), Color("34e0dc"), i == 0)
		for flank: Vector3 in [Z, -Z]:
			var root := X * 0.14 + flank * 1.74
			var mid := X * 0.68 + flank * 1.05
			var w := flank * 0.17 + X * 0.13
			g.rail(root, root, Color("00394700"), Color("b9fbed20"), Color("042c3200"), true)
			g.rail(mid - w, mid + w, Color("0b696c"), Color("fafcdc"), Color("57ffea"), false)
			g.rail(X - w * 0.35, X, Color("15928c"), Color("e8fff4"), Color("0e5358"), false)
			g.shard(flank * 0.77, X * 0.51 + flank * 0.07, flank * 0.11, Color("48bfc2"), Color("ddfff4"))
		_split = g.bake()
	return Geo.make(enemy.get_parent(), _split, &"PressureLine", enemy.global_position, Basis.IDENTITY)


static func extend(trail: MeshInstance3D, start: Vector3, direction: Vector3, length: float) -> void:
	var axes := Geo.flat(direction).scaled_local(Vector3(length, 1, 1))
	trail.global_transform = Transform3D(axes, start + Y * 0.18 + Geo.view(trail).z * 1.35)


static func dust(enemy: Node3D, direction: Vector3, distance: float) -> void:
	if _dust == null:
		var g := Geo.new()
		for i in 5:
			var side := 1.0 if i % 2 == 0 else -1.0
			var p := Z * side * (0.16 + i * 0.14)
			var travel := Z * side * (0.62 + 0.16 * (i % 3)) + Y * (0.42 + 0.19 * i)
			g.motion(-0.07 + i * 0.037, 0.94 - (i % 3) * 0.08, travel, 0.79)
			g.glow(p, X * 0.68, Y * 0.78, Color("cb936478"))
			g.glow(p, X * 0.76, Z * 0.52, Color("ebb77d69"))
			g.shard(p - Y * 0.13, p + Y * 0.25, X * 0.115, Color("825338"), Color("f9dc9e"))
		_dust = g.bake()
	var at := enemy.global_position - direction * minf(distance * 0.5, 0.20) + Y * 0.16
	Geo.play(enemy.get_parent(), _dust, &"PressureDust", at + Geo.view(enemy).z * 0.49, Geo.flat(direction), 0.38)


static func stop_at(enemy: Node3D, direction: Vector3) -> void:
	Contact.burst(enemy.get_parent(), enemy.global_position + direction * 0.94 + Y * 0.72, "earth", 0.42)


static func fade(trail: MeshInstance3D) -> void:
	var tw := trail.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(_opacity.bind(trail), 1.0, 0.0, 0.19)
	tw.tween_callback(trail.queue_free)


static func _opacity(alpha: float, trail: MeshInstance3D) -> void:
	trail.set_instance_shader_parameter(&"opacity", alpha)
