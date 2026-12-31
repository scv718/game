extends Node3D
class_name MercModel3D

## Tripo 3D 용병(2026-12-19). 외형(look)에 3D 모델이 있으면 도트 스프라이트 대신 이걸 쓴다.
## 기본 부착값은 capture_tripo_walk.gd에서 가져온다. motion_set이 있으면 전용 클립과 손바닥 기준점을 쓴다.
## 공격은 stance 라이브러리에서 교대로 고르며, release 표식에서 전투 판정과 발사 위치를 맞춘다.
## - 대기·공격: 무기를 손에, 이동: 허리·등에 넣는다.
## - 지팡이는 머리가 위로 가게 한다. 아린은 손에 붙인 지팡이의 기울기를 클립에서 정한다. 방패는 세워서 몸 바깥에 둔다.
## - 화면은 무조명 텍스처 + 외곽선(스프라이트도 무조명이라 밤낮 표현이 같다).

const DIR := "res://assets/production/ai_mercs/models/tripo/"
const HEIGHT := 6.9 * 1.25 * WorldCoords3D.ACTOR_SCALE   # 캡처와 같은 키(도트 스프라이트 크기에 맞춘 값)
const OUTLINE := 0.012
const OUTLINE_PUSH := 0.4
const RIM := 0.15   # 2026-12-21 사용자: 칙칙함 완화(0.5→0.15, 가장자리 어둡게 하는 양)
const BASE_SPEED := 15.0 * WorldCoords3D.ACTOR_SCALE   # 캡처에서 달리기 재생 속도를 맞춘 이동 속도(unit/s)
const MOVE_THRESHOLD := 0.05
const STAFF_TILT := 0.15
const TILT := deg_to_rad(30.0)   # 카메라 쪽으로 몸을 뒤로 젖힌다(내려다보는 카메라에서도 얼굴·몸이 보이게, 캡처와 같은 값)
const SAT := 1.1   # 텍스처 채도·대비(캡처와 같은 값)
const CON := 1.05   # 1.2는 남색·검정 옷을 검게 눌렀다
const GAIN := 1.08   # 밝기

static var _rigs := {}
static var _graded: Shader
static var _graded_lit: Shader   # 주점용: 같은 색 보정 + 방 조명 음영
static var _outline_shader: Shader

var _model: Node3D
var _skel: Skeleton3D
var _player: AnimationPlayer
var _pierce: PierceOrigin
const Carry = preload("res://scripts/merc_carry_3d.gd")
var _carry: Carry
var _rig: Dictionary
var _idle := &""
var _run := &""
var _attack := &""
var _attack_left := 0.0
var _draw_left := 0.0
var _resume_speed := 0.0
var _link_player: AnimationPlayer
var _link_clock := -1.0
var _link_gap := 0.0
var _link_contact := false
var _link_motion := &""
var _link_from := 0.0
var _link_to := 0.0
var _link_split := 0.0
var _link_after := 0.0
var _link_preview := false
var _link_preview_yaw := 0.0
var _motion_turn := 0
var _motions: Array = []
var release_time := 0.0
var current_motion := &""
var _art_id := ""
var _art_delay := 0.0
var _art_start := 0.0
var _art_serial := 0
var _art_clock := -1.0
var _art_facing := 0.0
var _art_goal := Vector3.ZERO
var _brace_start := Vector3.ZERO
var _brace_dir := Vector3.ZERO
var _brace_step := 0.0
var _finish_stride := Vector3.ZERO
var _finish_time := -1.0
var _finish_clearance := -1.0
var _turn_at := -1.0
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
var offhand_hand: Node3D
var offhand_back: Node3D
var sheath_back: Node3D


## 관통 화살은 이전 GLB의 손 위치에서 전진하는 띠로 적을 찾는다.
## 그 좌표만 재생한다. 별도 메시나 전투 캐릭터를 만들지 않는다.
class PierceOrigin extends Node3D:
	var player := AnimationPlayer.new()
	var joints := Skeleton3D.new()
	var anchor := BoneAttachment3D.new()
	var axis: Vector3
	var idle: StringName
	var run: StringName
	var attack: StringName
	var rate := 1.0
	var left := 0.0
	var last_basis := Basis(Vector3.UP, PI / 2.0)
	var rig_space: Transform3D
	var body_space: Transform3D
	var model: MercModel3D

	func setup(source: MercModel3D) -> void:
		model = source
		var spec := model._rig
		idle = spec.idle
		run = spec.run
		attack = spec.attack
		rate = spec.run_speed
		var a: Array = spec.pierce_axis
		axis = Vector3(a[0], a[1], a[2]) * 0.5
		body_space = model._model.transform
		rig_space = model._skel.get_parent_node_3d().transform * model._skel.transform
		var armature := Node3D.new()
		armature.name = &"Armature"
		add_child(armature)
		joints.name = &"Skeleton3D"
		armature.add_child(joints)
		var path: Array[int] = []
		var index := model._skel.find_bone(&"R_Hand")
		while index >= 0:
			path.push_front(index)
			index = model._skel.get_bone_parent(index)
		for i in path:
			var b := joints.add_bone(model._skel.get_bone_name(i))
			if b > 0:
				joints.set_bone_parent(b, b - 1)
			joints.set_bone_rest(b, model._skel.get_bone_rest(i))
			joints.set_bone_pose(b, model._skel.get_bone_pose(i))
		joints.add_child(anchor)
		anchor.bone_name = &"R_Hand"
		add_child(player)
		var library := AnimationLibrary.new()
		for key in [idle, run, attack]:
			var anim := model._player.get_animation(key).duplicate() as Animation
			for i in range(anim.get_track_count() - 1, -1, -1):
				if joints.find_bone(String(anim.track_get_path(i).get_concatenated_subnames())) < 0:
					anim.remove_track(i)
			library.add_animation(key, anim)
		player.add_animation_library(&"", library)
		player.play(idle)
		RenderingServer.frame_pre_draw.connect(_cache_basis)

	func _cache_basis() -> void:
		last_basis = model.basis

	func tick(speed: float, delta: float) -> void:
		left = maxf(0.0, left - delta)
		if left > 0.0:
			return
		var moving := speed > MOVE_THRESHOLD
		player.speed_scale = rate * clampf(speed / BASE_SPEED, 0.5, 1.8) if moving else 1.0
		var clip := run if moving else idle
		if player.current_animation != clip:
			player.play(clip, 0.12)

	func start(interval: float) -> void:
		var length := player.get_animation(attack).length
		left = clampf(interval * 0.95, 0.5, length)
		player.speed_scale = length / left
		player.play(attack, 0.05)
		player.seek(0.0, true)

	func source(direction: Vector3) -> Vector3:
		var visual := model.get_parent_node_3d()
		var xf := visual.global_transform * Transform3D(last_basis, model.position)
		var hand := xf * body_space * rig_space * anchor.transform
		var point := hand * axis
		var actor := visual.get_parent_node_3d()
		var up := preload("res://scripts/vfx/skill_geometry.gd").view(actor).y
		return hand.origin + direction * 0.24 if (point - actor.global_position).dot(up) < 1.4 else point


