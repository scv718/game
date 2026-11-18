extends Node
class_name TownBuilder3D

## 마을 건설 도구(2026-11-04 사용자 결정). 낮에만 쓴다.
## - house: 원하는 곳(다른 건물과 겹치지 않는 풀밭)에 민가를 짓는다. 목재 20, 1채당 일반병 상한 +2(SquadCapacity).
##   R로 90° 회전, 지을 때마다 집 모양(HOUSE_VARIANTS)이 바뀐다.
## - town_wall: 둘레 성벽과 같은 요새 성벽 구간을 짓는다. R로 45° 회전.
## - road_dirt / road_stone: 두 번 클릭해 흙길·돌길을 깐다(지면 그림, 길찾기 영향 없음).
## - move: 성을 포함해 모든 건물(핵심 건물·민가·시설·생산 건물·성벽 구간·플레이어 성벽)을 집어 옮긴다.
##   클릭으로 집고, 다시 클릭으로 내려놓는다. R 90° 회전, 우클릭/Esc 취소(원위치).
## 마을 배치 스크립트(TownFill3D/TownWall3D/GroundTiles3D)의 공개 함수만 쓴다.

## 2026-11-17: town_wall = 목책(목재), stone_wall = 돌 성벽(건축 길드 Lv.3 + 채석장 광부, 석재 40).
const MODES := ["house", "town_wall", "stone_wall", "watchtower", "road_dirt", "road_stone", "move"]
const LABELS := {"house": "민가", "town_wall": "목책", "stone_wall": "돌 성벽", "watchtower": "감시탑", "road_dirt": "흙길", "road_stone": "돌길", "move": "건물 옮기기"}
## 비용(프로토타입). 돌길은 4u마다 석재 1.
const COSTS := {"house": {"wood": 20}, "town_wall": {"wood": 10}, "stone_wall": {"stone": 40, "wood": 10}, "watchtower": {"wood": 30, "stone": 10}, "road_dirt": {}, "road_stone": {"stone": 1}}
const STONE_ROAD_STEP := 4.0
const MAX_ROAD_LENGTH := 80.0
const HOUSE_VARIANTS := ["house", "stonehouse", "shack", "house", "longhouse"]
## 2026-11-17: 플레이어가 짓는 성벽은 목책(체력 200). 성벽 창에서 돌 성벽(400)으로 업그레이드한다.
const WALL_STYLE := "palisade"
const WALL_LENGTH := 12.0
const MOVE_SNAP := 0.5
const PICK_MASK := CollisionLayers3D.BUILDING | CollisionLayers3D.WALL
const VALID := Color(0.3, 0.9, 0.4, 0.45)
const INVALID := Color(0.95, 0.3, 0.3, 0.45)

signal feedback(text: String)
signal mode_changed(mode: String)

var mode := ""
var _mouse := Vector2.ZERO
var _rotation := 0.0
var _ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _road_start := Vector3.INF
var _lifted: Node3D = null
var _lift_origin := Transform3D.IDENTITY
var _lift_offset := Vector3.ZERO
var _valid := false
var _house_variant := 0


func _ready() -> void:
	name = "TownBuilder3D"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("town_builder_3d")


func is_active() -> bool:
	return mode != ""


func begin(new_mode: String) -> bool:
	if not new_mode in MODES:
		return false
	if not _is_day():
		feedback.emit("건설은 낮에만 할 수 있습니다")
		return false
	# 2026-11-17: 건축 길드 레벨이 필요한 항목만 막는다(기본 건설은 항상 가능).
	var locked := EngineerWorks3D.build_block(get_tree(), new_mode)
	if locked != "":
		feedback.emit(locked)
		return false
	cancel()
	var placement := get_tree().get_first_node_in_group("building_placement")
	if placement != null and placement.has_method("is_active") and placement.is_active():
		placement._set_active(false)
	mode = new_mode
	_rotation = 0.0
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.no_depth_test = true
	_ghost = MeshInstance3D.new()
	_ghost.mesh = BoxMesh.new()
	_ghost.material_override = _ghost_mat
	_ghost.visible = false
	_world().add_child(_ghost)
	feedback.emit("%s · 좌클릭 %s · 우클릭/Esc 취소%s" % [LABELS[mode], "집기/놓기" if mode == "move" else "짓기", " · R 회전" if mode in ["town_wall", "stone_wall", "move"] else ""])
	mode_changed.emit(mode)
	return true


