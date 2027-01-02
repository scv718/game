extends Gate3D

## 두 문의 도시 성문(정문·작은 문·뒷문). 원점 = 문짝 줄 가운데, 바깥 = -Z(FortressLayout3D.gate_frame).
##  - 문루: 내구도에 따라 100/70/30/0 모델(tools/city/bake_city.gd)
##  - 문짝 두 장: 경첩을 돌려 닫힘(통로를 가로지름) / 열림(통로 양옆에 붙음)을 보여 준다(0.4초 회전)
## 상태 머신은 Gate3D, 문루 충돌 상자는 TownWall3D가 맡는다.

const SWING_SECONDS := 0.4

var gate_id := "west"
var passage_size := Vector2(6.0, 1.0)
var door_height := 3.5
var _house: MeshInstance3D = null
var _house_state := -1
var _pivots: Array[Node3D] = []
var _door_state := -1
var _swing: Tween = null


## 문 밖 성벽 줄의 가운데(문짝은 깊은 통로 안쪽에 있다). 문 앞에 모인 적과의 거리는 여기서 잰다.
func front() -> Vector3:
	return global_transform * Vector3(0.0, 0.0, -maxf(0.0, float(FortressLayout3D.GATES[gate_id].door_at)))


## 이 문을 지나야 성 안에 들어가는 자리인가: 성 밖이거나, 이 문 통로의 문짝 바깥쪽.
func is_outside(p: Vector3, in_town: bool) -> bool:
	if not in_town:
		return true
	var l := to_local(p)
	return l.z < 0.0 and l.z > -float(FortressLayout3D.GATES[gate_id].door_at) - 1.0 and absf(l.x) < passage_size.x / 2.0 + 2.0


## 부서진 문을 지나 통로 안쪽 끝을 벗어나는 자리(들어오던 줄 그대로).
func exit_point(from: Vector3) -> Vector3:
	var half := passage_size.x / 2.0 - 2.0
	return to_global(Vector3(clampf(to_local(from).x, -half, half), 0.0, float(FortressLayout3D.GATES[gate_id].inner) + 3.0))


func get_footprint_size() -> Vector2:
	return passage_size / WorldCoords3D.PX_TO_UNIT


func _apply_state_visual() -> void:
	# 자리표시 상자는 쓰지 않는다(성문 모델이 문짝까지 그린다).
	var visual := get_node_or_null("Visual/BodyMesh") as MeshInstance3D
	if visual != null:
		visual.visible = false
	_update_doors(true)


## Gate3D는 여기서 공용 파손 모델(DamagePresentation)을 붙이지만, 마을 성문은 자기 모델을 쓴다.
func _setup_damage_visual() -> void:
	_rebuild_visual()


func _sync_damage_visual() -> void:
	_rebuild_visual()


func damage_state() -> int:
	if is_breached() or current_hp <= 0:
		return 0
	var r := float(current_hp) / maxf(1.0, max_hp)
	return 100 if r > 0.7 else (70 if r > 0.3 else 30)


func _rebuild_visual() -> void:
	if not is_inside_tree():
		return
	var st := damage_state()
	if st == _house_state:
		return
	_house_state = st
	if _house == null:
		_house = CityArt3D.part(self, "gates", "%s_house_100" % gate_id)
		_house.name = "Gatehouse"
	_house.mesh = CityArt3D.mesh("gates", "%s_house_%d" % [gate_id, st])
	_door_state = st if st > 0 else -1
	for p in _pivots:
		if is_instance_valid(p):
			p.queue_free()
	_pivots.clear()
	if _door_state > 0:
		var hinge := passage_size.x / 2.0
		for side in 2:
			var pivot := Node3D.new()
			pivot.name = "DoorPivot%s" % ("L" if side == 0 else "R")
			pivot.position.x = -hinge if side == 0 else hinge
			add_child(pivot)
			CityArt3D.part(pivot, "gates", "%s_leaf%d_%d" % [gate_id, side, _door_state]).position = -pivot.position
			_pivots.append(pivot)
	_update_doors(false)


## 문짝 각도 [왼쪽, 오른쪽]. 닫힘 0, 열림은 도는 쪽(FortressLayout3D.GATES.swing, 1 = 바깥)으로 90도.
func door_angles(open: bool) -> Array:
	var swing := PI / 2.0 * float(FortressLayout3D.GATES[gate_id].swing) if open else 0.0
	return [swing, -swing]


func _update_doors(animated: bool) -> void:
	if _pivots.is_empty():
		return
	var target := door_angles(is_open())
	if is_instance_valid(_swing):
		_swing.kill()
	if not animated or not is_inside_tree():
		for i in _pivots.size():
			_pivots[i].rotation.y = target[i]
		return
	_swing = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for i in _pivots.size():
		_swing.tween_property(_pivots[i], "rotation:y", target[i], SWING_SECONDS)


func get_house_state() -> int:
	return _house_state


func get_door_pivots() -> Array[Node3D]:
	return _pivots