static func _load_rigs() -> Dictionary:
	if _rigs.is_empty() and FileAccess.file_exists(DIR + "rigs.json"):
		var data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "rigs.json"))
		if data is Dictionary:
			_rigs = data
	return _rigs


static func has_look(look: String) -> bool:
	return _load_rigs().has(look) and ResourceLoader.exists(DIR + look + ".glb")


## visual 아래에 3D 모델을 붙이고 body_mesh를 숨긴다. 모델이 없으면 null(호출부는 스프라이트로 간다).
## sword는 바꿔 든 검의 외형(MercSwords3D.borrowed). 비우면 자기 무기를 든다.
static func attach(visual: Node3D, body_mesh: MeshInstance3D, look: String, sword := "") -> MercModel3D:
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
	m._rig = _rigs[look] if sword == "" else MercSwords3D.fit(_rigs, look, sword)
	visual.add_child(m)
	var instance := scene.instantiate() as Node3D
	var hook: Script
	if look in ["banner_harna", "eclipse_noxia", "feather_orbin"] and m._rig.get("motion_set") == look:
		hook = load("res://scripts/legend_motion/%s/entry.gd" % look) as Script
		hook.call("prepare", instance)
	if not m._build(instance):
		m.queue_free()
		return null
	if hook != null and not hook.call("bind_model", m):
		push_error(look + " motion binding failed")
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
	for key in ["weapon_hand", "weapon_back", "shield_hand", "shield_back", "offhand_hand", "offhand_back", "sheath_back"]:
		if _rig.has(key):
			var group := str(key).get_slice("_", 0)
			var file: String = _rig["weapon2" if group == "shield" else group]
			if key == "weapon_back" and _rig.has("stowed_mesh"):
				file = _rig.stowed_mesh
			set(key, _weapon(_rig[key], DIR + "weapons/" + file + ".glb", outline, _dynamic(key)))
			if group == "weapon" and _rig.has("weapon_fit"):
				(get(key).get_child(0) as Node3D).transform *= _rig.weapon_fit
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
				if _rig.get("carry_motion", false) and library.has_animation(&"carry"):
					_run = &"stance/carry"
	if _rig.has("transfer") and not _motions.is_empty():
		var draw_path := DIR + "motions/carry/" + String(_rig.motion_set) + ".res"
		if ResourceLoader.exists(draw_path):
			var library := load(draw_path) as AnimationLibrary
			if library != null and library.has_animation(&"draw"):
				_carry = preload("res://scripts/legend_carry_3d.gd").new() if _rig.motion_set == "shadow_neb" else Carry.new()
				_carry.setup(self, library)
	if _rig.has("pierce_axis") and not _motions.is_empty():
		_pierce = PierceOrigin.new()
		_pierce.name = &"PierceOrigin"
		add_child(_pierce)
		_pierce.setup(self)
	_sheath(false)
	if _player.has_animation(_idle):
		_player.play(_idle)
	if _rig.get("motion_set") == "shadow_neb":
		_player.advance(0.0)
		_skel.force_update_all_bone_transforms()
		for node in _skel.get_children():
			if node is BoneAttachment3D:
				node.on_skeleton_update()
		_upright()
	return true


