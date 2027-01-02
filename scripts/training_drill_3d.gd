extends Node3D
class_name TrainingDrill3D

## 훈련장 연습(2026-11-18, 사용자: "허수아비에 병사들이 목재창 휘두르거나 활쏘기"). 낮에 훈련장 마당에서
## 창병이 허수아비를 찌르고, 궁병이 사선에서 과녁에 활을 쏜다. 장식용(충돌 없음, 실제 병력과 무관).
## 일반병이 한 명도 없으면 비워 두고, 밤에는 숨긴다(병사들이 출전).
## 자리는 새 도시 훈련장 모델 좌표. Blender (x, y) = 모델 로컬 (x, 0, -y).

## 허수아비 셋, 과녁 셋(DrillRange 모델의 자리). 창병은 허수아비 옆에 서서 옆으로 찌르고, 궁수는 앞쪽 사선에 선다.
const SPEAR_SPOTS := [Vector2(-6.6, -0.96), Vector2(-2.0, -2.38), Vector2(2.9, -0.88)]
const SPEAR_TARGETS := [Vector2(-4.59, -0.96), Vector2(0.0, -2.38), Vector2(4.85, -0.88)]
const BOW_SPOTS := [Vector2(6.9, -4.4), Vector2(10.2, -3.6)]
const BOW_TARGETS := [Vector2(5.79, 2.72), Vector2(9.45, 2.72)]
## 허수아비·과녁 크기에 맞춘 전시 크기.
const DRILL_SCALE := 0.55
const DRILL_ANGLE := deg_to_rad(70.0)
const DUMMY_DISTANCE := 2.9
const BULLSEYE_HEIGHT := 3.0
const BULLSEYE_DEPTH := 0.45
const SWING_EVERY := 1.4
const SHOOT_EVERY := 2.2
const ARROW_COLOR := Color(0.85, 0.75, 0.45)

var drillers: Array = []
var _yard: Node3D
var _last_pose := Transform3D.IDENTITY
var _built := false
var _night := false


func _ready() -> void:
	add_to_group("training_drill_3d")
	var time := get_node_or_null("/root/GameTime")
	if time != null:
		time.phase_changed.connect(func(phase: int, _d: int): _night = phase == time.Phase.NIGHT; _apply_visible())
		_night = time.get_phase() == time.Phase.NIGHT


func _local_to_world(yard: Node3D, p: Vector2) -> Vector3:
	return WorldCoords3D.flatten(yard.global_transform * Vector3(p.x, 0.0, -p.y))


func _build() -> void:
	var yard := TrainingGround3D.find(get_tree())
	if yard == null or not yard.is_inside_tree():
		return
	_yard = yard
	_last_pose = yard.global_transform
	_built = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 2016
	for i in SPEAR_SPOTS.size():
		_add(yard, SPEAR_SPOTS[i], SPEAR_TARGETS[i], false, rng.randf() * SWING_EVERY)
	for i in BOW_SPOTS.size():
		_add(yard, BOW_SPOTS[i], BOW_TARGETS[i], true, rng.randf() * SHOOT_EVERY)
	_apply_visible()


func _add(yard: Node3D, spot: Vector2, target: Vector2, archer: bool, delay: float) -> void:
	var node := Node3D.new()
	node.name = "Archer" if archer else "Spearman"
	node.add_to_group("training_drillers_3d")
	add_child(node)
	node.global_position = _local_to_world(yard, spot)
	var visual := Node3D.new()
	node.add_child(visual)
	var look := SquadRoster3D.soldier_look(archer)
	var model := MilitiaDisplay3D.attach(visual, null, look)
	var sprite := MercSprite3D.attach(visual, null, look) if model == null else null
	var aim := _local_to_world(yard, target)
	drillers.append({"node": node, "sprite": sprite, "archer": archer, "aim": aim, "left": delay,
			"spot": spot, "target": target})
	drillers.back().model = model
	if model != null:
		drillers.back().turn = DRILL_ANGLE * signf(target.x - spot.x)
		model.station(aim - node.global_position, DRILL_SCALE, 0.0)
		_drill_pose(drillers.back(), 0.0)
	else:
		MercSprite3D.update(sprite, aim - node.global_position, 0.0)


## 마당에 그려진 기준점은 그대로 두고 허수아비 옆에서 찌른다. 마당 회전도 같은 축을 따른다.
func _drill_pose(row: Dictionary, delta: float) -> Vector3:
	var model: MilitiaDisplay3D = row.model
	var axis: Vector3 = (row.node.global_position - row.aim).normalized()
	var point: Vector3 = row.aim
	if row.archer:
		point += Vector3.UP * BULLSEYE_HEIGHT + axis * BULLSEYE_DEPTH
	else:
		model.global_position = point + axis.rotated(Vector3.UP, row.turn) * DUMMY_DISTANCE
	model.drill(delta, row.left, point)
	return point


func _process(delta: float) -> void:
	if not _built:
		_build()
		return
	if _night or not visible or not is_instance_valid(_yard):
		return
	# The yard can be carried or rotated in build mode. Keep both ends of the
	# drill on their painted marks, including after a move is cancelled.
	if _yard.global_transform != _last_pose:
		_last_pose = _yard.global_transform
		for d in drillers:
			d.node.global_position = _local_to_world(_yard, d.spot)
			d.aim = _local_to_world(_yard, d.target)
			MercSprite3D.update(d.sprite, d.aim - d.node.global_position, 0.0)
	for d in drillers:
		var model: MilitiaDisplay3D = d.model
		var point: Vector3 = d.aim
		if model != null:
			point = _drill_pose(d, delta)
		d.left -= delta
		if d.left > 0.0:
			continue
		d.left = (SHOOT_EVERY if d.archer else SWING_EVERY) * randf_range(0.85, 1.15)
		var from: Vector3 = d.node.global_position
		if model != null:
			model.strike_at(d.aim, point, 1.0)
			if d.archer:
				var flight := RangedSkills3D.flight_time(from + Vector3.UP * 1.2, d.aim + Vector3.UP * 1.1, false)
				model.release_arrow(self, point, flight)
			continue
		MercSprite3D.play_attack(d.sprite, d.aim - from)
		if d.archer:
			RangedSkills3D.shot(from + Vector3.UP * 1.2, d.aim + Vector3.UP * 1.1, self, ARROW_COLOR)


## 일반병이 없거나 밤이면 숨긴다.
func _apply_visible() -> void:
	var roster := get_tree().get_first_node_in_group("squad_roster_3d") if is_inside_tree() else null
	var has_soldiers: bool = roster == null or roster.available_soldiers() > 0
	visible = not _night and has_soldiers
	for d in drillers:
		if not _night:
			MercSprite3D.update(d.sprite, d.aim - d.node.global_position, 0.0)
