extends MeshInstance3D

const BARRIER := preload("res://shaders/skill_fire_barrier.gdshader")
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const QUAD := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
const GROUND_HEIGHT := 0.16

static var _mesh: ArrayMesh
var _timer: SceneTreeTimer
var _duration: float


static func play(parent: Node, center: Vector3, normal: Vector3, span: float, depth: float, duration: float) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion():
		return
	if not center.is_finite() or not normal.is_finite() or not Vector3(span, depth, duration).is_finite():
		return
	if minf(span, depth) <= 0.0 or duration <= 0.0:
		return
	var outward := Vector3(normal.x, 0.0, normal.z).normalized()
	if outward.is_zero_approx():
		outward = Vector3.FORWARD
	if _mesh == null:
		_mesh = _build()
	var barrier := new()
	barrier.name = &"FireBarrier"
	barrier.mesh = _mesh
	barrier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	barrier.process_mode = Node.PROCESS_MODE_PAUSABLE
	# All layers stay inside the hit rectangle. Vertex animation only adds height.
	barrier.custom_aabb = AABB(Vector3(-0.5, 0.0, -0.5), Vector3(1.0, 5.0, 1.0))
	parent.add_child(barrier)
	barrier.top_level = true
	var basis := Basis(Vector3.UP.cross(outward) * span, Vector3.UP, outward * depth)
	barrier.global_transform = Transform3D(basis, center + Vector3.UP * GROUND_HEIGHT)
	barrier.add_to_group(&"skill_vfx_3d")
	barrier._duration = duration
	# Use the same pausable physics clock as the first-contact scan in ElementSkills3D.
	barrier._timer = parent.get_tree().create_timer(duration, false, true)
	barrier._timer.timeout.connect(barrier._expire)
	barrier.set_instance_shader_parameter(&"remaining", duration)
	if not PRO.legacy:
		# 2026-12-23 상용 게임식: 네모난 셰이더 판 대신 갈라진 땅 + 연속 그림 불길·연기·불티. 노드와 타이머(판정·정지)는 그대로.
		barrier.mesh = null
		PRO.fire_strip(parent, center, outward, span, depth, duration)


func _process(_delta: float) -> void:
	var left := _timer.time_left
	set_instance_shader_parameter(&"age", _duration - left)
	set_instance_shader_parameter(&"remaining", left)


func _expire() -> void:
	hide()
	queue_free()


static func _card(st: SurfaceTool, layer: float, seed_value: float, pivot: Vector3) -> void:
	for i in [0, 1, 2, 0, 2, 3]:
		var uv: Vector2 = QUAD[i]
		st.set_uv(uv)
		st.set_uv2(Vector2(layer, seed_value))
		st.add_vertex(Vector3(uv.x - 0.5, 0.0, uv.y - 0.5) if layer == 0.0 else pivot)


static func _build() -> ArrayMesh:
	# One shared surface. UV2 packs the layer and a stable phase for each card.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_card(st, 0.0, 0.0, Vector3.ZERO)
	var rng := RandomNumberGenerator.new()
	rng.seed = 263
	for row in 3:
		var count: int = [9, 12, 10][row]
		for i in count:
			var x := (i + rng.randf_range(0.26, 0.74)) / count - 0.5
			var z := (1 - row) * 0.26 + rng.randf_range(-0.105, 0.105)
			var h := rng.randf_range(1.02, 2.04)
			if row == 0:
				h = 2.85 + 0.96 * sin(2.41 * i + 0.94)
			elif row == 1:
				h = 2.36 + 1.13 * sin(i * 3.83 + 0.36)
			_card(st, 1.0, rng.randf(), Vector3(x, h, z))
	for i in 32:
		var p := Vector3((i + 0.5) / 32.0 - 0.5, rng.randf_range(2.56, 4.53), rng.randf_range(-0.36, 0.36))
		_card(st, 2.0, rng.randf(), p)
	var mat := ShaderMaterial.new()
	mat.shader = BARRIER
	mat.render_priority = 11
	st.set_material(mat)
	return st.commit()