## 검수에서 요청할 때만 GLB 원본 키를 불러온다. 원본 이동 루트도 그대로 보존한다.
func mount_source_motion() -> bool:
	if _player == null or not _rig.has("source_set"):
		return false
	if _player.has_animation_library(&"source48"):
		return true
	var path := DIR + "motions/" + str(_rig.source_set) + ".res"
	if not ResourceLoader.exists(path):
		return false
	var library := load(path) as AnimationLibrary
	if library == null:
		return false
	for clip in [&"idle", &"run", &"attack"]:
		if not library.has_animation(clip):
			return false
	return _player.add_animation_library(&"source48", library) == OK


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
	if _pierce != null:
		_pierce.tick(speed, delta)
	if delta > 0.0:
		_resume_after_contact()
		_tick_seconds = delta
		if _link_clock >= 0.0:
			_link_clock += delta
			if _link_clock > _link_gap + 0.16 or speed > MOVE_THRESHOLD:
				_link_clock = -1.0
	if _windup_target != 0:
		_windup_clock += delta
		if Engine.get_physics_frames() - _windup_frame > 1 or speed > MOVE_THRESHOLD:
			cancel_windup()
	# 달리기 팔이 남은 동안 장비를 보관한다. 팔이 앞에 오면 한 번만 손으로 바꾼다.
	if _carry != null:
		_draw_left = 0.0
	elif speed > MOVE_THRESHOLD:
		_draw_left = float(_rig.get("draw_time", 0.0))
	elif _draw_left > 0.0:
		_draw_left = maxf(0.0, _draw_left - delta)
		if _draw_left <= 0.0:
			_sheath(false)
	# 타격 직후 이동 명령이 오면 고정 발 자세를 끌지 않고 바로 달리기로 전환한다.
	if speed > MOVE_THRESHOLD and not _motions.is_empty():
		if _carry != null and _attack_left > 0.0:
			_carry.begin_return()
		_attack_left = 0.0
	if _finish_time >= 0.0 and delta > 0.0:
		_advance_finish(delta, speed)
	if _art_clock >= 0.0:
		_art_clock += delta
		if _turn_at >= 0.0 and _art_clock >= _turn_at and speed <= MOVE_THRESHOLD:
			# 돌진이 표적을 실제로 지나갔을 때만 돌아선다. 이동·명령·충돌 위치는 건드리지 않는다.
			var visual := get_parent() as Node3D
			var offset := _art_goal - visual.global_position
			var previous := Vector3(-sin(_art_facing), 0.0, -cos(_art_facing))
			if offset.dot(previous) < -0.05:
				var y := atan2(-offset.x, -offset.z)
				var angle := angle_difference(_art_facing, y)
				if absf(angle) > PI - 0.01:
					angle = PI
				visual.global_rotation = Vector3(0.0, _art_facing + smoothstep(_turn_at, _turn_at + 0.135, _art_clock) * angle, 0.0)
			if _art_clock >= _turn_at + 0.135:
				_turn_at = -1.0
	if _attack_left > 0.0:
		_attack_left -= delta
		if _attack_left > 0.0:
			return
	_art_clock = -1.0
	var moving := speed > MOVE_THRESHOLD
	var clip := _run if moving else _idle
	if moving:
		_player.speed_scale = float(_rig.get("run_speed", 1.0)) * clampf(speed / BASE_SPEED, 0.5, 1.8)
	else:
		_player.speed_scale = 1.0
	if _player.current_animation != clip and _player.has_animation(clip):
		_player.play(clip, 0.12)
	if _carry != null:
		_carry.step(moving, delta)
	else:
		_sheath(moving)


## 공격 한 번: 무기를 꺼내 공격 클립을 처음부터 재생한다. 공격 간격보다 길면 빨리 돌린다.
func play_attack(interval: float, at_contact := false, preview_art := false, available := INF) -> void:
	if _player == null:
		return
	if _carry != null:
		_carry.take_over()
	_resume_after_contact()
	_art_serial += 1
	_art_id = ""
	if not _brace_dir.is_zero_approx() or _brace_step > 0.0:
		position.z = 0.0
		_brace_step = 0.0
		_brace_dir = Vector3.ZERO
	_turn_at = -1.0
	_art_clock = -1.0
	_art_delay = 0.0
	current_motion = _attack
	if not _motions.is_empty():
		current_motion = _motions[_motion_turn % _motions.size()]
		_motion_turn += 1
	if at_contact and _rig.has("counter_clip"):
		var counter := StringName("stance/" + str(_rig.counter_clip))
		if _player.has_animation(counter):
			current_motion = counter
	if not _player.has_animation(current_motion):
		return
	var anim := _player.get_animation(current_motion)
	var length := anim.length
	var dur := minf(length, maxf(0.08, interval * 0.95)) if not _motions.is_empty() else clampf(interval * 0.95, 0.5, length)
	_player.speed_scale = length / dur
	release_time = anim.get_marker_time(&"release") / _player.speed_scale if anim.has_marker(&"release") else 0.0
	# 내장 공격을 교체한 리그는 예전처럼 공격 가능한 첫 틱에 친다.
	# 재사용 대기 중에는 남은 만큼의 준비 동작을 먼저 재생한다.
	var skip := maxf(0.0, release_time - available)
	release_time -= skip
	dur -= skip
	var begin := skip * _player.speed_scale
	# 지연 피해 기술은 실제 타격까지 준비 자세를 이어 간다.
	if preview_art and _rig.has("art_clips"):
		_plan_art(ceilf((release_time - 0.00001) / _tick_seconds) * _tick_seconds)
		# 란의 평타 신호와 총구 발사는 같은 시각이 아니다. 소환총에는 반동을 주지 않는다.
		if _art_id.is_empty() and _rig.get("hand_shot", false) and get_parent().get_parent() is MercenaryActor3D:
			_art_id = "hand_shot"
			_art_delay = ArcaneVolley3D.HAND_DELAY
		if not _art_id.is_empty():
			anim = _player.get_animation(current_motion)
			begin = 0.0
			_player.speed_scale = anim.get_marker_time(&"release") / maxf(0.01, release_time + _art_delay)
			dur = release_time + _art_delay + anim.length - anim.get_marker_time(&"release")
	_art_start = release_time * _player.speed_scale
	# 즉시타에 직전 자세를 섞으면 재생 시각만 맞고 검과 손은 한 프레임 이상 뒤처진다.
	var blend := minf(0.05, maxf(0.0, release_time * 0.55)) if available < INF else 0.05
	if _attack_left > 0.1 and _rig.has("draw_time") and release_time > 0.0:
		blend = minf(0.19, release_time * 0.52)
	if available < INF and blend <= 0.0:
		_player.stop(true)
	_player.play(current_motion, 0.0 if at_contact else blend)
	_attack_left = dur
	_sheath(false)
	if at_contact:
		_show_contact()
		_attack_left = maxf(0.0, _attack_left - release_time)
	else:
		_player.seek(begin, true)


## 시각 예측만 한다. 해금·우선순위·사거리와 재사용 대기시간 판정은 기존 공격 코드가 수행한다.
func _plan_art(lead: float) -> void:
	var actor := get_parent().get_parent() as MercenaryActor3D
	if actor == null or actor.merc_data == null or actor.on_wall:
		return
	if _rig.get("hand_shot", false) and Arsenal3D.busy(actor):
		return
	var choices := ElementSkills3D.unlocked(actor.merc_data)
	choices.reverse()
	for s in choices:
		if s.def.get("kind", "") in ["passive", "trigger"] or float(actor._skill_cds.get(s.id, 0.0)) > lead:
			continue
		var art := str(s.def.get("art", s.def.get("kind", "")))
		var name := StringName("stance/" + str(_rig.art_clips.get(art, "")))
		if _player.has_animation(name) and _player.get_animation(name).has_marker(&"release"):
			_art_id = art
			current_motion = name
			_art_delay = float(s.def.get("delay", 0.0))
		return
	if _rig.has("counter_clip") and ImmortalKnight3D.undying_active(actor):
		var sweep := StringName("stance/" + str(_rig.counter_clip))
		if _player.has_animation(sweep):
			_art_id = "undying"
			current_motion = sweep