func cancel() -> void:
	if _lifted != null and is_instance_valid(_lifted):
		_lifted.global_transform = _lift_origin
	_lifted = null
	_road_start = Vector3.INF
	if _ghost != null and is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null
	if mode != "":
		mode = ""
		mode_changed.emit(mode)


func _world() -> Node:
	var world := get_tree().get_first_node_in_group("world3d")
	return world if world != null else get_parent()


# ── 입력 ─────────────────────────────────────────────────────

## Esc는 옵션 메뉴보다 먼저 받아 건설 도구만 끈다(BuildingPlacement3D와 같은 규약).
func _input(event: InputEvent) -> void:
	if mode != "" and event.is_action_pressed("ui_cancel"):
		cancel()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if mode == "":
		return
	if not _is_day():
		cancel()
		return
	if event is InputEventMouseMotion:
		_mouse = event.position
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		if mode in ["town_wall", "stone_wall"]:
			_rotation = fposmod(_rotation + PI / 4.0, TAU)
		elif mode in ["house", "watchtower"]:
			_rotation = fposmod(_rotation + PI / 2.0, TAU)
		elif mode == "move" and _lifted != null:
			_lifted.rotate_y(PI / 2.0)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		_mouse = event.position
		if event.button_index == MOUSE_BUTTON_RIGHT:
			cancel()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			click_at(ground_point(_mouse))
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if mode == "":
		return
	update_preview(ground_point(_mouse))


func ground_point(screen: Vector2) -> Vector3:
	var cam := get_tree().get_first_node_in_group("camera_controller_3d")
	if cam == null or not cam.has_method("ground_point_from_screen"):
		return Vector3.INF
	return cam.ground_point_from_screen(screen)


# ── 미리보기 ─────────────────────────────────────────────────

