extends Node3D
class_name MercModel3D

## Tripo 3D 용병(2026-12-19). 외형(look)에 3D 모델이 있으면 도트 스프라이트 대신 이걸 쓴다.
## 모델·무기·rigs.json은 D:/Tools/trellis2/capture_tripo_walk.gd 캡처에서 맞춘 값 그대로다(DUMP_ONLY=1로 뽑음):
## 무기마다 붙는 뼈와 그 뼈 기준 위치·회전이 들어 있어 여기선 계산 없이 붙인다.
## - 대기·공격: 무기를 손에, 이동: 허리·등에 넣는다.
## - 지팡이·손 방패는 손목을 따라 돌지 않는다(지팡이는 머리가 위, 방패는 세워서 몸 바깥). 매 프레임 그리기 직전에 맞춘다.
## - 화면은 무조명 텍스처 + 외곽선(스프라이트도 무조명이라 밤낮 표현이 같다).

const DIR := "res://assets/production/ai_mercs/models/tripo/"
const HEIGHT := 6.9 * 1.25   # 캡처와 같은 키(도트 스프라이트 크기에 맞춘 값)
const OUTLINE := 0.012
const OUTLINE_PUSH := 0.4
const RIM := 0.5
const BASE_SPEED := 15.0   # 캡처에서 달리기 재생 속도를 맞춘 이동 속도(unit/s)
const MOVE_THRESHOLD := 0.05
const STAFF_TILT := 0.15
const TILT := deg_to_rad(30.0)   # 카메라 쪽으로 몸을 뒤로 젖힌다(내려다보는 카메라에서도 얼굴·몸이 보이게, 캡처와 같은 값)
const SAT := 1.1   # 텍스처 채도·대비(캡처와 같은 값)
const CON := 1.2

static var _rigs := {}
static var _graded: Shader
static var _outline_shader: Shader

var _model: Node3D
var _skel: Skeleton3D
var _player: AnimationPlayer
var _rig: Dictionary
var _idle := &""
var _run := &""
var _attack := &""
var _attack_left := 0.0
var _mats: Array[ShaderMaterial] = []
var weapon_hand: Node3D
var weapon_back: Node3D
var shield_hand: Node3D
var shield_back: Node3D


static func _load_rigs() -> Dictionary:
	if _rigs.is_empty() and FileAccess.file_exists(DIR + "rigs.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "rigs.json"))
		if data is Dictionary:
			_rigs = data
	return _rigs


static func has_look(look: String) -> bool:
	return _load_rigs().has(look) and ResourceLoader.exists(DIR + look + ".glb")


## visual 아래에 3D 모델을 붙이고 body_mesh를 숨긴다. 모델이 없으면 null(호출부는 스프라이트로 간다).
static func attach(visual: Node3D, body_mesh: MeshInstance3D, look: String) -> MercModel3D:
	if visual == null or not has_look(look):
		return null
	var scene := load(DIR + look + ".glb") as PackedScene
	if scene == null:
		return null
	var m := MercModel3D.new()
	m.name = "MercModel3D"
	m._rig = _rigs[look]
	visual.add_child(m)
	if not m._build(scene.instantiate()):
		m.queue_free()
		return null
	if body_mesh != null:
		body_mesh.visible = false
	return m


func _build(model: Node3D) -> bool:
	_model = model
	rotation.y = PI / 2   # Tripo 모델 정면 +X -> Visual 정면 -Z
	add_child(_model)
	for mi in _model.find_children("Icosphere*", "MeshInstance3D", true, false):   # Tripo 내보내기에 딸려 오는 구
		mi.free()
	var found := _model.find_children("*", "AnimationPlayer", true, false)
	var skels := _model.find_children("*", "Skeleton3D", true, false)
	if found.is_empty() or skels.is_empty():
		return false
	_player = found[0]
	_skel = skels[0]
	# 크기: 키를 HEIGHT로, 가로 중심을 원점에, 발을 원점 높이에(캡처와 같은 계산)
	var aabb := AABB()
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var rel := Transform3D.IDENTITY   # 모델 기준 변환(트리 밖에서도 되게 부모를 따라 곱한다)
		var n: Node = mi
		while n != _model and n is Node3D:
			rel = (n as Node3D).transform * rel
			n = n.get_parent()
		var b: AABB = rel * mi.get_aabb()
		aabb = b if aabb.size == Vector3.ZERO else aabb.merge(b)
		mi.extra_cull_margin = 50.0   # 스킨 메시는 쉬는 자세 상자로 잘려 몸이 사라질 수 있다
	var outline := _outline_material(OUTLINE * aabb.size.y)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		_shade(mi, outline)
	var mc := aabb.get_center()
	for ch in _model.get_children():
		if ch is Node3D:
			ch.position -= Vector3(mc.x, 0, mc.z)
	var sc := HEIGHT / aabb.size.y
	_model.scale = Vector3.ONE * sc
	_model.position.y = -aabb.position.y * sc
	# 클립
	_idle = StringName(_rig.get("idle", ""))
	_run = StringName(_rig.get("run", ""))
	_attack = StringName(_rig.get("attack", ""))
	for c in [_idle, _run]:
		if _player.has_animation(c):
			_player.get_animation(c).loop_mode = Animation.LOOP_LINEAR
	if _player.has_animation(_run):
		_strip_root(_player.get_animation(_run))
	# 무기
	for key in ["weapon_hand", "weapon_back", "shield_hand", "shield_back"]:
		if _rig.has(key):
			var file: String = _rig["weapon2"] if key.begins_with("shield") else _rig["weapon"]
			set(key, _weapon(_rig[key], DIR + "weapons/" + file + ".glb", outline, _dynamic(key)))
	_sheath(false)
	if _player.has_animation(_idle):
		_player.play(_idle)
	return true


func _dynamic(key: String) -> bool:
	return key == "shield_hand" or (key == "weapon_hand" and _rig.get("staff", false))


func _enter_tree() -> void:
	if not RenderingServer.frame_pre_draw.is_connected(_upright):
		RenderingServer.frame_pre_draw.connect(_upright)


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_upright):
		RenderingServer.frame_pre_draw.disconnect(_upright)


