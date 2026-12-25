extends RefCounted
## 가로 베기(sword_sweep) 전용 그림(2026-12-25). 피해·판정·시점은 SwordArts3D/ElementSkills3D 그대로이고 여기는 보이는 것만 맡는다.
## 흐름: 칼끝 반짝 + 실제 판정 부채꼴 예고선 → 칼이 부채꼴을 가름(LEAD초) → 피해 순간(hit)에 초승달이 부채꼴을 꽉 채움
## → 꼬리부터 결대로 찢어지고 바람결이 더 돌아 나감 → 바닥 긁힌 자국. 결정과 비교: D:/game-art/hero-skills-20261224/SWEEP.md
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const SLASH := preload("res://shaders/skill_sweep_slash.gdshader")
const GROUND := preload("res://shaders/skill_sweep_ground.gdshader")
const HIT := preload("res://shaders/skill_sweep_hit.gdshader")
const STREAK := preload("res://assets/vfx/sweep/streak.png")
const Y := Vector3.UP
const LEAD := 0.1      # 칼이 부채꼴 한쪽 끝에서 다른 끝까지 지나가는 시간
const HOLD := 0.07     # 꽉 찬 초승달이 버티는 시간(게임 시간은 멈추지 않는다)
const LIFE := 1.5      # 긁힌 자국까지 모두 사라지는 시간(피해 뒤)
const TURN := 1.0      # +1 = 위에서 볼 때 반시계(오른쪽 → 왼쪽)로 벤다
## 칼빛 겹: [재질, 처음 반지름 배율, 끝 배율, 높이, 옆으로 기울임(도), 늦음(초), 꼬리 길이, 찢어지는 데 걸리는 시간]
## (참고: 로스트아크 슬레이어 — 꽉 찬 초승달 2장 뒤 여러 겹이 바깥으로 밀려나며 짧은 결로 찢어진다)
const BLADES := [
	["blade", 0.98, 1.05, 3.0, -8.0, 0.0, 1.25, 0.22],
	["after", 0.86, 1.02, 3.7, 3.0, 0.02, 1.0, 0.3],
	["after", 0.74, 0.92, 2.2, -15.0, 0.035, 0.9, 0.24],
]
## 바람결: [시작 반지름, 끝 반지름, 시작 높이, 끝 높이, 옆 기울임, 늦음(초), 꼬리 길이]
const WISPS := [
	[0.62, 0.86, 2.4, 3.2, 10.0, 0.0, 0.5], [0.8, 1.08, 1.6, 2.0, -6.0, 0.02, 0.65],
	[0.95, 1.2, 3.0, 4.0, 8.0, 0.045, 0.45], [0.5, 0.72, 3.4, 4.0, -12.0, 0.05, 0.55],
]
static var _mats := {}
static var _bands := {}
static var _plane: PlaneMesh
static var _quad: QuadMesh
static var _white: StandardMaterial3D


static func _material(kind: String) -> ShaderMaterial:
	if _mats.has(kind):
		return _mats[kind]
	var m := ShaderMaterial.new()
	m.shader = {"ground": GROUND, "hit": HIT}.get(kind, SLASH)
	m.render_priority = {"ground": 9, "wisp": 10, "after": 10, "blade": 11}.get(kind, 13)
	m.set_shader_parameter(&"streak", STREAK)
	match kind:
		"hit":   # 맞은 자리는 주황 불꽃이라야 흰 칼빛과 갈라져 읽힌다(로스트아크 참고)
			m.set_shader_parameter(&"c_body", Color(1.0, 0.45, 0.1))
		"after":
			m.set_shader_parameter(&"width", 0.55)
			m.set_shader_parameter(&"cover", 0.45)
			m.set_shader_parameter(&"core", 0.0)
			m.set_shader_parameter(&"energy", 1.15)
		"wisp":
			m.set_shader_parameter(&"wisp", true)
			m.set_shader_parameter(&"width", 0.7)
			m.set_shader_parameter(&"cover", 0.35)
			m.set_shader_parameter(&"energy", 1.6)
	_mats[kind] = m
	return m