## 마우스 지면 위치에 따라 고스트·들고 있는 건물을 갱신한다(테스트에서도 직접 부른다).
func update_preview(point: Vector3) -> void:
	if not point.is_finite() or _ghost == null:
		return
	match mode:
		"house":
			var foot: Vector2 = TownFill3D.house_footprint(house_kind())
			var size := Vector3(foot.x, 2.4, foot.y)
			var xf := Transform3D(Basis(Vector3.UP, _rotation), _snap(point) + Vector3(0, size.y / 2.0, 0))
			_valid = _affordable(COSTS["house"]) and _area_free(xf, size - Vector3(0.4, 0, 0.4), []) 				and WorldCoords3D.world_bounds_aabb().has_point(Vector3(point.x, WorldCoords3D.GROUND_Y, point.z))
			_show_ghost(xf, size)
		"watchtower":
			var foot: Vector2 = TownFill3D.house_footprint("watchtower")
			var size := Vector3(foot.x, 6.0, foot.y)
			var xf := Transform3D(Basis(Vector3.UP, _rotation), _snap(point) + Vector3(0, size.y / 2.0, 0))
			_valid = _affordable(COSTS["watchtower"]) and _area_free(xf, size - Vector3(0.4, 0, 0.4), []) 				and WorldCoords3D.world_bounds_aabb().has_point(Vector3(point.x, WorldCoords3D.GROUND_Y, point.z))
			_show_ghost(xf, size)
		"town_wall", "stone_wall":
			var st: Dictionary = TownWall3D.STYLES[_wall_style()]
			var size := Vector3(WALL_LENGTH, float(st["wall_h"]) * FortressLayout3D.BUILDING_SCALE, float(st["thick"]) * FortressLayout3D.BUILDING_SCALE)
			var xf := Transform3D(Basis(Vector3.UP, _rotation), _snap(point) + Vector3(0, size.y / 2.0, 0))
			_valid = _affordable(COSTS[mode]) and _area_free(xf, size, []) \
				and (mode != "stone_wall" or EngineerWorks3D.stone_unlocked(get_tree()))
			_show_ghost(xf, size)
		"road_dirt", "road_stone":
			if _road_start.is_finite():
				var a := _road_start
				var length := minf(WorldCoords3D.distance_xz(a, point), MAX_ROAD_LENGTH)
				var dir := Vector3(point.x - a.x, 0, point.z - a.z).normalized()
				var b := a + dir * length
				_valid = length > 1.0 and _affordable(road_cost(mode, length))
				_show_ghost(Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), (a + b) / 2.0 + Vector3(0, 0.1, 0)), Vector3(_road_half(mode) * 2.0, 0.2, maxf(length, 0.1)))
			else:
				_valid = true
				_show_ghost(Transform3D(Basis.IDENTITY, point + Vector3(0, 0.1, 0)), Vector3(_road_half(mode) * 2.0, 0.2, _road_half(mode) * 2.0))
		"move":
			if _lifted != null:
				var p := _snap(point) + _lift_offset
				_lifted.global_position = Vector3(p.x, _lift_origin.origin.y, p.z)
				var b := global_bounds(_lifted)
				_valid = _area_free(Transform3D(Basis.IDENTITY, b.get_center()), b.size - Vector3(0.6, 0, 0.6), _bodies_of(_lifted)) \
					and WorldCoords3D.world_bounds_aabb().grow(1.0).encloses(AABB(Vector3(b.position.x, WorldCoords3D.GROUND_Y, b.position.z), Vector3(b.size.x, 0, b.size.z)))
				_show_ghost(Transform3D(Basis.IDENTITY, b.get_center()), b.size + Vector3(0.4, 0.4, 0.4))
			else:
				var hover := pick_movable(_mouse)
				_valid = hover != null
				if hover != null:
					var hb := global_bounds(hover)
					_show_ghost(Transform3D(Basis.IDENTITY, hb.get_center()), hb.size + Vector3(0.4, 0.4, 0.4))
				else:
					_ghost.visible = false


func _show_ghost(xf: Transform3D, size: Vector3) -> void:
	(_ghost.mesh as BoxMesh).size = size
	_ghost.global_transform = xf
	_ghost_mat.albedo_color = VALID if _valid else INVALID
	_ghost.visible = true


func _snap(p: Vector3) -> Vector3:
	return Vector3(snappedf(p.x, MOVE_SNAP), WorldCoords3D.GROUND_Y, snappedf(p.z, MOVE_SNAP))


# ── 실행 ─────────────────────────────────────────────────────

func click_at(point: Vector3) -> bool:
	if not point.is_finite():
		return false
	update_preview(point)
	match mode:
		"house":
			return _build_house(point)
		"town_wall", "stone_wall":
			return _build_wall(point)
		"watchtower":
			return _build_tower(point)
		"road_dirt", "road_stone":
			if not _road_start.is_finite():
				_road_start = Vector3(point.x, 0, point.z)
				feedback.emit("끝 지점을 클릭하세요")
				return true
			return _build_road(point)
		"move":
			if _lifted == null:
				return lift(pick_movable(_mouse))
			return drop()
	return false


func house_kind() -> String:
	return HOUSE_VARIANTS[_house_variant % HOUSE_VARIANTS.size()]


