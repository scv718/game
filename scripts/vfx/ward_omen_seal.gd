extends Node3D
## 원정 전투창에만 붙는 봉문 인장. 전투의 명중·감경·시계를 변경하지 않는다.

const Ward := preload("res://scripts/dungeon_ward_omen_seal.gd")
const Forms := preload("res://scripts/vfx/ward_omen_forms.gd")
const Sound := preload("res://scripts/vfx/ward_omen_sound.gd")
const H := MercModel3D.HEIGHT
const PREPARE := 0.23
const BREAK_TIME := 0.20

var _battle: RefCounted
var _party: Array
var _kit := {}
var _live := {}
var _stage: SubViewportContainer
var _sound: AudioStreamWAV


func setup(battle: RefCounted, party: Array) -> void:
	name = "WardOmenSeal"
	_battle = battle
	_party = party
	_stage = get_viewport().get_parent() as SubViewportContainer
	_sound = Sound.make()
	for unit in battle.party:
		if Ward.equipped(unit):
			_kit[unit.slot] = _equip(party[unit.slot].model)
	battle.wards.placed.connect(_placed)
	battle.wards.resolved.connect(_resolved)
	battle.wards.cancelled.connect(_cancelled)
	# 패널을 다시 연 경우, 남은 표식만 복원하고 동작과 소리는 다시 틀지 않는다.
	for mark in battle.wards.active():
		_show_seal(mark, true)


## 이 시험 인스턴스의 손잡이와 허리 본에만 부착한다. 다른 무기나 공유 원본은 유지한다.
func _equip(model: Node3D) -> Dictionary:
	var kit := {"preparing": false, "pulse": 0.0}
	if not model is MercModel3D or model.weapon_hand == null or model._skel == null:
		return kit
	kit.model = model
	# 봉쇄술사 전용 리그 확정 전까지 세 갈래 지팡이는 시험에 쓴 장봉 리그에만 올린다.
	var grip: Node3D = model.weapon_hand
	if not model._rig.get("staff", false) or grip.get_child_count() == 0:
		return kit
	grip.get_child(0).hide()
	var staff := Forms.staff()
	grip.add_child(staff)
	var up: Vector3 = (grip.global_basis * grip.get_meta("axis_up")).normalized()
	var side := up.cross(Vector3.BACK).normalized()
	if side.is_zero_approx():
		side = Vector3.RIGHT
	staff.global_basis = Basis(side, up, side.cross(up)).scaled(Vector3.ONE * H)
	var spark := Forms.flare()
	spark.name = "Prism"
	staff.add_child(spark)
	spark.position = Vector3(0, 0.39, 0.058)
	spark.hide()
	kit.spark = spark
	var skeleton: Skeleton3D = model._skel
	if skeleton.find_bone("Waist") < 0:
		return kit
	var attachment := BoneAttachment3D.new()
	attachment.name = "SealBelt"
	skeleton.add_child(attachment)
	attachment.bone_name = "Waist"
	attachment.on_skeleton_update()
	var plate := Forms.token()
	attachment.add_child(plate)
	plate.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*H),
		attachment.global_position + Vector3(0.015, 0.025, 0.155) * H)
	kit.plate = plate
	kit.rest = plate.basis
	return kit


func _visible() -> bool:
	return is_inside_tree() and is_visible_in_tree() and is_instance_valid(_stage) and _stage.is_visible_in_tree()


func _process(_delta: float) -> void:
	if _battle == null or not _visible():
		return
	var pace := maxf(float(_battle.pace), 0.001)
	var now := float(_battle.elapsed)
	for slot in _kit:
		_prepare(_kit[slot], _battle.party[slot], pace)
	for id in _live.keys():
		var part: Dictionary = _live[id]
		# 접촉 프레임의 돌진 트윈까지 따라간 뒤 파편을 그 자리에 둔다.
		if part.broken and part.presented and part.root.get_parent() != self:
			part.root.reparent(self, true)
		if part.presented:
			part.age += maxf(now - float(part.stamp), 0.0) / pace
		part.presented = true
		part.stamp = now
		if part.broken and part.age >= BREAK_TIME:
			_cancelled(id)
		else:
			_pose(part)