## 표적 수와 갑옷·역할 조건은 실제 시전 직전에 확정된다. 이미 지난 평타 순번은 유지한다.
func resolve_selected(art: String, delay: float) -> void:
	if not _rig.has("source_set") or not _rig.has("art_clips") or _motions.is_empty() or not released_now() or _art_id == art:
		return
	var selected: StringName = _motions[posmod(_motion_turn - 1, _motions.size())]
	if not art.is_empty():
		selected = StringName("stance/" + str(_rig.art_clips.get(art, "")))
	if not _player.has_animation(selected):
		return
	var anim := _player.get_animation(selected)
	if not anim.has_marker(&"release"):
		return
	var at := anim.get_marker_time(&"release")
	current_motion = selected
	_art_id = art
	_art_delay = delay
	_art_start = 0.0 if delay > 0.0 else at
	_player.stop(true)
	_player.play(current_motion, 0.0)
	_resume_speed = 0.0
	_player.speed_scale = at / delay if delay > 0.0 else 1.0
	_show_contact(_art_start)
	_attack_left = delay + anim.length - at


## 루카의 두 번째 찌르기는 같은 연속 동작 안에서 왼손 표식에 맞춘다.
## 사거리·생존 검사와 빗나감은 기존 _land_echo가 처리한다.
func follow_echo(timer: SceneTreeTimer) -> void:
	if _art_id == "dagger_twin" and released_now() and _player.get_animation(current_motion).has_marker(&"left"):
		timer.timeout.connect(_land_art.bind(_art_serial, &"left"), CONNECT_ONE_SHOT)


## 피해에 쓰는 동일 타이머에 먼저 연결한다. 취소·사망·새 공격이면 그 동작을 그대로 둔다.
func follow_art(timer: SceneTreeTimer, art: String, first: Node3D) -> void:
	if art == _art_id and _art_delay > 0.0 and released_now():
		timer.timeout.connect(_land_art.bind(_art_serial), CONNECT_ONE_SHOT)
		if art in ["shield_bash", "shield_push"]:
			var visual := get_parent() as Node3D
			_brace_start = visual.global_position
			_brace_dir = -visual.global_basis.z.normalized()
		if art in ["finisher", "pierce"] and is_instance_valid(first):
			_art_goal = first.global_position
			_art_facing = (get_parent() as Node3D).global_rotation.y
			_turn_at = 0.16 if art == "finisher" else _art_delay + 0.04
			if art == "finisher" and _rig.has("finisher_gap"):
				_finish_time = 0.0
				_finish_clearance = -1.0


# 결정타는 이미 적을 통과한 경우에만 몸의 마지막 한 걸음을 연장한다.
# 본체, 표적, 실제 판정은 유지한다. 피해 뒤 다음 자세로 부드럽게 붙인다.
func _advance_finish(delta: float, speed: float) -> void:
	var visual := get_parent() as Node3D
	var dir := Vector3(-sin(_art_facing), 0.0, -cos(_art_facing))
	_finish_time += delta
	if _art_id != "finisher" or speed > MOVE_THRESHOLD or _art_clock < 0.0:
		_finish_stride = _finish_stride.move_toward(Vector3.ZERO, delta * 17.0)
		if _finish_stride.is_zero_approx():
			_finish_stride = Vector3.ZERO
			_finish_time = -1.0
		return
	if _finish_clearance < 0.0 and _finish_time >= 0.17:
		var passed := (visual.global_position - _art_goal).dot(dir)
		if passed <= 0.05:
			_finish_time = -1.0
			return
		_finish_clearance = float(_rig.finisher_gap)
		var begin := visual.global_position + Vector3.UP
		var stop := begin + dir * (_finish_clearance + 0.8)
		var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(begin, stop, 31))
		if not wall.is_empty():
			_finish_clearance = clampf(begin.distance_to(wall.position) - 0.8, 0.0, _finish_clearance)
	var step := smoothstep(0.165, 0.248, _finish_time) * (1.0 - smoothstep(0.542, 0.846, _finish_time))
	_finish_stride = dir * maxf(0.0, _finish_clearance) * step
	if _finish_time >= 0.846:
		_finish_time = -1.0


## 사전 시각 예측 도중 무기고가 비거나 다른 표적이 사라질 수 있다.
## 전투 코드가 결정한 실제 기술과 평타만 확인하고 피해 예약에는 관여하지 않는다.
func resolve_arsenal(skill_name: String) -> void:
	if not _rig.get("hand_shot", false) or _motions.is_empty() or not released_now():
		return
	var art := "hand_shot"
	if not skill_name.is_empty():
		for term in _rig.art_clips:
			if ElementSkills3D.SKILLS.get("r_" + str(term), {}).get("name", "") == skill_name:
				art = term
				break
	if art == _art_id:
		return
	_art_id = art
	_art_delay = ArcaneVolley3D.HAND_DELAY if art == "hand_shot" else 0.0
	current_motion = _motions[(_motion_turn - 1) % _motions.size()] if art == "hand_shot" else StringName("stance/" + str(_rig.art_clips[art]))
	var anim := _player.get_animation(current_motion)
	var at := anim.get_marker_time(&"release")
	_art_start = 0.0 if art == "hand_shot" else at
	_player.stop(true)
	_player.play(current_motion, 0.0)
	_resume_speed = 0.0
	_player.speed_scale = at / _art_delay if _art_delay > 0.0 else 1.0
	_show_contact(_art_start)
	_attack_left = _art_delay + anim.length - at


