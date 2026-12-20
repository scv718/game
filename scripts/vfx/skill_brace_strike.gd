extends RefCounted

## 자루가 닿는 쪽은 짧은 미색 눌림, 버틴 쪽은 자루 앞에서 튀는 주황 쇳조각이다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const O := Vector3.ZERO
const INK := Color("352638")
const BRASS := Color("c68952")
const BONE := Color("fff0cb")
const STEEL := Color("becee4")
const HOT := Color("ff751e")
const EDGE := Color(1.22, 1.07, 0.72)
static var _meshes := {}
static var _sounds := {}


static func _mesh(kind: StringName) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var g := Geo.new()
	match kind:
		&"knock":
			# 자루 길이만큼의 직선과 압축된 두 면. 베기용 궤적은 쓰지 않는다.
			g.shard(-X * 1.75, X * 0.48, Y * 0.22, INK, BONE, 0.75)
			g.shard(-X * 1.44, X * 0.42, Y * 0.14, STEEL, BONE, 0.74)
			g.glow(O, X * 1.22, Y * 0.84, Color(BONE, 0.61))
			for i in [-1, 1]:
				g.motion(0.0, 0.84, X * 0.47 + Y * i * 0.38)
				g.shard(-X * 0.14, Vector3(0.44, 0.84 * i, 0), X * 0.16, STEEL, BONE)
				g.motion(0.08, 0.82, Vector3(-0.58, i * 0.18, 0))
				g.shard(Vector3(-1.42, i * 0.32, 0), Vector3(-0.02, i * 0.37, 0), Y * 0.074, BRASS, BONE)
		&"ready":
			# 작은 황동 받침은 몸 가까이에만 남긴다. 폭발과 파편은 실제 피해 감소에만 쓴다.
			for i in [-1, 1]:
				var p := Vector3(0.025, i * 0.055, 0)
				var q := Vector3(-0.36, i * 0.75, 0)
				g.shard(p - Y * 0.27 * i, q + Y * 0.09 * i, X * 0.30, INK, INK, 0.44)
				g.shard(p - Y * 0.14 * i, q, X * 0.19, BRASS, BONE, 0.4)
			g.shard(-0.58 * X, -0.14 * X, Y * 0.19, BRASS, BONE)
		&"block":
			g.glow(O, X * 1.96, Y * 2.10, Color(HOT, 0.86))
			g.shard(-X * 0.72, X * 0.81, Y * 0.42, HOT, EDGE)
			for i in [-1, 1]:
				g.shard(-X * 0.13, Vector3(-0.54, 1.05 * i, 0), X * 0.24, HOT, EDGE, 0.34)
			# 가벼운 쇳조각이 접점에서 위아래로 튀다 낙하한다.
			for i in 9:
				var a := [-1.34, -1.02, -0.38, 0.08, 0.62, 0.96, 1.31, 1.87, 2.25][i] as float
				var d := Vector3(cos(a), sin(a), 0)
				var dist := 1.1 + 0.43 * ((i * 5) % 4)
				var side := Vector3(-d.y, d.x, 0)
				g.motion(0.017 * (i % 4), 0.82 + 0.078 * (i % 3), d * dist, 0.53 + 0.47 * (i % 3))
				g.shard(d * 0.06, d * (0.75 + 0.2 * (i % 3)), side * 0.165, Color("ce4017"), HOT)
				g.shard(d * 0.18, d * (0.64 + 0.17 * (i % 3)), side * 0.095, HOT, EDGE)
				g.glow(d * 0.42, d * 0.72, side * 0.39, Color(HOT, 0.5))
	_meshes[kind] = g.bake()
	return _meshes[kind]


static func _toward(actor: Node3D, enemy: Node3D) -> Vector3:
	return (enemy.global_position - actor.global_position).slide(Y).normalized()


static func _facing(actor: Node3D, enemy: Node3D) -> Basis:
	var view := Geo.view(actor)
	return Geo.along(_toward(actor, enemy).slide(view.z), view)


## 입체 적의 가슴과 어깨가 접점을 가릴 때 같은 화면 좌표에서만 앞으로 꺼낸다.
## 근접 판정과 무기 소켓, 원근 카메라의 월드 위치는 그대로다.
static func _clear_body(enemy: Node3D, point: Vector3) -> Vector3:
	var model := enemy.get("_monster_model") as Node3D
	if model == null:
		return point
	var cam := enemy.get_viewport().get_camera_3d()
	if cam == null or cam.projection != Camera3D.PROJECTION_ORTHOGONAL:
		return point
	var eye := cam.global_basis.z.normalized()
	var height := float(model.get("display_height"))
	var front := height * (maxf(eye.y, 0.0) + 0.29 * eye.slide(Y).length())
	return point + eye * maxf(0.0, front - eye.dot(point - enemy.global_position))