func _build_house(point: Vector3) -> bool:
	if not _affordable(COSTS["house"]):
		feedback.emit("목재가 부족합니다")
		return false
	if not _valid:
		feedback.emit("다른 건물과 겹칩니다")
		return false
	var fill := _find_town_fill()
	if fill == null:
		return false
	_pay(COSTS["house"])
	var house: Node3D = fill.build_house_at(house_kind(), _snap(point), _rotation)
	_house_variant += 1
	feedback.emit("민가 완성 · 일반병 상한 %d명" % SquadCapacity.soldier_cap(get_tree()))
	return house != null


func _build_tower(point: Vector3) -> bool:
	if not _valid:
		feedback.emit("감시탑을 놓을 수 없는 자리입니다" if _affordable(COSTS["watchtower"]) else "목재 30 · 석재 10이 필요합니다")
		return false
	var fill := _find_town_fill()
	if fill == null:
		return false
	_pay(COSTS["watchtower"])
	var tower: Node3D = fill.build_tower_at(_snap(point), _rotation)
	feedback.emit("감시탑 완성 · 클릭해서 병사를 올리세요")
	return tower != null


func _wall_style() -> String:
	return SiegeTarget3D.STONE_STYLE if mode == "stone_wall" else WALL_STYLE


func _build_wall(point: Vector3) -> bool:
	if not _valid:
		var locked := EngineerWorks3D.stone_block(get_tree()) if mode == "stone_wall" else ""
		if locked != "":
			feedback.emit(locked)
		elif not _affordable(COSTS[mode]):
			feedback.emit("%s이 필요합니다" % cost_text(COSTS[mode]))
		else:
			feedback.emit("성벽을 놓을 수 없는 자리입니다")
		return false
	_pay(COSTS[mode])
	var piece := TownWall3D.make_segment(_wall_style(), FortressLayout3D.BUILDING_SCALE, WALL_LENGTH)
	piece.name = "PlayerWallSegment"
	piece.set_meta(SiegeTarget3D.META_PLAYER_WALL, true)
	var parent := _world().find_child("TownWall3D", true, false)
	(parent if parent != null else _world()).add_child(piece)
	piece.global_transform = Transform3D(Basis(Vector3.UP, _rotation), _snap(point))
	NavigationPolicy3D.request_rebuild_debounced(get_tree())
	feedback.emit("%s을 지었습니다" % LABELS[mode])
	return true


func _build_road(point: Vector3) -> bool:
	var a := _road_start
	var length := minf(WorldCoords3D.distance_xz(a, point), MAX_ROAD_LENGTH)
	if length <= 1.0:
		return false
	var cost := road_cost(mode, length)
	if not _affordable(cost):
		feedback.emit("석재가 부족합니다")
		return false
	var dir := Vector3(point.x - a.x, 0, point.z - a.z).normalized()
	var b := a + dir * length
	var ground := _world().find_child("GroundTiles3D", true, false)
	if ground == null or not ground.add_road(Vector2(a.x, a.z), Vector2(b.x, b.z), _road_half(mode), mode == "road_stone"):
		feedback.emit("더 이상 길을 깔 수 없습니다")
		return false
	_pay(cost)
	# 이어서 깔기: 끝점이 다음 길의 시작점이 된다.
	_road_start = b
	feedback.emit("%s를 깔았습니다" % LABELS[mode])
	return true


func road_cost(road_mode: String, length: float) -> Dictionary:
	if road_mode != "road_stone":
		return {}
	return {"stone": int(ceil(length / STONE_ROAD_STEP)) * int(COSTS["road_stone"]["stone"])}


func _road_half(road_mode: String) -> float:
	return 2.1 if road_mode == "road_stone" else 2.4


# ── 옮기기 ───────────────────────────────────────────────────

func lift(node: Node3D) -> bool:
	if node == null:
		return false
	_lifted = node
	_lift_origin = node.global_transform
	# 집은 건물은 커서 위치를 중심으로 따라온다.
	_lift_offset = Vector3.ZERO
	feedback.emit("옮길 자리를 클릭하세요 · R 회전")
	return true