func hand_shot_origin(serial: int, fallback: Vector3) -> Vector3:
	if serial != _art_serial or _art_id != "hand_shot" or not weapon_hand.visible or _player.current_animation != current_motion:
		return fallback
	_land_art(serial)
	return tip_position()


func _land_art(serial: int, marker: StringName = &"release") -> void:
	if serial != _art_serial or not is_inside_tree() or _player.current_animation != current_motion:
		return
	var actor := get_parent().get_parent() as MercenaryActor3D
	if actor == null or not actor.alive:
		return
	_player.speed_scale = 1.0
	_resume_speed = 0.0
	_show_contact(_player.get_animation(current_motion).get_marker_time(marker))
	_attack_left = _player.current_animation_length - _player.current_animation_position


func has_strikes() -> bool:
	return not _motions.is_empty()


func cancel_windup() -> void:
	if _windup_target != 0:
		if _link_preview and _link_clock < 0.0:
			var rest_yaw := (get_parent() as Node3D).global_rotation.y + PI / 2.0
			_link_to = lerp_angle(rest_yaw, _link_preview_yaw, smoothstep(0.0, minf(0.23, release_time * 0.72), _windup_clock))
			_link_clock = 0.0
			_link_gap = 0.0
		_windup_target = 0
		if _brace_step > 0.0:
			position.z = 0.0
			_brace_step = 0.0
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
		play_attack(interval, false, true, maxf(0.0, cooldown) if _rig.get("instant_on_ready", false) else INF)
		_windup_clock = 0.0
		_windup_target = id
		if _art_id == "shield_bash" and target is Node3D and _rig.has("bash_face"):
			var visual := get_parent() as Node3D
			var line := ((target as Node3D).global_position - visual.global_position).slide(Vector3.UP)
			var distance := line.length()
			_brace_step = minf(1.76, maxf(0.0, 3.86 - distance)) * (1.0 - smoothstep(2.3, 3.5, distance))
			if _brace_step > 0.0 and not line.is_zero_approx():
				var base := visual.global_position + Vector3.UP
				var end := base - line.normalized() * (_brace_step + 0.85)
				var wall := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(base, end, 31))
				if not wall.is_empty():
					_brace_step = clampf(base.distance_to(wall.position) - 0.85, 0.0, _brace_step)
		_link_preview = false
		if _rig.get("link_between_strikes", false) and get_parent().get_parent() is MercenaryActor3D:
			var actor := get_parent().get_parent() as MercenaryActor3D
			var aim := KardinBlade3D.visual_target(actor, lead)
			if is_instance_valid(aim):
				var v := aim.global_position - global_position
				_link_preview = true
				_link_preview_yaw = atan2(-v.z, v.x)
	_windup_frame = Engine.get_physics_frames()
	if cooldown > 0.0 or (not _rig.get("instant_on_ready", false) and _windup_clock + 0.00001 < release_time):
		return false
	_windup_target = 0
	_fired_frame = _windup_frame
	if _pierce != null:
		_pierce.start(interval)
	_art_clock = 0.0
	if _art_delay > 0.0:
		_show_contact(_art_start)
	else:
		_show_contact()
		if not _art_id.is_empty():
			_resume_speed = 1.0
	return true


func _resume_after_contact() -> void:
	if _resume_speed > 0.0:
		_player.speed_scale = _resume_speed
		_resume_speed = 0.0


func _show_contact(at := -1.0) -> void:
	_link_after = maxf(0.0, _link_gap - _link_clock) if _link_clock >= 0.0 and _link_split > 0.0 and released_now() else 0.0
	_link_split = 0.0
	_link_clock = -1.0
	if _draw_left > 0.0:
		_draw_left = 0.0
		_sheath(false)
		# 즉시 반격 또는 아주 짧은 공속에서는 달리기 혼합도 같은 틱에 끝낸다.
		_player.stop(true)
		_player.play(current_motion, 0.0)
	# 물리 판정 뒤 같은 화면이 그려지기 전에 자동 재생이 한 번 더 진행되는 것을 막는다.
	if _rig.has("draw_time") and Engine.is_in_physics_frame() and _player.speed_scale > 0.0:
		_resume_speed = _player.speed_scale
		_player.speed_scale = 0.0
	_player.seek(at if at >= 0.0 else _player.get_animation(current_motion).get_marker_time(&"release"), true)
	_skel.force_update_all_bone_transforms()
	_upright()


## 반격과 연속 참격의 후속타는 준비 동작 없이 즉시 맞는다. 다음 기본 공격을
## 준비하는 중이면 그 동작과 표식을 보존하고, 즉시타의 검광만 겹쳐서 재생한다.
func play_immediate_hit(interval: float) -> void:
	if _windup_target != 0:
		return
	play_attack(interval, has_strikes())


## 피해를 받는 적과 최초 명령 표적이 달라도 해당 타격의 방향을 유지한다.
## 이 값은 모델에만 적용되며 명령, 전투 대상, 재사용 대기시간에는 관여하지 않는다.
func face_contact(point: Vector3) -> void:
	if not _rig.get("link_between_strikes", false) or not weapon_hand.visible:
		return
	var delta := point - global_position
	if Vector2(delta.x, delta.z).length_squared() < 0.00001:
		return
	_link_clock = 0.0
	_link_contact = false
	_link_gap = _link_after
	_link_after = 0.0
	_link_from = atan2(-delta.z, delta.x)
	if _link_gap > 0.0 and _link_player != null:
		_link_motion = current_motion
		_link_player.play(StringName("stance/link_" + String(_link_motion).get_file()), 0.0)
	else:
		_link_to = _link_from
	_upright()