## 매 물리 틱: 이동 속도로 대기/달리기를 고르고, 달릴 땐 무기를 넣는다. 공격 중엔 그대로 둔다.
func update(speed: float, delta: float) -> void:
	if _player == null:
		return
	if _attack_left > 0.0:
		_attack_left -= delta
		if _attack_left > 0.0:
			return
	var moving := speed > MOVE_THRESHOLD
	var clip := _run if moving else _idle
	if moving:
		_player.speed_scale = float(_rig.get("run_speed", 1.0)) * clampf(speed / BASE_SPEED, 0.5, 1.8)
	else:
		_player.speed_scale = 1.0
	if _player.current_animation != clip and _player.has_animation(clip):
		_player.play(clip, 0.12)
	_sheath(moving)


## 공격 한 번: 무기를 꺼내 공격 클립을 처음부터 재생한다. 공격 간격보다 길면 빨리 돌린다.
func play_attack(interval: float) -> void:
	if _player == null or not _player.has_animation(_attack):
		return
	var length := _player.get_animation(_attack).length
	var dur := clampf(interval * 0.95, 0.5, length)
	_player.speed_scale = length / dur
	_player.play(_attack, 0.05)
	_player.seek(0.0, true)
	_attack_left = dur
	_sheath(false)


func set_flash(on: bool) -> void:
	for mat in _mats:
		mat.set_shader_parameter("flash", 0.55 if on else 0.0)


func _sheath(on: bool) -> void:
	for n in [weapon_hand, shield_hand]:
		if n != null:
			n.visible = not on
	for n in [weapon_back, shield_back]:
		if n != null:
			n.visible = on


func _bone_pos(bone: String) -> Vector3:
	return (_skel.global_transform * _skel.get_bone_global_pose(_skel.find_bone(bone))).origin


## 지팡이(머리가 위, 살짝 앞으로)·손 방패(세워서 가슴->손 바깥을 보게, 손보다 조금 바깥)를 그리기 직전에 맞춘다.
func _upright() -> void:
	if _skel == null or not is_visible_in_tree():
		return
	# 바라보는 방향(Visual yaw)은 그대로, 화면 오른쪽 축으로 몸을 카메라 쪽으로 젖힌다
	var yaw := (get_parent() as Node3D).global_rotation.y + PI / 2
	var cam := get_viewport().get_camera_3d()
	var vy := cam.global_rotation.y if cam != null else 0.0
	var right := Vector3(sin(vy + PI / 2), 0, cos(vy + PI / 2))
	global_basis = Basis(right, -TILT) * Basis(Vector3.UP, yaw)
	var f := _model.global_basis.x.normalized()
	var face := Vector3(f.x, 0, f.z).normalized()
	if weapon_hand != null and weapon_hand.visible and weapon_hand.top_level:
		var dir := (Vector3.UP + face * STAFF_TILT).normalized()
		var rot := Basis(Quaternion(weapon_hand.get_meta("axis_up") as Vector3, dir))
		weapon_hand.global_transform = Transform3D(rot.scaled(Vector3.ONE * float(weapon_hand.get_meta("k"))), _bone_pos("R_Hand"))
	if shield_hand != null and shield_hand.visible:
		var hand := _bone_pos("L_Hand")
		var out := hand - _bone_pos("Spine02")
		out.y = 0
		var n := (out.normalized() + face * 0.4).normalized() if out.length() > 0.001 else face
		var rot := Basis(Vector3.UP, Vector3.RIGHT.signed_angle_to(n, Vector3.UP)) * Basis(Quaternion(shield_hand.get_meta("axis_up") as Vector3, Vector3.UP))
		shield_hand.global_transform = Transform3D(rot.scaled(Vector3.ONE * float(shield_hand.get_meta("k"))), hand + n * HEIGHT * 0.07)