## 부채꼴 띠(로컬 +Z 앞, 바깥 반지름 1). UV.x 한쪽 끝 0 → 다른 끝 1, UV.y 안쪽 0 → 바깥 1. 가운데가 살짝 솟은 접시꼴.
static func _band(angle: float) -> ArrayMesh:
	var key := roundi(angle)
	if _bands.has(key):
		return _bands[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 48
	var rows := 4
	for j in rows + 1:
		var v := float(j) / rows
		var r := lerpf(0.28, 1.0, v)
		for i in cols + 1:
			var u := float(i) / cols
			var a := deg_to_rad(angle) * (u - 0.5)
			st.set_uv(Vector2(u, v))
			st.add_vertex(Vector3(sin(a) * r, 0.16 * (1.0 - v * v), cos(a) * r))
	for j in rows:
		for i in cols:
			var a := j * (cols + 1) + i
			var b := a + cols + 1
			for k in [a, b, a + 1, a + 1, b, b + 1]:
				st.add_index(k)
	_bands[key] = st.commit()
	return _bands[key]


static func _mesh(parent: Node, mesh: Mesh, kind: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = &"Sweep_" + kind
	mi.mesh = mesh
	mi.material_override = _material(kind)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	parent.add_child(mi)
	mi.set_instance_shader_parameter(&"seed", randf())
	return mi


static func play(parent: Node, caster: Node3D, origin: Vector3, dir: Vector3, reach: float, angle: float, hit: float) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO or not is_instance_valid(parent):
		return
	var root := Node3D.new()
	root.name = &"SweepSlash"
	parent.add_child(root)
	root.add_to_group(&"skill_vfx_3d")
	# 로컬 +Z = 앞, 로컬 X = 칼이 나아가는 쪽
	root.global_transform = Transform3D(Basis(Y.cross(d) * TURN, Y, d), origin)
	if _plane == null:
		_plane = PlaneMesh.new()
		_plane.size = Vector2(2.1, 2.1)
	var ground := _mesh(root, _plane, "ground")
	ground.transform = Transform3D(Basis.from_scale(Vector3(reach, 1.0, reach)), Y * 0.12)
	_material("ground").set_shader_parameter(&"half_angle", deg_to_rad(angle * 0.5))
	ground.set_instance_shader_parameter(&"reach", reach)
	var band := _band(angle + 16.0)   # 양끝은 셰이더가 가늘게 지우므로 꽉 찬 부분이 실제 각도와 같다
	var blades: Array[MeshInstance3D] = []
	for b in BLADES:
		blades.append(_mesh(root, band, b[0]))
	var wisps: Array[MeshInstance3D] = []
	for w in WISPS:
		wisps.append(_mesh(root, band, "wisp"))
	var start := hit - LEAD
	# 카메라 쪽으로 당기면 화면 자리는 그대로이고(직교 카메라) 적 몸에 덜 가린다
	var near := root.global_basis.inverse() * Geo.view(parent).z * 1.4
	var step := func(now: float) -> void:
		ground.set_instance_shader_parameter(&"tele", smoothstep(0.0, 0.05, now) * (1.0 - smoothstep(hit, hit + 0.14, now)))
		ground.set_instance_shader_parameter(&"open", 1.15 * smoothstep(0.0, 0.09, now))
		ground.set_instance_shader_parameter(&"front", _front(now - start) * 1.12)
		ground.set_instance_shader_parameter(&"age", clampf((now - hit) / LIFE, 0.0, 1.0))
		for i in blades.size():
			var b: Array = BLADES[i]
			var t: float = now - start - b[5]
			var mi := blades[i]
			mi.visible = t > 0.0 and t < LEAD + HOLD + b[7]
			if mi.visible:
				var out := 1.0 - pow(1.0 - clampf((t - LEAD * 0.5) / 0.4, 0.0, 1.0), 2.0)
				mi.transform = Transform3D(Basis(Vector3.BACK, deg_to_rad(b[4])).scaled(Vector3.ONE * reach * lerpf(b[1], b[2], out)), Y * b[3] + near)
				mi.set_instance_shader_parameter(&"front", _front(t) + maxf(0.0, t - LEAD) * 0.7)
				mi.set_instance_shader_parameter(&"trail", b[6])
				mi.set_instance_shader_parameter(&"erode", smoothstep(LEAD + HOLD * 0.7, LEAD + HOLD + b[7], t))
				mi.set_instance_shader_parameter(&"heat", 1.0 - smoothstep(LEAD + HOLD * 0.6, LEAD + HOLD + 0.09, t))
		for i in wisps.size():
			var w: Array = WISPS[i]
			var t: float = (now - start - 0.03 - w[5]) / 0.52
			var mi := wisps[i]
			mi.visible = t > 0.0 and t < 1.0
			if mi.visible:
				var out := 1.0 - pow(1.0 - t, 2.2)
				mi.transform = Transform3D((Basis(Y, 0.35 * out) * Basis(Vector3.BACK, deg_to_rad(w[4]))).scaled(Vector3.ONE * reach * lerpf(w[0], w[1], out)), Y * lerpf(w[2], w[3], out))
				mi.set_instance_shader_parameter(&"front", 1.25 * out)
				mi.set_instance_shader_parameter(&"trail", w[6])
				mi.set_instance_shader_parameter(&"erode", smoothstep(0.3, 1.0, t))
	step.call(0.0)
	var tw := root.create_tween()
	tw.tween_method(step, 0.0, hit + LIFE, hit + LIFE)
	tw.tween_callback(root.queue_free)
	_glint(parent, caster, origin)
	# 칼이 지나가는 차례대로 먼지와 불티가 칼이 가는 쪽으로 날린다
	for k in 4:
		var u := (k + 0.5) / 4.0
		var out := d.rotated(Y, deg_to_rad(angle) * (u - 0.5) * TURN)
		var tangent := Y.cross(out) * TURN
		var at := origin + out * reach * 0.8
		var when := start + LEAD * u
		var puff: GPUParticles3D = PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(out, tangent + out * 0.5 + Y * 0.25), at + Y * 0.25), Vector3(reach * 0.14, 0.0, 0.3), 4, 0.7, Vector2(2.2, 3.6), Vector2(3.0, 6.0), 0.0, 20.0, 0.0, when, 0.9, Vector2.ZERO, 4.0)
		puff.material_override = _dust()
		_sparks(parent, "steel_spark", at + Y * 1.0, tangent + out * 0.4 + Y * 0.25, 7, 0.35, Vector2(8.0, 15.0), 24.0, when)
	PRO.flash(parent, origin + d * reach * 0.6 + Y * 2.0, Color("dfe6ff"), 1.3, reach + 2.0, 0.03, 0.18, hit - 0.05)