## 전신에 기록한 연속 참격을 별도 재생기로 읽는다.
## 처치 보너스로 시작된 다음 기술의 준비 시계는 주 재생기에 계속 남는다.
func show_chain_hit(point: Vector3, step: int) -> void:
	if not _rig.get("link_between_strikes", false) or not weapon_hand.visible:
		return
	var index := _motions.find(current_motion)
	if index < 0:
		return
	if _windup_target != 0 and step > 1 and _link_motion != &"":
		index = 1 - _motions.find(_link_motion)
	_link_motion = _motions[index]
	var bridge := StringName("stance/link_" + String(_link_motion).get_file())
	if not _player.has_animation(bridge):
		return
	if _link_player == null:
		_link_player = AnimationPlayer.new()
		_link_player.name = "StrikeLink"
		_link_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_player.get_parent().add_child(_link_player)
		_link_player.root_node = _link_player.get_path_to(_player.get_node(_player.root_node))
		_link_player.add_animation_library(&"stance", _player.get_animation_library(&"stance"))
	_link_player.play(bridge, 0.0)
	face_contact(point)
	_link_contact = false
	_link_gap = _link_after
	_link_after = 0.00001
	_upright()


func link_next_strike(gap: float, preview: Vector3) -> void:
	if _link_player == null or _link_clock < 0.0 or gap <= 0.0:
		return
	_link_contact = false
	_link_gap = gap
	_link_split = time_to_release() if time_to_release() > 0.0 and time_to_release() < gap else 0.0
	# 앞선 참격이 체력 비율을 바꾸면 처형의 예상 방향도 갱신한다.
	if _link_split > 0.0 and get_parent().get_parent() is MercenaryActor3D:
		var aim := KardinBlade3D.visual_target(get_parent().get_parent() as MercenaryActor3D, _link_split)
		if is_instance_valid(aim):
			var p := aim.global_position - global_position
			_link_preview_yaw = atan2(-p.z, p.x)
			_link_preview = true
	var delta := preview - global_position
	if Vector2(delta.x, delta.z).length_squared() > 0.00001:
		_link_to = atan2(-delta.z, delta.x)


func _draw_link(normal_yaw: float) -> float:
	if _link_contact and _link_clock == 0.0 and _link_player != null:
		_link_player.seek(0.0, true)
		_skel.force_update_all_bone_transforms()
		return _link_from
	if _link_gap > 0.0 and _link_clock <= _link_gap + _tick_seconds * 0.5 and _link_player != null:
		var u := clampf(_link_clock / _link_gap, 0.0, 1.0)
		var aim_yaw := _link_to
		var pose_u := u
		if _link_split > 0.0:
			# 사이에 처형이 실제로 발동하면 그 시각에도 날이 중앙에 돌아와야 한다.
			u = clampf(_link_clock / _link_split, 0.0, 1.0)
			pose_u = 0.12 * sin(PI * u)
			aim_yaw = _link_preview_yaw if _link_preview else _link_from
		elif _link_gap < 0.088:
			var steps := maxf(1.0, ceilf(_link_gap / _tick_seconds))
			u = clampf(_link_clock / (steps * _tick_seconds), 0.0, 1.0)
			pose_u = u * 0.40 if u < 0.50 else 1.0 - (1.0 - u) * 0.40
		_link_player.seek(pose_u * _link_player.current_animation_length, true)
		_skel.force_update_all_bone_transforms()
		var ease := smoothstep(0.0, 1.0, u)
		if _link_gap < 0.088 or _link_split > 0.0:
			ease = u
		return lerp_angle(_link_from, aim_yaw, ease)
	return lerp_angle(_link_to, normal_yaw, smoothstep(0.0, 0.16, _link_clock - _link_gap))


func released_now() -> bool:
	return _fired_frame == Engine.get_physics_frames()


func cancel_aim_shot() -> void:
	_attack_left = 0.0


## 사선 고정 전용. 보유한 release를 우선하고, 표식이 없는 쇠뇌는 재장전 후 정면을 겨눈 자세로 맞춘다.
func aim_shot(remaining: float) -> void:
	if _player == null or current_motion == &"" or not _player.has_animation(current_motion):
		return
	var clip := _player.get_animation(current_motion)
	var mark := clip.get_marker_time(&"release") if clip.has_marker(&"release") else clip.length * 0.8
	_player.seek(maxf(0.0, mark - remaining * _player.speed_scale), true)
	_skel.force_update_all_bone_transforms()
	if weapon_hand != null and weapon_hand.get_parent() is BoneAttachment3D:
		(weapon_hand.get_parent() as BoneAttachment3D).on_skeleton_update()
	_upright()
	if remaining <= 0.0:
		_fired_frame = Engine.get_physics_frames()
		_attack_left = (clip.length - mark) / maxf(0.01, _player.speed_scale)


func has_focus_target() -> bool:
	if not _rig.has("source_set") or _windup_target == 0:
		return true
	var actor := get_parent().get_parent() as MercenaryActor3D
	if actor == null:
		return true
	return actor.alive and is_instance_valid(actor._target) and actor._target.get_instance_id() == _windup_target


func focus_position() -> Vector3:
	if _rig.has("focus_local") and weapon_hand != null and weapon_hand.visible:
		return accessory_contact(weapon_hand, _rig.focus_local)
	return tip_position()


## 이 타격을 예약한 자세와 방패가 남아 있을 때만 앞면을 쓴다. 시선 방향으로만 광원을 띄운다.
func bash_contact(fallback: Vector3, view: Basis, serial: int) -> Vector3:
	if serial != _art_serial or _art_id != "shield_bash" or _brace_step <= 0.0 or not is_inside_tree() or shield_hand == null or not shield_hand.is_visible_in_tree():
		return fallback
	if not _rig.has("bash_face") or _player.current_animation != current_motion or _brace_dir.is_zero_approx():
		return fallback
	var face := accessory_contact(shield_hand, _rig.bash_face)
	var projected := (face - fallback).slide(view.z)
	# 지나간 표적이나 멀리 떨어진 방패로 불꽃을 보내지 않는다.
	if projected.length_squared() > 6.25:
		return fallback
	var light := face + view.z * maxf(0.16, (fallback - face).dot(view.z))
	return fallback.lerp(light, smoothstep(0.0, 1.42, _brace_step))