func _prepare(kit: Dictionary, unit: Dictionary, pace: float) -> void:
	if not kit.has("model") or not unit.alive:
		return
	if kit.has("spark"):
		# 여러 판정 틱을 한 번에 처리해도 시전 전의 시간만큼 섬광이 짧아지지 않는다.
		kit.pulse = maxf(0.0, 0.15 - (float(_battle.elapsed) - float(kit.get("flashed", -100.0))) / pace)
		kit.spark.visible = kit.pulse > 0.0
		kit.spark.scale = Vector3.ONE * (0.05 + 0.64 * kit.pulse / 0.15)
		if kit.has("plate"):
			kit.plate.basis = kit.rest * Basis(Vector3.BACK, -0.30 * sin(PI * kit.pulse / 0.15))
	var speed := 1.0 - float(unit.get("rune_state", {}).get("chill", 0))
	if float(unit.get("slow_left", 0)) > 0.0:
		speed *= float(unit.slow)
	var until := float(unit.cd) / maxf(pace * speed, 0.001)
	if until > PREPARE or _battle._ready_skill(unit).get("id", "") != Ward.ID:
		kit.preparing = false
		return
	if not kit.preparing:
		kit.preparing = true
		kit.model.play_attack(0.60, false, false, until)


func _placed(mark: Dictionary) -> void:
	if not _visible():
		return
	var kit: Dictionary = _kit.get(mark.caster.slot, {})
	if kit.has("model"):
		if not kit.preparing:
			kit.model.play_attack(0.60, true)
		kit.flashed = _battle.elapsed
		kit.preparing = false
	_show_seal(mark, false)


func _show_seal(mark: Dictionary, restore: bool) -> void:
	var actor: Node3D = _party[mark.target.slot].actor
	var holder := Node3D.new()
	holder.name = "BronzeSeal" + str(mark.id)
	actor.add_child(holder)
	# 전열이 돌진할 때도 표적의 실제 곁에 붙어 있어야 한다.
	var camera := get_viewport().get_camera_3d()
	var facing := camera.global_basis if camera != null else Basis.IDENTITY
	holder.basis = facing.scaled(Vector3.ONE * H)
	holder.position = (Vector3.UP * 0.50 + facing.z * 0.48) * H
	var upper := Forms.half_arc(true)
	var lower := Forms.half_arc(false)
	var flash := Forms.flare()
	holder.add_child(upper)
	holder.add_child(lower)
	holder.add_child(flash)
	flash.position = Vector3(0.488, 0.0, 0.048)
	var part := {"root":holder, "up":upper, "down":lower, "flash":flash, "age":0.14 if restore else 0.0,
		"broken":false, "stamp":_battle.elapsed, "presented":false}
	_live[mark.id] = part
	_pose(part)


func _pose(part: Dictionary) -> void:
	var t := float(part.age)
	var split: bool = part.broken
	var p := clampf(t / (BREAK_TIME if split else 0.105), 0.0, 1.0)
	var scale_k := 1.0 if split else lerpf(0.73, 1.0, 1.0 - pow(1.0 - p, 3.0))
	var travel := 1.0 - pow(1.0 - p, 2.0)
	var angle := (0.196 + 0.38 * travel) if split else (0.27 * (1.0 - p) * (1.0 - p))
	for piece in [part.up, part.down]:
		var side := 1.0 if piece == part.up else -1.0
		piece.rotation.z = side * angle
		piece.scale = Vector3.ONE * scale_k
		piece.transparency = smoothstep(0.30, 1.0, p) if split else 0.0
		if split:
			piece.position = Vector3(-0.048 * travel, 0.102 * side * travel - 0.052 * p * p, 0.0)
	part.flash.visible = split and t < 0.085
	if part.flash.visible:
		part.flash.scale = Vector3.ONE * lerpf(1.09, 0.05, t / 0.085)


func _resolved(mark: Dictionary, _original: int, _taken: int) -> void:
	if not _live.has(mark.id):
		return
	var part: Dictionary = _live[mark.id]
	part.age = 0.0
	part.broken = true
	part.presented = false
	# 직교 투영에서 위치는 유지한 채 거상의 팔 뒤로 두 조각이 함께 사라지지 않게 한다.
	part.root.translate_object_local(Vector3.BACK * 0.48)
	_pose(part)
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and _visible():
		audio.play_sfx(_sound, -1.5)


func _cancelled(id: int) -> void:
	if _live.has(id):
		var holder: Node3D = _live[id].root
		_live.erase(id)
		if is_instance_valid(holder):
			holder.hide()
			holder.queue_free()
