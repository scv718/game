extends MeshInstance3D
## XZ warning, in metres. The same dimensions are used for hit detection.

const GROUP := &"monster_telegraph_3d"
const EDGE := 0.32

static func create(parent: Node, origin: Vector3, facing: Vector3, shape: String, size: Vector2, tint: Color, radius: float) -> MeshInstance3D:
	var warning := new()
	warning.mesh = warning._make_mesh(shape, size, tint)
	warning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if radius > 0.0:
		# At the village camera angle, the gatehouse can cover the outside approach.
		var outline := MeshInstance3D.new()
		outline.mesh = warning._make_mesh(shape, size, Color(tint, tint.a * 0.56), true)
		outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		warning.add_child(outline)
	warning.set_meta("radius", radius)
	parent.add_child(warning)
	warning.global_position = origin + Vector3.UP * 0.09
	warning.rotation.y = atan2(-facing.x, -facing.z)
	warning.add_to_group(GROUP)
	return warning


func _make_mesh(shape: String, size: Vector2, tint: Color, outline_only := false) -> ArrayMesh:
	var points := _outline(shape, size)
	var center := Vector3.ZERO if shape != "line" else Vector3(0, 0, -size.y * 0.5)
	if shape == "arc":
		center.z = -size.x * 0.5
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var ia := a.move_toward(center, EDGE)
		var ib := b.move_toward(center, EDGE)
		if not outline_only:
			_triangle(surface, center, ia, ib, Color(tint, tint.a * 0.36))
		_triangle(surface, ia, a, b, tint)
		_triangle(surface, ia, b, ib, tint)
	var style := StandardMaterial3D.new()
	style.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	style.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	style.cull_mode = BaseMaterial3D.CULL_DISABLED
	style.vertex_color_use_as_albedo = true
	style.no_depth_test = outline_only
	style.render_priority = 11 if outline_only else 10
	surface.set_material(style)
	return surface.commit()


func _outline(shape: String, size: Vector2) -> PackedVector3Array:
	if shape == "line":
		return PackedVector3Array([Vector3(-size.x, 0, 0), Vector3(size.x, 0, 0),
			Vector3(size.x, 0, -size.y), Vector3(-size.x, 0, -size.y)])
	var points := PackedVector3Array()
	if shape == "arc":
		points.append(Vector3.ZERO)
		for i in 25:
			var angle := lerpf(-size.y, size.y, i / 24.0)
			points.append(Vector3(sin(angle), 0, -cos(angle)) * size.x)
	else:
		for i in 32:
			var angle := TAU * i / 32.0
			points.append(Vector3(sin(angle) * size.x, 0, -cos(angle) * size.y))
	return points


func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	for v in [a, b, c]:
		surface.set_color(tint)
		surface.add_vertex(v)
