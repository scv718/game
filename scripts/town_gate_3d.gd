extends Gate3D

## 마을 성문(성벽 성문). 2026-11-08 v2: Blender 성문(D:/game-art/pipeline/build_gatehouse.py)을
## 직접 그린다. 예전에는 성벽이 정적 Wall_Gate 모델을 두고, Gate3D 상자 + 파손 모델이 그 위에 겹쳐
## 위에서 보면 회색 상자뿐이었고 열림·닫힘도 거의 구분되지 않았다.
##  - 탑 두 개(슬레이트 지붕) + 바깥 아치 + 통로: 내구도에 따라 100/70/30/0 모델
##  - 문짝 두 장: 경첩을 돌려 닫힘(통로를 가로지름) / 열림(안쪽 양옆에 붙음)을 보여 준다(0.4초 회전)
## 충돌(통로 상자·탑 상자)과 상태 머신은 Gate3D·TownWall3D 그대로다.

const NORTH_WARD := preload("res://scripts/ward_gate.gd")
const HOUSE := {
	100: preload("res://assets/production/gate_v2/gatehouse_100.glb"),
	70: preload("res://assets/production/gate_v2/gatehouse_70.glb"),
	30: preload("res://assets/production/gate_v2/gatehouse_30.glb"),
	0: preload("res://assets/production/gate_v2/gatehouse_0.glb"),
}
const DOORS := {
	100: preload("res://assets/production/gate_v2/gate_door_100.glb"),
	70: preload("res://assets/production/gate_v2/gate_door_70.glb"),
	30: preload("res://assets/production/gate_v2/gate_door_30.glb"),
}
# 기울어진 지붕과 남아 있는 문짝에 맞춘 장식. 폐허에는 통로 옆에만 잔해를 남긴다.
const HOUSE_DETAIL := {
	100: preload("res://assets/production/westmarch/gate_roofs.res"),
	70: preload("res://assets/production/capital/breach70.res"),
	30: preload("res://assets/production/capital/breach30.res"),
	0: preload("res://assets/production/capital/breach0.res"),
}
const DOOR_DETAIL := {
	100: preload("res://assets/production/westmarch/gate_leaf.res"),
	70: preload("res://assets/production/capital/split70.res"),
	30: preload("res://assets/production/capital/split30.res"),
}
## 모델 기준 치수(배율 1): 통로 폭 6, 경첩은 통로 가장자리, 안쪽으로 0.35(Blender -Y = Godot +Z).
const MODEL_OPEN := 6.0
const HINGE_INSET := 0.35
const SWING_SECONDS := 0.4

var passage_size := Vector2(6.0, 1.0)
var door_height := 3.5
## 2026-11-16: 넓힌 성문(서문)은 문짝이 길어 안쪽으로 열면 성 안 건물을 뚫는다. 바깥(들판 쪽)으로 연다.
var doors_outward := false
var _house: Node3D = null
var _house_state := -1
var _pivots: Array[Node3D] = []
var _door_state := -1
var _swing: Tween = null


func get_footprint_size() -> Vector2:
	return passage_size / WorldCoords3D.PX_TO_UNIT


func _apply_footprint() -> void:
	super._apply_footprint()
	var visual := get_node_or_null("Visual/BodyMesh") as MeshInstance3D
	if visual != null and visual.mesh is BoxMesh:
		(visual.mesh as BoxMesh).size = Vector3(passage_size.x, door_height, passage_size.y)
		visual.position.y = door_height * 0.5


func _apply_state_visual() -> void:
	super._apply_state_visual()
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


func model_scale() -> float:
	return passage_size.x / MODEL_OPEN


func damage_state() -> int:
	if is_breached() or current_hp <= 0:
		return 0
	var r := float(current_hp) / maxf(1.0, max_hp)
	return 100 if r > 0.7 else (70 if r > 0.3 else 30)


func _rebuild_visual() -> void:
	if not is_inside_tree():
		return
	var st := damage_state()
	if doors_outward and NORTH_WARD.is_main_gate(self, passage_size.x):
		if st == _house_state:
			return
		_house_state = st
		_door_state = st if st > 0 else -1
		if not is_instance_valid(_house):
			_house = NORTH_WARD.house(self, model_scale())
		if st == 0 and is_instance_valid(_swing):
			_swing.kill()
		var hinge := Vector2(passage_size.x * 0.5, HINGE_INSET * model_scale())
		if NORTH_WARD.update(self, _house, _pivots, st, hinge):
			_update_doors(false)
		return
	if st != _house_state:
		_house_state = st
		if is_instance_valid(_house):
			_house.queue_free()
		_house = (HOUSE[st] as PackedScene).instantiate() as Node3D
		_house.name = "Gatehouse"
		_house.scale = Vector3.ONE * model_scale()
		add_child(_house)
		BuildingDressing3D._toon_no_shadow(_house)
		for mi in _house.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if doors_outward:
			BuildingDressing3D.add_detail(_house, preload("res://assets/production/westmarch/west_threshold.res"))
		if st >= 70:
			BuildingDressing3D.add_detail(_house, preload("res://assets/production/westmarch/gate_masonry.res"))
		var trim := BuildingDressing3D.add_detail(_house, HOUSE_DETAIL[st])
		trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var door_state := st if DOORS.has(st) else -1
	if door_state != _door_state:
		_door_state = door_state
		for p in _pivots:
			if is_instance_valid(p):
				p.queue_free()
		_pivots.clear()
		if door_state >= 0:
			var s := model_scale()
			for side in [-1, 1]:
				var pivot := Node3D.new()
				pivot.name = "DoorPivot%s" % ("L" if side < 0 else "R")
				pivot.position = Vector3(side * MODEL_OPEN / 2.0 * s, 0.0, HINGE_INSET * s)
				var leaf := (DOORS[door_state] as PackedScene).instantiate() as Node3D
				leaf.scale = Vector3.ONE * s
				pivot.add_child(leaf)
				add_child(pivot)
				BuildingDressing3D._toon_no_shadow(leaf)
				BuildingDressing3D.add_detail(leaf, DOOR_DETAIL[door_state])
				_pivots.append(pivot)
		_update_doors(false)


## 문짝 각도. 왼쪽 문짝은 +X로 뻗으므로 닫힘 0, 열림 -90°(안쪽 +Z로). 오른쪽은 180° 돌려 놓고 +90°.
func door_angles(open: bool) -> Array:
	var swing := PI / 2.0 if doors_outward else -PI / 2.0
	return [swing if open else 0.0, PI + (-swing if open else 0.0)]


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
