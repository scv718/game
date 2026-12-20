extends Node3D
class_name TownNpcs3D

## - 성문 경비: 낮에 마을 성문(FortressLayout3D.TOWN_GATES)마다 판금 창병 둘이 성문 바깥 양옆(성문 탑 앞)에서 바깥을 보고 선다.
##   (안쪽은 안으로 열리는 성문짝에 가려 안 보였다.)
##   밤에는 숨긴다(병사들은 부대로 출전). 장식용: 충돌·클릭 없음, 실제 병력 수와 무관.
## - 카메라 쪽 간판(2026-11-19, 사용자: "건물 뒷모습만 보면 구분이 안 간다" → 카메라 쪽 간판 달기):
##   정면이 동·서를 보는 시설은 카메라(남쪽)에 옆면만 보이므로, 건물 모델과 같은 문양 간판(Blender run_signs.py)을
##   정면 쪽 남쪽 모서리에 따로 세워 카메라를 보게 한다. 판은 길 쪽으로 뻗는다(건물 벽을 뚫지 않게). 밤에도 서 있다.

## 성문 경비: 성문 중심에서 바깥으로 GUARD_OUT, 옆으로 통로 반폭 + GUARD_SIDE(성문 탑 앞)
const GUARD_OUT := 7.0
const GUARD_SIDE := 1.4
const GUARDS_PER_GATE := 2
const SIGN_DIR := "res://assets/production/lowpoly_services/"
## 시설 → 간판 문양(건물 모델 간판과 같은 그림)
const SIGNS := {"svc_smithy": "anvil", "svc_engineer": "gear", "svc_runesmith": "rune",
	"svc_warehouse": "crate", "svc_trading": "scales"}
## 간판 기둥: 정면 벽에서 바깥으로, 남쪽 모서리에서 안쪽으로
const SIGN_OUT := 1.0
const SIGN_SOUTH_INSET := 1.2

var guards: Array[Node3D] = []
var _guard_models: Array[MilitiaDisplay3D] = []
var signs: Array[Node3D] = []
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
	_build_signs()
	_apply_visible()


## 그림 맨 아래 불투명 픽셀 아래 빈 줄 수.
static func _bottom_margin(tex: Texture2D) -> float:
	var img := tex.get_image()
	if img == null:
		return 0.0
	if img.is_compressed():
		img.decompress()
	for y in range(img.get_height() - 1, -1, -1):
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				return float(img.get_height() - 1 - y)
	return 0.0


func _build_guards() -> void:
	var look := SquadRoster3D.soldier_look(false)
	var ring: Dictionary = FortressLayout3D.RINGS[0]
	for g in FortressLayout3D.TOWN_GATES:
		var gate := Vector3(g.x, 0.0, g.y)
		# 성벽은 축에 나란하므로 바깥 방향을 가까운 축으로 맞춘다.
		var outward := Vector3(signf(g.x), 0.0, 0.0) if absf(g.x) > absf(g.y) else Vector3(0.0, 0.0, signf(g.y))
		var side := Vector3(outward.z, 0.0, -outward.x)
		var half := TownWall3D.gate_half_open(ring, g) + GUARD_SIDE
		for s in [-1.0, 1.0]:
			var node := Node3D.new()
			node.name = "GateGuard%d" % guards.size()
			node.add_to_group("gate_guards_3d")
			add_child(node)
			node.global_position = WorldCoords3D.flatten(gate + outward * GUARD_OUT + side * half * s)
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


## 간판 자리: 정면이 동·서인 시설만. {"pos", "board_east"} (판이 동쪽으로 뻗는지). 정면이 남·북이면 빈 사전.
static func sign_spot(kind: String) -> Dictionary:
	for entry in TownFill3D.LAYOUT:
		if entry[0] != kind:
			continue
		var yaw := float(entry[3])
		var front := Vector3(sin(yaw), 0.0, cos(yaw))
		if absf(front.x) < 0.5:
			return {}
		var foot: Vector2 = TownFill3D.KINDS[kind][1]
		# 90도 돌아 있으므로 세계 x 반폭 = foot.y/2, z 반폭 = foot.x/2
		var c := Vector3(float(entry[1]), 0.0, float(entry[2]))
		var pos := c + front * (foot.y / 2.0 + SIGN_OUT) + Vector3(0, 0, foot.x / 2.0 - SIGN_SOUTH_INSET)
		return {"pos": WorldCoords3D.flatten(pos), "board_east": front.x > 0.0}
	return {}


static func sign_path(kind: String, board_east: bool) -> String:
	return SIGN_DIR + "sign_%s_%s.glb" % [SIGNS.get(kind, ""), "r" if board_east else "l"]


func _build_signs() -> void:
	for kind in SIGNS:
		var spot := sign_spot(kind)
		if spot.is_empty() or not ResourceLoader.exists(sign_path(kind, spot.board_east)):
			continue
		var scene := load(sign_path(kind, spot.board_east)) as PackedScene
		var node := scene.instantiate() as Node3D
		node.name = "Sign_" + kind
		node.add_to_group("shop_signs_3d")
		node.set_meta("service_type", kind)
		node.scale = Vector3.ONE * FortressLayout3D.BUILDING_SCALE
		add_child(node)
		node.global_position = spot.pos
		signs.append(node)


func _apply_visible() -> void:
	for n in guards:
		n.visible = not _night