## 첫 사용 끊김 막기(ElementSkills3D.warm_up이 게임 시작 때 한 번 부른다). 몸을 밝히는 재질은 정점 형식마다 따로 준비되므로
## 적 모델 39종이 쓰는 세 형식(몸, 무기, 압축된 무기)의 삼각형에 씌워 그린다. 빼먹으면 첫 명중 프레임이 20~70ms 멈칫한다.
static func warm(parent: Node, at: Vector3, target: Node3D) -> void:
	play(parent, null, at, Vector3.RIGHT, 5.2, 110.0, 0.18)
	land(parent, target, Vector3.RIGHT)
	var body := Node3D.new()
	parent.add_child(body)
	body.global_position = at + Y
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.LEFT, Y, Vector3.RIGHT])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var skinned := arrays.duplicate()
	skinned[Mesh.ARRAY_BONES] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	skinned[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	for form in [[arrays, 0], [arrays, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES], [skinned, 0]]:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, form[0], [], {}, form[1])
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		if form[0] == skinned:
			var bones := Skeleton3D.new()
			bones.add_bone("b")
			body.add_child(bones)
			bones.add_child(mi)
			mi.skin = bones.create_skin_from_rest_transforms()
			mi.skeleton = NodePath("..")
		else:
			body.add_child(mi)
	_whiten(body, null, parent)


## 칼 앞머리 자리(0~1): 힘이 실리며 빨라진다.
static func _front(t: float) -> float:
	return pow(clampf(t / LEAD, 0.0, 1.0), 1.25)


static func _sparks(parent: Node, kind: String, at: Vector3, along: Vector3, n: int, life: float, speed: Vector2, spread: float, delay: float) -> void:
	var y := along.normalized()
	var p: GPUParticles3D = PRO.emitter(parent, kind, Transform3D(PRO._dir_basis(y.cross(Y).normalized(), y), at), 0.25, n, life, Vector2(0.09, 0.17), speed, 14.0, spread, 0.0, delay, 1.0)
	# 공용 불티는 가장자리가 딱 잘려 멀리서 흰 네모로 보인다(METEOR_v5.md) → 부드러운 긴 바늘
	p.material_override = _tuned(kind, {&"edge_soft": 0.9, &"streak": 9.0}, 12)


## 공용 입자 재질을 건드리지 않고 이 기술만 쓰는 사본을 한 번 만들어 계속 쓴다.
static func _tuned(kind: String, values: Dictionary, priority: int) -> ShaderMaterial:
	if not _mats.has(kind):
		var m := PRO.material(kind).duplicate() as ShaderMaterial
		for key in values:
			m.set_shader_parameter(key, values[key])
		m.render_priority = priority
		_mats[kind] = m
	return _mats[kind]


## 옅고 부드러운 흙먼지
static func _dust() -> ShaderMaterial:
	return _tuned("quake_dust", {&"edge_soft": 0.9, &"opacity": 0.42, &"erode_from": 0.1}, 9)


static func _card(parent: Node, at: Vector3, size: float, cut: float, turn: float) -> MeshInstance3D:
	if _quad == null:
		_quad = QuadMesh.new()
	var mi := _mesh(parent, _quad, "hit")
	mi.add_to_group(&"skill_vfx_3d")
	mi.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * size), at)
	mi.set_instance_shader_parameter(&"cut", cut)
	mi.set_instance_shader_parameter(&"turn", turn)
	return mi


