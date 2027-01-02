extends Node3D
class_name TownNpcs3D

## - 성문 경비: 낮에 마을 성문(FortressLayout3D.TOWN_GATES)마다 판금 창병 둘이 문루 앞 양옆에서 바깥을 보고 선다.
##   (안쪽은 안으로 열리는 성문짝에 가려 안 보였다.)
##   밤에는 숨긴다(병사들은 부대로 출전). 장식용: 충돌·클릭 없음, 실제 병력 수와 무관.

## 성문 경비: 문루 앞면에서 바깥으로 GUARD_OUT, 통로 가장자리에서 옆으로 GUARD_SIDE
const GUARD_OUT := 1.5
const GUARD_SIDE := 1.4
const GUARDS_PER_GATE := 2

var guards: Array[Node3D] = []
var _guard_models: Array[MilitiaDisplay3D] = []
var _built := false
var _night := false


func _ready() -> void:
	add_to_group("town_npcs_3d")
	var time := get_node_or_null("/root/GameTime")
	if time != null:
		time.phase_changed.connect(_on_phase_changed)
		_night = time.get_phase() == time.Phase.NIGHT


func _on_phase_changed(phase: int, _day: int) -> void:
	var time := get_node_or_null("/root/GameTime")
	_night = time != null and phase == time.Phase.NIGHT
	_apply_visible()


func _process(delta: float) -> void:
	if _built:
		if not _night:
			for guard in _guard_models:
				guard.advance(0.0, delta, 0.0, 1.0, null, 0.0)
		return
	# 시설 건물이 장면에 다 놓인 뒤 한 번 만든다.
	if get_tree().get_nodes_in_group("service_buildings_3d").is_empty():
		return
	_built = true
	_build_guards()
	_apply_visible()


func _build_guards() -> void:
	var look := SquadRoster3D.soldier_look(false)
	for g in FortressLayout3D.GATES:
		var frame := FortressLayout3D.gate_frame(g)
		# 문루 충돌 상자의 가장 바깥 면 앞.
		var face := 0.0
		for b in CityArt3D.data().boxes["gate_" + g]:
			face = minf(face, float(b[1]) - float(b[3]))
		var outward := -frame.basis.z
		for s in [-1.0, 1.0]:
			var node := Node3D.new()
			node.name = "GateGuard%d" % guards.size()
			node.add_to_group("gate_guards_3d")
			add_child(node)
			node.global_position = frame * Vector3(s * (float(FortressLayout3D.GATES[g].width) / 2.0 + GUARD_SIDE), 0.0, face - GUARD_OUT)
			var visual := Node3D.new()
			node.add_child(visual)
			var model := MilitiaDisplay3D.attach(visual, null, look)
			if model != null:
				model.station(outward, 0.78)
				_guard_models.append(model)
			else:
				var sprite := MercSprite3D.attach(visual, null, look)
				MercSprite3D.update(sprite, outward, 0.0)
			guards.append(node)


func _apply_visible() -> void:
	for n in guards:
		n.visible = not _night