func drop() -> bool:
	if _lifted == null:
		return false
	if not _valid:
		feedback.emit("다른 건물과 겹칩니다")
		return false
	var moved := _lifted
	_lifted = null
	SiegeTarget3D.forget_bounds(moved)
	if moved is Wall3D:
		moved.refresh_visual()
	var fill := _find_town_fill()
	if fill != null:
		fill.refresh_aprons()
	NavigationPolicy3D.request_rebuild_debounced(get_tree())
	feedback.emit("옮겼습니다")
	return true


## 화면 좌표 아래에서 옮길 수 있는 건물 뿌리를 찾는다.
func pick_movable(screen: Vector2) -> Node3D:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var from := camera.project_ray_origin(screen)
	var query := PhysicsRayQueryParameters3D.create(from, from + camera.project_ray_normal(screen) * 2000.0, PICK_MASK)
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	return movable_root(hit["collider"])


static func movable_root(node: Node) -> Node3D:
	while node != null:
		if node is Gate3D:
			return null
		for group in ["movable_3d", "core_buildings_3d", "buildings_3d", "walls_3d"]:
			if node.is_in_group(group):
				return node as Node3D
		node = node.get_parent()
	return null


static func global_bounds(node: Node3D) -> AABB:
	var found := false
	var b := AABB(node.global_position, Vector3.ZERO)
	for child in node.find_children("*", "CollisionShape3D", true, false):
		var cs := child as CollisionShape3D
		if cs.disabled or cs.shape == null or not cs.shape is BoxShape3D:
			continue
		var size: Vector3 = (cs.shape as BoxShape3D).size
		var box := cs.global_transform * AABB(-size / 2.0, size)
		b = box if not found else b.merge(box)
		found = true
	if not found:
		for child in node.find_children("*", "VisualInstance3D", true, false):
			var vi := child as VisualInstance3D
			if vi is Light3D:
				continue
			var box := vi.global_transform * vi.get_aabb()
			b = box if not found else b.merge(box)
			found = true
	return b


func _bodies_of(node: Node) -> Array[RID]:
	var rids: Array[RID] = []
	for n in [node] + node.find_children("*", "CollisionObject3D", true, false):
		if n is CollisionObject3D:
			rids.append((n as CollisionObject3D).get_rid())
	return rids


func _area_free(xf: Transform3D, size: Vector3, exclude: Array[RID]) -> bool:
	var shape := BoxShape3D.new()
	shape.size = Vector3(maxf(size.x, 0.2), maxf(size.y, 0.2), maxf(size.z, 0.2))
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = xf
	query.collision_mask = CollisionLayers3D.MASK_PLACEMENT_BLOCKERS
	query.exclude = exclude
	var space := get_viewport().get_camera_3d().get_world_3d().direct_space_state if get_viewport().get_camera_3d() != null else _world().get_viewport().world_3d.direct_space_state
	return space.intersect_shape(query, 1).is_empty()


# ── 마을 노드 ───────────────────────────────────────────────

func _find_town_fill() -> Node:
	return _world().find_child("TownFill3D", true, false)


# ── 비용 ─────────────────────────────────────────────────────

func _affordable(cost: Dictionary) -> bool:
	for id in cost:
		if _res().get_amount(id) < int(cost[id]):
			return false
	return true


func _pay(cost: Dictionary) -> void:
	for id in cost:
		_res().spend(id, int(cost[id]))


static func cost_text(cost: Dictionary) -> String:
	if cost.is_empty():
		return "무료"
	var names := {"wood": "목재", "stone": "석재", "gold": "골드", "arcane_dust": "비전 가루", "mooncap": "달빛버섯"}
	var parts: Array[String] = []
	for id in cost:
		parts.append("%s %d" % [names.get(id, id), int(cost[id])])
	return " · ".join(parts)


func _is_day() -> bool:
	var time := get_node_or_null("/root/GameTime")
	return time == null or time.get_phase() == time.Phase.DAY


func _res() -> Node:
	return get_node("/root/VillageResources")