## 칼끝 반짝임: 손과 함께 움직이는 실제 칼끝을 따라간다.
static func _glint(parent: Node, caster: Node3D, origin: Vector3) -> void:
	var model: Node3D = caster.get("_model3d") if is_instance_valid(caster) else null
	var ref: WeakRef = weakref(model)
	var card := _card(parent, origin + Y * 3.0, 3.0, 0.0, 0.0)
	var tw := card.create_tween()
	tw.tween_method(func(t: float) -> void:
		var m: Node3D = ref.get_ref()
		if m != null and m.is_inside_tree():
			card.global_position = Contact.tip(m) + Geo.view(card).z * 0.6
		card.set_instance_shader_parameter(&"t", t), 0.0, 1.0, 0.13)
	tw.tween_callback(card.queue_free)


## 맞은 적 하나: 벤 방향의 칼금과 별살 + 몸 전체 밝은 번쩍 + 불티 + 그림만 짧게 밀렸다 돌아오는 떨림(위치·판정은 그대로).
## size = 크기 배율, cut = 칼이 지나간 방향(비우면 옆으로).
static func land(parent: Node, target: Node3D, dir: Vector3, size := 1.0, cut := Vector3.ZERO) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var along := Y.cross(d) * TURN if cut == Vector3.ZERO else cut.normalized()
	var cb := Geo.view(parent)
	var at := contact(target, 2.6)
	var card := _card(parent, at + cb.z * 0.5, randf_range(4.6, 5.4) * size, 1.0, atan2(along.dot(cb.y), along.dot(cb.x)) + randf_range(-0.3, 0.3))
	var tw := card.create_tween()
	tw.tween_method(func(t: float) -> void: card.set_instance_shader_parameter(&"t", t), 0.0, 1.0, 0.24)
	tw.tween_callback(card.queue_free)
	_sparks(parent, "gold_spark", at, along + d * 0.5 + Y * 0.3, roundi(10 * size), 0.4, Vector2(7.0, 15.0), 32.0, 0.0)
	react(parent, target, (d * 0.5 + along * Vector3(0.35, 0.0, 0.35)) * minf(size, 1.0))


static func contact(target: Node3D, height: float) -> Vector3:
	var at := Contact.impact(target, height)
	if target.get("_monster_model") != null:   # 공용 계산은 카메라를 보는 그림 기준이라 서 있는 3D 적은 머리 위로 뜬다 → 몸 중앙으로
		at += (Y - Geo.view(target).y) * height
	return at


## 맞은 몸: 온몸이 번쩍이고 그림만 shove(m)만큼 밀렸다 돌아온다(위치·판정은 그대로).
static func react(parent: Node, target: Node3D, shove: Vector3) -> void:
	var visual := target.get("_visual") as Node3D
	if visual == null or not visual.is_inside_tree():
		return
	_whiten(visual, target.get("_sprite") as AnimatedSprite3D, parent)
	var push := visual.get_parent_node_3d().global_basis.inverse() * shove
	var last := [Vector3.ZERO]
	var jolt := visual.create_tween()
	jolt.tween_method(func(t: float) -> void:
		var off := push * (1.0 - t) * (1.0 - t) * cos(t * 15.0)
		visual.position += off - last[0]   # 더한 만큼만 되돌려 다른 움직임과 겹쳐도 어긋나지 않는다
		last[0] = off, 0.0, 1.0, 0.2)


static func _whiten(visual: Node3D, sprite: AnimatedSprite3D, parent: Node) -> void:
	if sprite != null and sprite.sprite_frames != null:
		var g := Sprite3D.new()
		g.texture = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		for key in [&"centered", &"offset", &"pixel_size", &"billboard", &"texture_filter", &"flip_h"]:
			g.set(key, sprite.get(key))
		g.shaded = false
		g.modulate = Color(2.0, 1.6, 1.1, 0.42)
		g.render_priority = 9
		parent.add_child(g)
		g.global_transform = sprite.global_transform
		g.add_to_group(&"skill_vfx_3d")
		var fade := g.create_tween()
		fade.tween_interval(0.05)
		fade.tween_property(g, "modulate:a", 0.0, 0.05)
		fade.tween_callback(g.queue_free)
		return
	if _white == null:
		_white = StandardMaterial3D.new()
		_white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_white.blend_mode = BaseMaterial3D.BLEND_MODE_ADD   # 더하는 빛이라야 몸의 명암이 남는다
		_white.albedo_color = Color(1.0, 0.85, 0.65, 0.38)
	var lit: Array[MeshInstance3D] = []
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.is_visible_in_tree() and mi.material_overlay == null:
			mi.material_overlay = _white
			lit.append(mi)
	var tw := visual.create_tween()
	tw.tween_interval(0.065)
	tw.tween_callback(func() -> void:
		for mi in lit:
			if is_instance_valid(mi) and mi.material_overlay == _white:
				mi.material_overlay = null)