static func _guard_point(caster: MercenaryActor3D, enemy: Node3D) -> Vector3:
	var view := Geo.view(caster)
	var dir := _toward(caster, enemy)
	var p := caster.global_position + view.y * 3.75 + dir * 1.88
	var model := caster._model3d
	if model != null and model.weapon_hand != null and model.weapon_hand.visible:
		var grip := model.weapon_hand.global_position
		if grip.distance_squared_to(caster.global_position) < 100.0:
			p = grip + dir * 0.50
	return _clear_body(enemy, p + view.z * 3.2)


## 도끼의 축은 손 소켓의 +Y를 따라 날 쪽으로 향한다. 반대쪽 자루 끝을 실제 메시에서 잰다.
static func _haft_end(grip: Node3D) -> Vector3:
	var bottom := 0.0
	var inverse := grip.global_transform.affine_inverse()
	for node in grip.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var box := (inverse * part.global_transform) * part.get_aabb()
		bottom = minf(bottom, box.position.y)
	return grip.global_transform * (Y * bottom)


static func knock(caster: MercenaryActor3D, enemy: EnemyActor3D) -> void:
	var hit := _guard_point(caster, enemy).lerp(Contact.impact(enemy, 3.3, 2.5), 0.43)
	var model := caster._model3d
	if model != null and model._rig.get("kind") == "axe" and model.weapon_hand != null and model.weapon_hand.visible:
		hit = _haft_end(model.weapon_hand)
	hit = _clear_body(enemy, hit)
	Geo.play(caster, _mesh(&"knock"), &"BraceKnock", hit, _facing(caster, enemy), 0.16, 0.0, 0.24).top_level = true
	_play(caster, false)


static func ready_mark(parent: Node3D, caster: MercenaryActor3D, enemy: EnemyActor3D) -> MeshInstance3D:
	return Geo.make(parent, _mesh(&"ready"), &"BraceGrip", _guard_point(caster, enemy), _facing(caster, enemy))


static func follow(mark: MeshInstance3D, caster: MercenaryActor3D, enemy: EnemyActor3D, left: float) -> void:
	mark.global_transform = Transform3D(_facing(caster, enemy), _guard_point(caster, enemy))
	mark.set_instance_shader_parameter(&"opacity", smoothstep(0.0, 0.11, left))


static func block(caster: MercenaryActor3D, enemy: EnemyActor3D) -> void:
	var p := _guard_point(caster, enemy)
	Geo.play(caster, _mesh(&"block"), &"BraceBlock", p, _facing(caster, enemy), 0.245, 0.0, 0.29).top_level = true
	_play(caster, true)


static func _play(caster: Node, metal: bool) -> void:
	var manager := caster.get_node_or_null(^"/root/AudioManager")
	if manager != null:
		manager.play_sfx(sound(metal), -6.0 if metal else -8.5)


## 짧은 나무 타격과 금속성 울림. 두 소리 모두 첫 재생 뒤 PCM을 재사용한다.
static func sound(metal: bool) -> AudioStreamWAV:
	if _sounds.has(metal):
		return _sounds[metal]
	var length := 0.208 if metal else 0.132
	var rate := 24000
	var rng := RandomNumberGenerator.new()
	rng.seed = 9025
	var pcm := PackedByteArray()
	pcm.resize(roundi(rate * length) * 2)
	for i in pcm.size() >> 1:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		var wave := noise * exp(-144.0 * t)
		if metal:
			wave += (sin(TAU * 1062.0 * t) * 0.68 + sin(TAU * 1689.0 * t) * 0.43 + sin(TAU * 2781.0 * t) * 0.23) * exp(-23.0 * t)
			wave += sin(TAU * 338.0 * t) * 0.81 * exp(-49.0 * t)
		else:
			wave += sin(TAU * (141.0 * t + 0.78 * (1.0 - exp(-113.0 * t)))) * exp(-32.0 * t)
			wave += (sin(TAU * 465.0 * t) * 0.53 + 0.23 * noise) * exp(-64.0 * t)
		var env := smoothstep(0.0, 0.0014, t) * (1.0 - smoothstep(length - 0.024, length, t))
		pcm.encode_s16(i * 2, roundi(32000.0 * tanh(wave * env)))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = rate
	sample.data = pcm
	_sounds[metal] = sample
	return sample
