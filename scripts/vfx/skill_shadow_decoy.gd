extends Node3D

## 충돌체·체력·진영이 없는 외형만 만든다. 이동과 소멸은 시전의 물리 시간에 맞춘다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const VEIL := preload("res://shaders/skill_shadow_decoy.gdshader")
const PURPLE := Color("9752f5")
const GLINT := Color("c9fff9")
const RUN := 0.44
const FADE := 0.26

var _model: MercModel3D
var _sprite: AnimatedSprite3D
var _sprite_mat: ShaderMaterial
var _origin: Vector3
var _goal: Vector3
var _duration: float
var _trail_at := 0.08
var _dissolving := false


static func play(root: Node3D, caster: Node3D, duration: float) -> Node3D:
	var echo := new()
	echo.name = "ShadowEcho"
	root.add_child(echo)
	echo.add_to_group(&"skill_vfx_3d")
	echo._origin = caster.global_position
	echo._goal = root.global_position
	echo._duration = duration
	echo._dress(str(caster.get("_vfx_look")), MercSwords3D.borrowed(caster.get("merc_data")))
	echo.advance(0.0, 0.0)
	return echo


func _dress(look: String, sword := "") -> void:
	_model = MercModel3D.attach(self, null, look, sword)
	if _model != null:
		for mat in _model._mats:
			var source: Variant = mat.get_shader_parameter("tex")
			mat.shader = VEIL
			mat.next_pass = null
			mat.set_shader_parameter("tex", source)
			mat.render_priority = 10
		for mesh in _model.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return
	_sprite = MercSprite3D.attach(self, null, look)
	if _sprite == null:
		_sprite = MercSprite3D.attach(self, null, "dagger_shadow_scout")
	if _sprite != null:
		_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_sprite_mat = ShaderMaterial.new()
		_sprite_mat.shader = VEIL
		_sprite_mat.render_priority = 10
		_sprite_mat.set_shader_parameter("sprite", true)
		var frame := _sprite.sprite_frames.get_frame_texture(_sprite.animation, 0) as AtlasTexture
		_sprite_mat.set_shader_parameter("tex", frame.atlas)
		_sprite.material_override = _sprite_mat


func _point(t: float) -> Vector3:
	return _origin.lerp(_goal, 1.0 - pow(1.0 - clampf(t / RUN, 0.0, 1.0), 1.45))


func advance(age: float, delta: float) -> void:
	global_position = _point(age)
	var facing := (_goal - _origin).slide(Vector3.UP).normalized()
	var speed := _origin.distance_to(_goal) / RUN if age < RUN else 0.0
	var opacity := 1.0 - smoothstep(_duration - FADE, _duration, age)
	if _model != null:
		rotation.y = atan2(-facing.x, -facing.z)
		_model.update(speed, delta)
		_model._sheath(true)
		for mat in _model._mats:
			mat.set_shader_parameter("age", age)
			mat.set_shader_parameter("strength", opacity)
	elif _sprite != null:
		MercSprite3D.update(_sprite, facing, speed)
		_sprite_mat.set_shader_parameter("age", age)
		_sprite_mat.set_shader_parameter("strength", opacity)
	if age >= _trail_at and _trail_at <= RUN:
		_wisp(_point(age - 0.15), global_position)
		_trail_at += 0.08
	if not _dissolving and age >= _duration - FADE:
		_dissolving = true
		_scatter()


## 낮은 화살표 셋이 적 발밑에서 새 진행 방향으로 흐른다.
static func turn(root: Node3D, start: Vector3, goal: Vector3) -> void:
	var g := Geo.new()
	var dir := (goal - start).slide(Vector3.UP).normalized()
	var arm := Vector3.UP.cross(dir) * 1.12
	for j in 3:
		var p := dir * (1.2 + 1.35 * j) + Vector3.UP * 0.26
		g.motion(j * 0.11, 0.74, dir * 1.24)
		g.shard(p - arm, p + dir, arm * 0.46, PURPLE, GLINT)
		g.shard(p + arm, p + dir, -arm * 0.46, PURPLE, GLINT)
	Geo.play(root, g.bake(), "ShadowTurn", start + Geo.view(root).z * 2.5, Basis.IDENTITY, 0.49, 0.025, 0.55)


func _wisp(start: Vector3, end: Vector3) -> void:
	var g := Geo.new()
	var up := Geo.view(self).y
	var side := Vector3.UP.cross((end - start).normalized())
	for band in 2:
		for i in 10:
			var t := i / 9.0
			var width := 0.55 * sin(PI * t)
			var p := (end - start) * t + Vector3.UP * (0.48 + 0.37 * band + width)
			p += side * (0.58 * cos(4.2 * t + 2.0 * band))
			g.rail(p - up * width, p + up * width, Color(PURPLE, 0.04),
				GLINT if band == 0 else Color("e396ff"), Color(PURPLE, 0.12), i == 0)
	Geo.play(get_parent(), g.bake(), "ShadowStep", start + Geo.view(self).z * 1.5, Basis.IDENTITY, 0.22, 0.0, 0.16)


func _scatter() -> void:
	var g := Geo.new()
	var camera := Geo.view(self)
	for i in 16:
		var a := TAU * i / 16.0
		var dir := camera.x * cos(a) + camera.y * sin(a)
		g.motion(0.025 * (i % 3), 0.95, dir * (1.8 + fmod(i * 1.7, 2.4)) + camera.y * 0.85, 0.6)
		var p := dir * 0.65
		g.shard(p, p + dir * (0.75 + absf(cos(i * 4.2)) * 1.1), camera.z.cross(dir) * 0.33, PURPLE, GLINT)
	Geo.play(get_parent(), g.bake(), "ShadowScatter", _goal + camera.y * 3.0 + camera.z * 4.5, Basis.IDENTITY, FADE, 0.0, 0.4)