func tip_position() -> Vector3:
	if _rig.has("cast_hand") and not _motions.is_empty():
		return _palm(_rig.cast_hand)
	if weapon_hand == null:
		return global_position
	var axis: Vector3 = weapon_hand.get_meta("axis_up")
	var offset := (weapon_hand.get_child(0) as Node3D).position
	if _rig.has("tip_local"):
		var point: Array = _rig.butt_local if _rig.has("butt_local") and current_motion == &"stance/butt" and _player.current_animation == current_motion else _rig.tip_local
		return weapon_hand.global_transform * (offset + Vector3(point[0], point[1], point[2]))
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
	on = on or _draw_left > 0.0
	for n in [weapon_hand, shield_hand, offhand_hand]:
		if n != null:
			n.visible = not on
	for n in [weapon_back, shield_back, offhand_back]:
		if n != null:
			n.visible = on


func accessory_contact(node: Node3D, local: Array) -> Vector3:
	return (node.get_child(0) as Node3D).global_transform * Vector3(local[0], local[1], local[2])


func _bone_pos(bone: String) -> Vector3:
	return (_skel.global_transform * _skel.get_bone_global_pose(_skel.find_bone(bone))).origin


## 무기 손잡이가 통과하는 손바닥 안의 점이다.
func _palm(side: String) -> Vector3:
	var data: Array = _rig.get("palm_l", [0,0,0]) if side == "L" else _rig.get("palm_r", _rig.weapon_hand.origin)
	var pose := _skel.get_bone_global_pose(_skel.find_bone(side + "_Hand"))
	return _skel.global_transform * (pose * Vector3(data[0], data[1], data[2]))


## 지팡이와 손 방패의 수직축을 화면에 보이는 몸과 맞춘다.
func _upright() -> void:
	if _skel == null or not is_visible_in_tree():
		return
	if _rig.has("finisher_gap"):
		position = (get_parent() as Node3D).global_basis.inverse() * _finish_stride
	# 방패 돌진은 충돌체가 먼저 전진한다. 손과 방패는 타격선에서 버틴 뒤 밀려난 적을 따라간다.
	if _brace_step > 0.0 and _brace_dir.is_zero_approx():
		position.z = _brace_step * smoothstep(0.0, maxf(0.01, release_time * 0.91), _windup_clock)
	if not _brace_dir.is_zero_approx():
		if _art_clock < 0.0 or _art_clock >= _art_delay + 0.304:
			_brace_step = 0.0
			position.z = 0.0
			_brace_dir = Vector3.ZERO
		else:
			var dash := ((get_parent() as Node3D).global_position - _brace_start).dot(_brace_dir)
			position.z = (clampf(dash, 0.0, 3.1) + _brace_step) * (1.0 - smoothstep(_art_delay, _art_delay + 0.304, _art_clock))
	# 바라보는 방향(Visual yaw)은 그대로, 화면 오른쪽 축으로 몸을 카메라 쪽으로 젖힌다
	var yaw := (get_parent() as Node3D).global_rotation.y + PI / 2
	if _link_preview and _windup_target != 0:
		yaw = lerp_angle(yaw, _link_preview_yaw, smoothstep(0.0, minf(0.23, release_time * 0.72), _windup_clock))
	var cam := get_viewport().get_camera_3d()
	var vy := cam.global_rotation.y if cam != null else 0.0
	var right := Vector3(sin(vy + PI / 2), 0, cos(vy + PI / 2))
	if _link_clock >= 0.0:
		yaw = _draw_link(yaw)
	var grow := float(get_parent().get_meta(&"grow", 1.0))   # 싸움터 카메라가 멀 때 키우는 배율
	global_basis = (Basis(right, -TILT) * Basis(Vector3.UP, yaw)).scaled(Vector3.ONE * grow)
	if not _motions.is_empty() and weapon_hand != null and weapon_hand.visible and not weapon_hand.top_level:
		(weapon_hand.get_parent() as BoneAttachment3D).on_skeleton_update()
	if offhand_hand != null and offhand_hand.visible:
		(offhand_hand.get_parent() as BoneAttachment3D).on_skeleton_update()
	if sheath_back != null:
		(sheath_back.get_parent() as BoneAttachment3D).on_skeleton_update()
	var f := _model.global_basis.x.normalized()
	var face := Vector3(f.x, 0, f.z).normalized()
	if weapon_hand != null and weapon_hand.visible and weapon_hand.top_level:
		var dir := (Vector3.UP + face * STAFF_TILT).normalized()
		var rot := Basis(Quaternion(weapon_hand.get_meta("axis_up") as Vector3, dir))
		if not _motions.is_empty():
			rot = global_basis.orthonormalized() * Basis(Vector3.BACK, -deg_to_rad(float(_rig.get("tilt", 0.0))))
			if _rig.get("lantern_out", false):
				rot = rot * Basis(Vector3.UP, -PI / 2.0)
		weapon_hand.global_transform = Transform3D(rot.scaled(Vector3.ONE * grow * float(weapon_hand.get_meta("k"))), _palm("R") if not _motions.is_empty() else _bone_pos("R_Hand"))
	if shield_hand != null and shield_hand.visible:
		var hand := _palm("L") if not _motions.is_empty() else _bone_pos("L_Hand")
		var out := hand - _bone_pos("Spine02")
		out.y = 0
		var n := (out.normalized() + face * 0.4).normalized() if out.length() > 0.001 else face
		var rot := Basis(Vector3.UP, Vector3.RIGHT.signed_angle_to(n, Vector3.UP)) * Basis(Quaternion(shield_hand.get_meta("axis_up") as Vector3, Vector3.UP))
		if not _motions.is_empty():
			var upright := Vector3.UP if _rig.get("world_upright_shield", false) else global_basis.y.normalized()
			n = ((hand - _bone_pos("Spine02")).slide(upright).normalized() + global_basis.x.slide(upright).normalized() * 0.38).normalized()
			rot = Basis(n, upright, n.cross(upright)) * Basis(Quaternion(shield_hand.get_meta("axis_up") as Vector3, Vector3.UP))
		if _carry != null:
			rot = _carry.shield_basis(rot)
		var mount := rot.scaled(Vector3.ONE * grow * float(shield_hand.get_meta("k")))
		var center := hand + n * HEIGHT * grow * 0.07
		if _rig.has("shield_handle") and not _motions.is_empty():
			# 하준의 카이트 방패는 수직을 유지한 후 가죽 손잡이의 실제 중앙을 왼손에 붙인다.
			var p: Array = _rig.shield_handle
			mount = rot.scaled(Vector3.ONE * grow * _model.scale.x * float(_rig.get("shield_handle_scale", 1.0)))
			center = hand - mount * Vector3(p[0], p[1], p[2])
		shield_hand.global_transform = Transform3D(mount, center)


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
	if d == _rig.weapon_hand:
		att.name = "Primary"
	elif _rig.has("offhand_hand") and d == _rig.offhand_hand:
		att.name = "Secondary"
	elif _rig.has("shield_hand") and d == _rig.shield_hand:
		att.name = "Shield"
	elif _rig.has("sheath_back") and d == _rig.sheath_back:
		att.name = "Sheath"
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
	if d == _rig.weapon_hand and _rig.has("transfer") and _rig.has("hinge_mesh"):
		var binding := load(DIR + "weapons/" + str(_rig.hinge_mesh) + ".glb") as PackedScene
		if binding != null:
			var book := binding.instantiate() as Node3D
			book.name = &"Hinge"
			book.position = w.position
			book.visible = false
			for mi in book.find_children("*", "MeshInstance3D", true, false):
				_shade(mi, outline)
			pivot.add_child(book)
	pivot.set_meta("axis_up", Vector3(au[0], au[1], au[2]))
	pivot.set_meta("k", float(d["k"]) * WorldCoords3D.ACTOR_SCALE)
	if dynamic:
		pivot.top_level = true   # 위치·방향은 _upright가 정한다
	else:
		pivot.transform = Transform3D(Basis(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]), Vector3(b[6], b[7], b[8])), Vector3(o[0], o[1], o[2]))
	return pivot


