extends Node3D
class_name MercModel3D

## Tripo 3D 용병(2026-12-19). 외형(look)에 3D 모델이 있으면 도트 스프라이트 대신 이걸 쓴다.
## 기본 부착값은 capture_tripo_walk.gd에서 가져온다. motion_set이 있으면 전용 클립과 손바닥 기준점을 쓴다.
## 공격은 stance 라이브러리에서 교대로 고르며, release 표식에서 전투 판정과 발사 위치를 맞춘다.
## - 대기·공격: 무기를 손에, 이동: 허리·등에 넣는다.
## - 지팡이는 머리가 위로 가게 한다. 아린은 손에 붙인 지팡이의 기울기를 클립에서 정한다. 방패는 세워서 몸 바깥에 둔다.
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
var _motion_turn := 0
var _motions: Array = []
var release_time := 0.0
var current_motion := &""
var _windup_target := 0
var _windup_clock := 0.0
var _windup_frame := -1
var _fired_frame := -1
var _tick_seconds := 1.0 / 60.0
var _mats: Array[ShaderMaterial] = []
var _aegis := 0.0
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
	var path := DIR + String(_rigs[look].get("motion_skin", look + ".glb"))
	if not ResourceLoader.exists(path):
		path = DIR + look + ".glb"
	var scene := load(path) as PackedScene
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
	if _rig.has("motion_set"):
		var path := DIR + "motions/" + String(_rig.motion_set) + ".res"
		if ResourceLoader.exists(path):
			var library := load(path) as AnimationLibrary
			if library != null and library.has_animation(&"guard"):
				_player.add_animation_library(&"stance", library)
				for entry in _rig.strikes:
					if library.has_animation(entry.name):
						_motions.append(StringName("stance/" + String(entry.name)))
				_idle = &"stance/guard"
	_sheath(false)
	if _player.has_animation(_idle):
		_player.play(_idle)
	return true


func _dynamic(key: String) -> bool:
	return key == "shield_hand" or (key == "weapon_hand" and _rig.get("staff", false) and not _rig.get("animated_grip", false))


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
	if delta > 0.0:
		_tick_seconds = delta
	if _windup_target != 0:
		_windup_clock += delta
		if Engine.get_physics_frames() - _windup_frame > 1 or speed > MOVE_THRESHOLD:
			cancel_windup()
	# 타격 직후 이동 명령이 오면 고정 발 자세를 끌지 않고 바로 달리기로 전환한다.
	if speed > MOVE_THRESHOLD and not _motions.is_empty():
		_attack_left = 0.0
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
	if _player == null:
		return
	current_motion = _attack
	if not _motions.is_empty():
		current_motion = _motions[_motion_turn % _motions.size()]
		_motion_turn += 1
	if not _player.has_animation(current_motion):
		return
	var anim := _player.get_animation(current_motion)
	var length := anim.length
	var dur := minf(length, maxf(0.08, interval * 0.95)) if not _motions.is_empty() else clampf(interval * 0.95, 0.5, length)
	_player.speed_scale = length / dur
	release_time = anim.get_marker_time(&"release") / _player.speed_scale if anim.has_marker(&"release") else 0.0
	_player.play(current_motion, 0.05)
	_player.seek(0.0, true)
	_attack_left = dur
	_sheath(false)


func has_strikes() -> bool:
	return not _motions.is_empty()


func cancel_windup() -> void:
	if _windup_target != 0:
		_windup_target = 0
		_attack_left = 0.0
		_motion_turn = maxi(0, _motion_turn - 1)


func ready_to_strike(target: Node, cooldown: float, interval: float) -> bool:
	if _motions.is_empty():
		return cooldown <= 0.0
	if not is_instance_valid(target):
		cancel_windup()
		return false
	var id := target.get_instance_id()
	if _windup_target != id:
		cancel_windup()
		var upcoming := _player.get_animation(_motions[_motion_turn % _motions.size()])
		var duration := minf(upcoming.length, maxf(0.08, interval * 0.95))
		var lead := upcoming.get_marker_time(&"release") * duration / upcoming.length
		# 재사용 대기시간과 준비 시간을 같은 물리 틱으로 올림한다.
		var lead_ticks := ceilf((lead - 0.00001) / _tick_seconds)
		if cooldown > lead_ticks * _tick_seconds + 0.000001:
			return false
		play_attack(interval)
		_windup_clock = 0.0
		_windup_target = id
	_windup_frame = Engine.get_physics_frames()
	if cooldown > 0.0 or _windup_clock + 0.00001 < release_time:
		return false
	_windup_target = 0
	_fired_frame = _windup_frame
	_player.seek(_player.get_animation(current_motion).get_marker_time(&"release"), true)
	_skel.force_update_all_bone_transforms()
	_upright()
	return true


func released_now() -> bool:
	return _fired_frame == Engine.get_physics_frames()


func tip_position() -> Vector3:
	if weapon_hand == null:
		return global_position
	var axis: Vector3 = weapon_hand.get_meta("axis_up")
	var offset := (weapon_hand.get_child(0) as Node3D).position
	return weapon_hand.global_transform * (offset + axis * 0.50)


