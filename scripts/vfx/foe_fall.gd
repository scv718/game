extends RefCounted
## 적이 쓰러질 때의 그림(2026-12-26). 옛 critical_burst(6m 햇살 그림, 0.5초)를 대신한다. 하룻밤에 수백 번 나오므로 판 하나, 재질 하나만 쓴다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const LIFE := 0.36
static var _mat: ShaderMaterial
static var _quad: QuadMesh
static var _live := 0


## at = 발밑, height = 몸 높이(m)
static func play(parent: Node, at: Vector3, height: float) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://shaders/foe_fall.gdshader")
		_mat.render_priority = 8   # 스킬 그림(9부터) 아래
		_quad = QuadMesh.new()
	var card := Geo.make(parent, _quad, &"FoeFall", at + Vector3.UP * height * 0.5, Basis.from_scale(Vector3.ONE * clampf(height * 1.15, 2.6, 6.0)))
	card.material_override = _mat
	card.set_instance_shader_parameter(&"seed", randf())
	card.set_instance_shader_parameter(&"calm", 1.0 / (1.0 + 0.06 * _live))
	_live += 1
	card.tree_exiting.connect(func() -> void: _live -= 1)
	var tw := card.create_tween()
	tw.tween_method(func(t: float) -> void: card.set_instance_shader_parameter(&"t", t), 0.0, 1.0, LIFE)
	tw.tween_callback(card.queue_free)