func _weapon(d: Dictionary, path: String, outline: ShaderMaterial, dynamic: bool) -> Node3D:
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var w: Node3D = scene.instantiate()
	for mi in w.find_children("Icosphere*", "MeshInstance3D", true, false):
		mi.free()
	for mi in w.find_children("*", "MeshInstance3D", true, false):
		_shade(mi, outline)
	var att := BoneAttachment3D.new()
	att.bone_name = d["bone"]
	_skel.add_child(att)
	var pivot := Node3D.new()
	att.add_child(pivot)
	pivot.add_child(w)
	var b: Array = d["basis"]
	var o: Array = d["origin"]
	var mp: Array = d["mesh_pos"]
	var au: Array = d["axis_up"]
	w.position = Vector3(mp[0], mp[1], mp[2])
	pivot.set_meta("axis_up", Vector3(au[0], au[1], au[2]))
	pivot.set_meta("k", float(d["k"]))
	if dynamic:
		pivot.top_level = true   # 위치·방향은 _upright가 정한다
	else:
		pivot.transform = Transform3D(Basis(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]), Vector3(b[6], b[7], b[8])), Vector3(o[0], o[1], o[2]))
	return pivot


func _shade(mi: MeshInstance3D, outline: ShaderMaterial) -> void:
	if mi.mesh == null:
		return
	for si in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(si) as StandardMaterial3D
		if src == null:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = _graded_shader()
		mat.set_shader_parameter("tex", src.albedo_texture)
		mat.set_shader_parameter("tint", src.albedo_color)
		mat.set_shader_parameter("rim", RIM)
		mat.set_shader_parameter("sat", SAT)
		mat.set_shader_parameter("con", CON)
		mat.next_pass = outline
		mi.set_surface_override_material(si, mat)
		_mats.append(mat)


func _outline_material(width: float) -> ShaderMaterial:
	if _outline_shader == null:
		_outline_shader = Shader.new()
		_outline_shader.code = """
shader_type spatial;
render_mode unshaded, cull_front, skip_vertex_transform;
uniform float width;
uniform float push;
uniform vec3 line_col = vec3(0.011, 0.008, 0.016);
void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX + NORMAL * width, 1.0);
	v.z -= push;
	VERTEX = v.xyz;
	NORMAL = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() { ALBEDO = line_col; }
"""
	var mat := ShaderMaterial.new()
	mat.shader = _outline_shader
	mat.set_shader_parameter("width", width)
	mat.set_shader_parameter("push", OUTLINE_PUSH)
	return mat


static func _graded_shader() -> Shader:
	if _graded == null:
		_graded = Shader.new()
		_graded.code = """
shader_type spatial;
render_mode unshaded;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float rim = 0.0;
uniform float flash = 0.0;
uniform float sat = 1.0;
uniform float con = 1.0;
void fragment() {
	vec3 c = texture(tex, UV).rgb * tint.rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, sat);
	c = (c - 0.18) * con + 0.18;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	c *= 1.0 - rim * f;
	c = mix(c, vec3(0.9, 0.15, 0.1), flash);
	ALBEDO = clamp(c, 0.0, 1.0);
}
"""
	return _graded


## 달리기 클립의 엉덩이 직선 이동(루트 모션)을 뺀다(제자리 달리기, 캡처와 같은 계산). 같은 클립에 두 번 해도 결과가 같다.
func _strip_root(anim: Animation) -> void:
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		var n := anim.track_get_key_count(t)
		if n < 2:
			return
		var p0: Vector3 = anim.track_get_key_value(t, 0)
		var p1: Vector3 = anim.track_get_key_value(t, n - 1)
		var bone := _skel.find_bone(String(anim.track_get_path(t).get_concatenated_subnames()))
		var rest: Vector3 = _skel.get_bone_rest(bone).origin if bone >= 0 else p0
		for k in n:
			var p: Vector3 = anim.track_get_key_value(t, k)
			anim.track_set_key_value(t, k, rest + (p - p0) - (p1 - p0) * float(k) / float(n - 1))
		return