## 발테르의 보호를 받는 동료는 갑옷과 무기 실루엣에만 은빛을 두른다.
func set_aegis(strength: float) -> void:
	if is_equal_approx(_aegis, strength):
		return
	_aegis = strength
	for mat in _mats:
		mat.set_shader_parameter("aegis", strength)


## 모션에 기록된 발사·타격 표식까지 남은 시간. 준비를 취소한 경우에도 0이다.
func time_to_release() -> float:
	return maxf(0.0, release_time - _windup_clock) if _windup_target != 0 else 0.0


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


## 무기 손잡이가 통과하는 손바닥 안의 점이다.
func _palm(side: String) -> Vector3:
	var data: Array = _rig.get("palm_l", [0,0,0]) if side == "L" else _rig.weapon_hand.origin
	var pose := _skel.get_bone_global_pose(_skel.find_bone(side + "_Hand"))
	return _skel.global_transform * (pose * Vector3(data[0], data[1], data[2]))


## 지팡이와 손 방패의 수직축을 화면에 보이는 몸과 맞춘다.
func _upright() -> void:
	if _skel == null or not is_visible_in_tree():
		return
	# 바라보는 방향(Visual yaw)은 그대로, 화면 오른쪽 축으로 몸을 카메라 쪽으로 젖힌다
	var yaw := (get_parent() as Node3D).global_rotation.y + PI / 2
	var cam := get_viewport().get_camera_3d()
	var vy := cam.global_rotation.y if cam != null else 0.0
	var right := Vector3(sin(vy + PI / 2), 0, cos(vy + PI / 2))
	global_basis = Basis(right, -TILT) * Basis(Vector3.UP, yaw)
	if not _motions.is_empty() and weapon_hand != null and weapon_hand.visible and not weapon_hand.top_level:
		(weapon_hand.get_parent() as BoneAttachment3D).on_skeleton_update()
	var f := _model.global_basis.x.normalized()
	var face := Vector3(f.x, 0, f.z).normalized()
	if weapon_hand != null and weapon_hand.visible and weapon_hand.top_level:
		var dir := (Vector3.UP + face * STAFF_TILT).normalized()
		var rot := Basis(Quaternion(weapon_hand.get_meta("axis_up") as Vector3, dir))
		if not _motions.is_empty():
			rot = global_basis.orthonormalized() * Basis(Vector3.BACK, -deg_to_rad(float(_rig.get("tilt", 0.0))))
			if _rig.get("lantern_out", false):
				rot = rot * Basis(Vector3.UP, -PI / 2.0)
		weapon_hand.global_transform = Transform3D(rot.scaled(Vector3.ONE * float(weapon_hand.get_meta("k"))), _palm("R") if not _motions.is_empty() else _bone_pos("R_Hand"))
	if shield_hand != null and shield_hand.visible:
		var hand := _palm("L") if not _motions.is_empty() else _bone_pos("L_Hand")
		var out := hand - _bone_pos("Spine02")
		out.y = 0
		var n := (out.normalized() + face * 0.4).normalized() if out.length() > 0.001 else face
		var rot := Basis(Vector3.UP, Vector3.RIGHT.signed_angle_to(n, Vector3.UP)) * Basis(Quaternion(shield_hand.get_meta("axis_up") as Vector3, Vector3.UP))
		if not _motions.is_empty():
			var upright := global_basis.y.normalized()
			n = ((hand - _bone_pos("Spine02")).slide(upright).normalized() + global_basis.x * 0.38).normalized()
			rot = Basis(n, upright, n.cross(upright)) * Basis(Quaternion(shield_hand.get_meta("axis_up") as Vector3, Vector3.UP))
		shield_hand.global_transform = Transform3D(rot.scaled(Vector3.ONE * float(shield_hand.get_meta("k"))), hand + n * HEIGHT * 0.07)


func _weapon(d: Dictionary, path: String, outline: ShaderMaterial, dynamic: bool) -> Node3D:
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var w: Node3D = scene.instantiate()
	if d["bone"] == "L_Hand" and _rig.has("shield_grip"):
		var grip_path := DIR + "weapons/" + String(_rig.shield_grip) + ".glb"
		if ResourceLoader.exists(grip_path):
			var grip := (load(grip_path) as PackedScene).instantiate()
			grip.name = "ShieldGrip"
			w.add_child(grip)
	for mi in w.find_children("Icosphere*", "MeshInstance3D", true, false):
		mi.free()
	for mi in w.find_children("*", "MeshInstance3D", true, false):
		_shade(mi, outline)
	var att := BoneAttachment3D.new()
	if d["bone"] == "R_Hand":
		att.name = "Primary"
	att.bone_name = d["bone"]
	_skel.add_child(att)
	var pivot := Node3D.new()
	pivot.name = "Grip"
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
uniform float aegis = 0.0;
uniform float sat = 1.0;
uniform float con = 1.0;
void fragment() {
	vec3 c = texture(tex, UV).rgb * tint.rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, sat);
	c = (c - 0.18) * con + 0.18;
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	c *= 1.0 - rim * f;
	c = mix(c, vec3(0.73, 0.88, 1.0), aegis * smoothstep(0.21, 0.74, f));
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