func _shade(mi: MeshInstance3D, outline: ShaderMaterial) -> void:
	_mats.append_array(grade(mi, outline))


## 용병 색 보정 셰이더를 입힌다. 주점 손님(tavern_guest_3d)도 써서 필드와 같은 색으로 보인다.
static func grade(mi: MeshInstance3D, outline: ShaderMaterial, lit := false) -> Array[ShaderMaterial]:
	var mats: Array[ShaderMaterial] = []
	if mi.mesh == null:
		return mats
	for si in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(si) as StandardMaterial3D
		if src == null:
			continue
		var mat := ShaderMaterial.new()
		mat.shader = _graded_shader(lit)
		mat.set_shader_parameter("tex", src.albedo_texture)
		mat.set_shader_parameter("tint", src.albedo_color)
		mat.set_shader_parameter("rim", RIM)
		mat.set_shader_parameter("sat", SAT)
		mat.set_shader_parameter("con", CON)
		mat.set_shader_parameter("gain", GAIN)
		mat.next_pass = outline
		mi.set_surface_override_material(si, mat)
		mats.append(mat)
	return mats


## 창에서 크게 볼 때: 주점 손님과 같은 빛을 쓰고 외곽선을 가늘게 한다.
func show_close(line: float) -> void:
	for mat in _mats:
		mat.shader = _graded_shader(true)
	var outline := _mats[0].next_pass as ShaderMaterial   # 몸과 무기가 함께 쓰는 재질
	outline.set_shader_parameter("width", outline.get_shader_parameter("width") * line)


## 왼손에 방패나 활을 들었는지.
func left_handed() -> bool:
	return _rig.has("shield_hand") or _rig.weapon_hand.bone == "L_Hand"


## 첫 자세를 바로 잡고, 손에 든 무기가 옆(right의 양쪽)과 위로 어디까지 가는지 잰다.
func weapon_reach(right: Vector3, up: Vector3) -> Vector2:
	_player.advance(0.0)
	_skel.force_update_all_bone_transforms()
	for node in _skel.get_children():
		if node is BoneAttachment3D:
			node.on_skeleton_update()
	_upright()
	var reach := Vector2.ZERO
	for hand in _skel.find_children("*", "BoneAttachment3D", false, false):
		for mesh: MeshInstance3D in hand.find_children("*", "MeshInstance3D", true, false):
			if mesh.is_visible_in_tree():
				for i in 8:
					var tip := mesh.global_transform * mesh.get_aabb().get_endpoint(i)
					reach = reach.max(Vector2(absf(tip.dot(right)), tip.dot(up)))
	return reach


static func _outline_material(width: float) -> ShaderMaterial:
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


static func _graded_shader(lit := false) -> Shader:
	if lit:
		if _graded_lit == null:
			_graded_lit = Shader.new()
			# 방의 조명을 그대로 받으면 그림자가 얼굴을 가르고 차폐 음영이 점무늬로 번진다.
			# 손으로 칠한 텍스처를 살리도록 음영은 옅은 두 단계로 직접 칠하고,
			# 방의 필름 색조(흰색 5.4)를 거꾸로 풀어 피부가 회색으로 뜨지 않게 한다.
			_graded_lit.code = _graded_shader().code.replace("ALBEDO = clamp(c, 0.0, 1.0);", """float key = smoothstep(-0.35, 0.45, dot(NORMAL, normalize(vec3(-0.45, 0.62, 0.64))));
	c = clamp(c / gain, 0.0, 1.0) * mix(vec3(0.86, 0.76, 0.78), vec3(1.0, 0.975, 0.93), key) * 0.82;
	vec3 y = c * 0.8642 + 0.0333;
	vec3 b = 0.6 * (0.1 - y);
	vec3 a = 0.88 * (1.0 - y);
	ALBEDO = (sqrt(max(b * b - 4.0 * a * 0.2 * (0.01 - 0.3 * y), 0.0)) - b) / (2.0 * a);""")
		return _graded_lit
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
uniform float gain = 1.0;
void fragment() {
	vec3 c = texture(tex, UV).rgb * tint.rgb;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, sat);
	c = ((c - 0.18) * con + 0.18) * gain;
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
