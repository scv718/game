extends Node
class_name TownBuilder3D

## 마을 건설 도구(2026-11-04 사용자 결정). 낮에만 쓴다.
## - house: 원하는 곳(다른 건물과 겹치지 않는 풀밭)에 민가를 짓는다. 목재 20, 1채당 시설 일꾼 자리 +2(SquadCapacity).
##   R로 90° 회전, 지을 때마다 집 모양(HOUSE_VARIANTS)이 바뀐다.
## - town_wall: 둘레 성벽과 같은 요새 성벽 구간을 짓는다. R로 45° 회전.
## - road_dirt / road_stone: 두 번 클릭해 흙길·돌길을 깐다(지면 그림, 길찾기 영향 없음).
## - move: 핵심 건물·민가·시설·생산 건물·성벽 구간·플레이어 성벽을 집어 옮긴다. 영주 저택과 성벽 탑·문은 못 옮긴다
##   (저택 마당·연못·담장과 문루가 땅 그림에 박혀 있어 옮기면 빈자리가 남는다).
##   클릭으로 집고, 다시 클릭으로 내려놓는다. R 90° 회전, 우클릭/Esc 취소(원위치).
## 마을 배치 스크립트(TownFill3D/TownWall3D/GroundTiles3D)의 공개 함수만 쓴다.

## 2026-11-17: town_wall = 목책(목재), stone_wall = 돌 성벽(건축 길드 Lv.3 + 채석장 광부, 석재 40).
const Rupture := preload("res://scripts/gravity/rupture.gd")
const Orb := preload("res://scripts/gravity/orb.gd")
const MODES := ["house", "town_wall", "stone_wall", "watchtower", "torch", "ballista", "gravity_orb", "rupture_orb", "mage_tower", "road_dirt", "road_stone", "move"]
const LABELS := {"house": "민가", "town_wall": "목책", "stone_wall": "돌 성벽", "watchtower": "감시탑", "torch": "횃불대", "gravity_orb": "중력 수정구", "rupture_orb": "파열 수정구", "ballista": "바리스타", "mage_tower": "마력탑", "road_dirt": "흙길", "road_stone": "돌길", "move": "건물 옮기기"}
## 비용(프로토타입). 돌길은 4u마다 석재 1.
const COSTS := {"house": {"wood": 20}, "town_wall": {"wood": 10}, "stone_wall": {"stone": 40, "wood": 10}, "watchtower": {"wood": 30, "stone": 10}, "torch": {"wood": 5}, "rupture_orb": {"wood": 20, "stone": 30, "arcane_dust": 2}, "gravity_orb": {"wood": 15, "stone": 25, "arcane_dust": 2}, "ballista": {"wood": 30, "stone": 20}, "mage_tower": {"wood": 20, "stone": 40}, "road_dirt": {}, "road_stone": {"stone": 1}}
const STONE_ROAD_STEP := 4.0
const MAX_ROAD_LENGTH := 80.0
const HOUSE_VARIANTS := ["house", "stonehouse", "shack", "house", "longhouse"]
## 2026-11-17: 플레이어가 짓는 성벽은 목책(체력 200). 성벽 창에서 돌 성벽(400)으로 업그레이드한다.
const WALL_STYLE := "palisade"
const WALL_LENGTH := 12.0
const MOVE_SNAP := 0.5
## 옮길 때 겹침 판정에서 충돌 상자 가로·세로를 이만큼 줄인다(성벽 이음매·모퉁이 탑과 맞닿는 정도는 허용).
const MOVE_SHRINK := 1.0
## 2026-11-21 성벽 자석: 끝이 다른 성벽 끝에서 이 거리 안이면 끝끼리 딱 붙이고, 방향 차이가 SNAP_ANGLE 안이면 같은 줄로 맞춘다.
const WALL_SNAP := 4.0
const WALL_SNAP_ANGLE := deg_to_rad(30.0)
## 붙었을 때 미리보기 색(밝은 하늘색)
const SNAPPED := Color(0.45, 0.92, 1.0)
const PICK_MASK := CollisionLayers3D.BUILDING | CollisionLayers3D.WALL
## 2026-11-21 미리보기(청사진): 파란 줄무늬 모델 + 발자국 바닥 격자(파랑=가능 / 빨강=불가).
## 반투명은 지형 패스에 가려 안 보이므로 셰이더가 줄무늬·격자 밖 픽셀을 discard한다.
const VALID := Color(0.32, 0.62, 1.0)
const INVALID := Color(1.0, 0.3, 0.26)
const BLUEPRINT := preload("res://shaders/build_blueprint.gdshader")

signal feedback(text: String)
signal mode_changed(mode: String)

var mode := ""
var _mouse := Vector2.ZERO
var _rotation := 0.0
var _ghost: Node3D
var _ghost_mat: ShaderMaterial
var _model_mat: ShaderMaterial
var _ghost_frame: MeshInstance3D
var _ghost_size := Vector3.ZERO
var _ghost_model: Node3D
var _ghost_model_key := ""
var _road_start := Vector3.INF
var _lifted: Node3D = null
var _lift_origin := Transform3D.IDENTITY
var _lift_offset := Vector3.ZERO
var _valid := false
var _wall_snapped := false
var _wall_xf := Transform3D.IDENTITY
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
	_ghost_mat = ShaderMaterial.new()
	_ghost_mat.shader = BLUEPRINT
	_ghost_mat.set_shader_parameter("grid", true)
	_model_mat = ShaderMaterial.new()
	_model_mat.shader = BLUEPRINT
	_ghost = Node3D.new()
	_ghost.name = "BuildPreview"
	_ghost_frame = MeshInstance3D.new()
	_ghost_frame.name = "Grid"
	_ghost_frame.mesh = PlaneMesh.new()
	_ghost_frame.material_override = _ghost_mat
	_ghost_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.add_child(_ghost_frame)
	_ghost_size = Vector3.ZERO
	_ghost_model = null
	_ghost_model_key = ""
	_ghost.visible = false
	_world().add_child(_ghost)
	feedback.emit("%s · 좌클릭 %s · 우클릭/Esc 취소%s" % [LABELS[mode], "집기/놓기" if mode == "move" else "짓기", " · R 회전" if mode in ["town_wall", "stone_wall", "house", "watchtower", "mage_tower", "move"] else ""])
	mode_changed.emit(mode)
	_set_camera_build_view(true)
	if mode == "gravity_orb":
		Orb.preview(_ghost)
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
		_set_camera_build_view(false)


## 2026-11-24 사용자: "건물 모드 들어가면 전장이랑 뷰 똑같이 만들어" → 짓는 동안은 밤 전장 시점.
func _set_camera_build_view(on: bool) -> void:
	var cam := get_tree().get_first_node_in_group("camera_controller_3d") if is_inside_tree() else null
	if cam != null and cam.has_method("set_build_view"):
		cam.set_build_view(on)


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
		elif mode in ["house", "watchtower", "mage_tower"]:
			_rotation = fposmod(_rotation + PI / 2.0, TAU)
		elif mode == "move" and _lifted != null:
			_lifted.rotate_y(PI / 2.0)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return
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
	if mode in ["gravity_orb", "rupture_orb"]:
		# Pick the deck the cursor is on, not the terrain behind the wall.
		var camera: Camera3D = cam.get_camera()
		var origin := camera.project_ray_origin(screen)
		var ray := camera.project_ray_normal(screen)
		var height := float(TownWall3D.STYLES[WallRampart3D.STYLE].wall_h) * FortressLayout3D.BUILDING_SCALE
		if ray.y < -0.001:
			return origin + ray * ((height - origin.y) / ray.y)
	return cam.ground_point_from_screen(screen)


# ── 미리보기 ─────────────────────────────────────────────────

## 마우스 지면 위치에 따라 고스트·들고 있는 건물을 갱신한다(테스트에서도 직접 부른다).
func update_preview(point: Vector3) -> void:
	if not point.is_finite() or _ghost == null:
		return
	_wall_snapped = false
	match mode:
		"house":
			var foot: Vector2 = TownFill3D.house_footprint(house_kind())
			var size := Vector3(foot.x, 2.4, foot.y)
			var xf := Transform3D(Basis(Vector3.UP, _rotation), _snap(point) + Vector3(0, size.y / 2.0, 0))
			_valid = _affordable(COSTS["house"]) and _area_free(xf, size - Vector3(0.4, 0, 0.4), []) 				and WorldCoords3D.world_bounds_aabb().has_point(Vector3(point.x, WorldCoords3D.GROUND_Y, point.z))
			_show_ghost(xf, size)
		"watchtower", "mage_tower":
			var foot: Vector2 = TownFill3D.house_footprint(mode)
			var size := Vector3(foot.x, 6.0, foot.y)
			var xf := Transform3D(Basis(Vector3.UP, _rotation), _snap(point) + Vector3(0, size.y / 2.0, 0))
			_valid = _affordable(COSTS[mode]) and _area_free(xf, size - Vector3(0.4, 0, 0.4), []) 				and WorldCoords3D.world_bounds_aabb().has_point(Vector3(point.x, WorldCoords3D.GROUND_Y, point.z))
			_show_ghost(xf, size)
		"torch":
			var size := Vector3(1.4, 3.6, 1.4)
			var xf := Transform3D(Basis.IDENTITY, _snap(point) + Vector3(0, size.y / 2.0, 0))
			_valid = _affordable(COSTS["torch"]) and _area_free(xf, size - Vector3(0.2, 0, 0.2), []) 				and WorldCoords3D.world_bounds_aabb().has_point(Vector3(point.x, WorldCoords3D.GROUND_Y, point.z))
			_show_ghost(xf, size)
			_show_light_ring(xf.origin)
		"ballista", "gravity_orb", "rupture_orb":
			var size := Vector3(4, 7, 4) if mode != "ballista" else Vector3(2.8, 1.8, 2.8)
			var seg := ballista_segment_at(point)
			if seg != null:
				var foot := seg.global_transform * Ballista3D.mount_offset(seg)
				_valid = _affordable(COSTS[mode]) and Ballista3D.can_mount(seg) and EngineerWorks3D.build_block(get_tree(), mode) == ""
				_show_ghost(Transform3D(seg.global_transform.basis, foot + Vector3(0, size.y / 2.0, 0)), size)
			else:
				_valid = false
				_show_ghost(Transform3D(Basis.IDENTITY, _snap(point) + Vector3(0, size.y / 2.0, 0)), size)
		"town_wall", "stone_wall":
			var st: Dictionary = TownWall3D.STYLES[_wall_style()]
			var size := Vector3(WALL_LENGTH, float(st["wall_h"]) * FortressLayout3D.BUILDING_SCALE, float(st["thick"]) * FortressLayout3D.BUILDING_SCALE)
			var snapped := wall_snap(_snap(point), _rotation, WALL_LENGTH)
			_wall_snapped = snapped[2]
			_wall_xf = Transform3D(Basis(Vector3.UP, snapped[1]), snapped[0])
			var xf := Transform3D(_wall_xf.basis, _wall_xf.origin + Vector3(0, size.y / 2.0, 0))
			# 끝끼리 맞닿는 이음매는 겹침으로 치지 않는다(길이만 살짝 줄여 잰다).
			var excl := _wall_join_excludes()
			excl.append_array(_end_joined_walls(_wall_xf, WALL_LENGTH))
			_valid = _affordable(COSTS[mode]) and _area_free(xf, size - Vector3(MOVE_SHRINK, 0, 0), excl) \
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
				_wall_snapped = false
				if _lifted.is_in_group("town_wall_segments_3d"):
					var snapped := wall_snap(Vector3(p.x, 0, p.z), _lifted.global_rotation.y, float(_lifted.get_meta("wall_length", WALL_LENGTH)), _lifted)
					_wall_snapped = snapped[2]
					_lifted.global_transform = Transform3D(Basis(Vector3.UP, snapped[1]), Vector3(snapped[0].x, _lift_origin.origin.y, snapped[0].z))
				var b := global_bounds(_lifted)
				# 2026-11-21: 비스듬한 성벽 구간(꺾인 곳)은 축 정렬 상자로 재면 이웃 구간·모퉁이 탑과 겹쳐 제자리에도 못 놓였다.
				# 실제 회전된 충돌 상자로 잰다.
				var shapes := lift_shapes(_lifted)
				var exclude := _bodies_of(_lifted)
				if _lifted.is_in_group("town_wall_segments_3d"):
					exclude.append_array(_wall_join_excludes())
					exclude.append_array(_end_joined_walls(_lifted.global_transform, float(_lifted.get_meta("wall_length", WALL_LENGTH)), _lifted))
				_valid = WorldCoords3D.world_bounds_aabb().grow(1.0).encloses(AABB(Vector3(b.position.x, WorldCoords3D.GROUND_Y, b.position.z), Vector3(b.size.x, 0, b.size.z)))
				for sh in shapes:
					if _valid and not _area_free(sh[0], sh[1] - Vector3(MOVE_SHRINK, 0, MOVE_SHRINK), exclude):
						_valid = false
				if shapes.is_empty():
					_valid = _valid and _area_free(Transform3D(Basis.IDENTITY, b.get_center()), b.size - Vector3(0.6, 0, 0.6), exclude)
				if shapes.size() == 1:
					_show_ghost(shapes[0][0], shapes[0][1] + Vector3(0.4, 0.4, 0.4))
				else:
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
	if not size.is_equal_approx(_ghost_size):
		_build_frame(size)
	_ghost.global_transform = xf
	var tint := (SNAPPED if _wall_snapped else VALID) if _valid else INVALID
	_ghost_mat.set_shader_parameter("tint", tint)
	_model_mat.set_shader_parameter("tint", tint)
	_sync_model(xf, size)
	_ghost.visible = true


## 발자국 바닥 격자: 건물이 땅에 닿을 자리를 파란 격자·사선·굵은 테두리로 칠한다.
func _build_frame(size: Vector3) -> void:
	_ghost_size = size
	(_ghost_frame.mesh as PlaneMesh).size = Vector2(size.x, size.z)
	_ghost_frame.position = Vector3(0, -size.y / 2.0 + 0.08, 0)
	_ghost_mat.set_shader_parameter("half_size", Vector2(size.x, size.z) / 2.0)


## 지을 건물의 실제 모델을 미리보기 자리에 세운다(충돌체 없음). 길·옮기기는 모델 없이 테두리만.
func _sync_model(xf: Transform3D, size: Vector3) -> void:
	var key := ""
	var path := ""
	var scale := Vector3.ONE
	match mode:
		"house":
			key = house_kind()
		"watchtower", "mage_tower":
			key = mode
			path = String(TownFill3D.TOWERS[key][0])
			scale = Vector3.ONE * WatchTower3D.MODEL_SCALE
		"torch":
			key = "torch"
			path = TorchPost3D.MODEL.resource_path
			scale = Vector3.ONE * TorchPost3D.MODEL_SCALE
		"gravity_orb", "rupture_orb":
			key = mode
		"ballista":
			key = "ballista"
			path = Ballista3D.MODEL.resource_path
			scale = Vector3.ONE * Ballista3D.MODEL_SCALE
		"town_wall", "stone_wall":
			key = _wall_style()
	if key != _ghost_model_key:
		_ghost_model_key = key
		if _ghost_model != null and is_instance_valid(_ghost_model):
			_ghost_model.queue_free()
		_ghost_model = null
		if key in ["gravity_orb", "rupture_orb"]:
			_ghost_model = Orb.Instrument.new()
			_ghost_model.compose()
			_ghost_model.material.set_shader_parameter("rupture", key == "rupture_orb")
		elif key == "palisade":
			_ghost_model = TownWall3D.palisade_visual(WALL_LENGTH, FortressLayout3D.BUILDING_SCALE)
			scale = _ghost_model.scale
		elif key == SiegeTarget3D.STONE_STYLE:
			_ghost_model = TownWall3D.stone_visual(WALL_LENGTH)
			scale = _ghost_model.scale
		elif mode == "house":
			_ghost_model = Node3D.new()
			var look := TownFill3D.next_look(get_tree(), key)
			CityArt3D.home(_ghost_model, look[0], Vector2(look[1], look[2]), look[3])
		elif path != "" and ResourceLoader.exists(path):
			_ghost_model = (load(path) as PackedScene).instantiate() as Node3D
		if _ghost_model != null:
			_ghost_model.name = "Model"
			_ghost_model.scale = scale
			_ghost.add_child(_ghost_model)
			for mi in [_ghost_model] + _ghost_model.find_children("*", "MeshInstance3D", true, false):
				if not mi is MeshInstance3D:
					continue
				(mi as MeshInstance3D).material_override = _model_mat
				(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _ghost_model != null:
		# 뿌리(_ghost)는 상자 가운데 높이에 있으므로 모델은 바닥으로 내린다.
		_ghost_model.position = Vector3(0, -size.y / 2.0, 0)
		_ghost_model.visible = true


## 테스트·HUD용: 미리보기가 떠 있는지, 가능한 자리인지.
func preview_state() -> Dictionary:
	if _ghost == null or not is_instance_valid(_ghost):
		return {"visible": false}
	return {"visible": _ghost.visible, "valid": _valid, "position": _ghost.global_position, "size": _ghost_size,
		"model": _ghost_model != null and _ghost_model.visible, "grid": _ghost_frame.visible, "snapped": _wall_snapped,
		"tint": _ghost_mat.get_shader_parameter("tint")}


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
		"watchtower", "mage_tower":
			return _build_tower(point)
		"torch":
			return _build_torch(point)
		"gravity_orb", "rupture_orb", "ballista":
			return _build_mount(point)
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
	feedback.emit("민가 완성 · 일꾼 자리 %d명" % SquadCapacity.spare_housing(get_tree()))
	return house != null


func _build_tower(point: Vector3) -> bool:
	var kind := mode
	if not _valid:
		feedback.emit("%s을 놓을 수 없는 자리입니다" % LABELS[kind] if _affordable(COSTS[kind]) else "%s이 필요합니다" % cost_text(COSTS[kind]))
		return false
	var fill := _find_town_fill()
	if fill == null:
		return false
	_pay(COSTS[kind])
	var tower: Node3D = fill.build_tower_at(_snap(point), _rotation, kind)
	feedback.emit("마력탑 완성 · 클릭해서 마법사를 올리세요" if kind == "mage_tower" else "감시탑 완성 · 클릭해서 병사를 올리세요")
	return tower != null


## 횃불대(2026-11-23): 밤에 둘레를 밝혀 아군 궁수·마법사가 어둠 속 적을 제 사거리로 쏘게 한다.
func _build_torch(point: Vector3) -> bool:
	if not _valid:
		feedback.emit("횃불대를 놓을 수 없는 자리입니다" if _affordable(COSTS["torch"]) else "%s이 필요합니다" % cost_text(COSTS["torch"]))
		return false
	_pay(COSTS["torch"])
	var torch := TorchPost3D.new()
	_world().add_child(torch)
	torch.global_position = _snap(point)
	NavigationPolicy3D.request_rebuild_debounced(get_tree())
	feedback.emit("횃불대를 세웠습니다 · 밤에 둘레 %d칸을 밝힙니다" % int(TorchPost3D.LIGHT_RADIUS))
	return true


## 바리스타(2026-11-29): 돌 성벽 구간 위(통로 바깥 줄)에 한 대씩. 밤에 사수 없이 꿰뚫는 큰 화살을 쏜다.
func _build_mount(point: Vector3) -> bool:
	var seg := ballista_segment_at(point)
	if not _is_day():
		return false
	if not _valid or seg == null:
		if not _affordable(COSTS[mode]):
			feedback.emit("%s이 필요합니다" % cost_text(COSTS[mode]))
		elif seg == null:
			feedback.emit("돌 성벽 위에만 놓을 수 있습니다")
		else:
			feedback.emit("이 성벽 구간에는 이미 거치물이 있거나 무너졌습니다")
		return false
	_pay(COSTS[mode])
	if mode == "gravity_orb":
		seg.add_child(Orb.new())
		feedback.emit("중력 수정구 설치 · 클릭해 마법사 배치 · 정문 밖 36m, 반경 6m")
		return true
	if mode == "rupture_orb":
		seg.add_child(Rupture.new())
		feedback.emit("파열 수정구 설치 · 클릭해 전담 마법사와 표적을 정하고 충전하세요")
		return true
	Ballista3D.mount(seg)
	feedback.emit("바리스타를 세웠습니다 · 밤에 사거리 %d칸 안의 적을 꿰뚫어 쏩니다" % int(Ballista3D.RANGE))
	return true


## 지면 위치 아래의 돌 성벽 구간(구간 발자국 안). 없으면 null.
func ballista_segment_at(point: Vector3) -> Node3D:
	if not point.is_finite():
		return null
	var st: Dictionary = TownWall3D.STYLES[WallRampart3D.STYLE]
	for n in get_tree().get_nodes_in_group("town_wall_segments_3d"):
		var seg := n as Node3D
		if seg == null or not seg.is_inside_tree() or str(seg.get_meta("wall_style", "")) != WallRampart3D.STYLE:
			continue
		var s := float(seg.get_meta("wall_scale", FortressLayout3D.BUILDING_SCALE))
		var local := seg.global_transform.affine_inverse() * Vector3(point.x, seg.global_position.y, point.z)
		if absf(local.x) <= float(seg.get_meta("wall_length", WALL_LENGTH)) / 2.0 and absf(local.z) <= float(st["thick"]) * s / 2.0:
			return seg
	return null


## 횃불대 미리보기: 밤에 밝힐 범위를 바닥에 고리로 보여 준다.
var _ring: MeshInstance3D


func _show_light_ring(center: Vector3) -> void:
	if _ghost == null:
		return
	if _ring == null or not is_instance_valid(_ring) or _ring.get_parent() != _ghost:
		_ring = MeshInstance3D.new()
		_ring.name = "LightRing"
		var torus := TorusMesh.new()
		torus.inner_radius = TorchPost3D.LIGHT_RADIUS - 0.25
		torus.outer_radius = TorchPost3D.LIGHT_RADIUS + 0.25
		torus.rings = 48
		torus.ring_segments = 4
		_ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.78, 0.4)
		_ring.material_override = mat
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.scale = Vector3(1.0, 0.1, 1.0)
		_ghost.add_child(_ring)
	_ring.global_position = Vector3(center.x, WorldCoords3D.GROUND_Y + 0.15, center.z)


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
	piece.global_transform = _wall_xf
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
		if node is Gate3D or (node is CoreBuilding3D and node.core_type == "keep"):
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


## 성벽 자석: 성벽 구간(가운데 center, 방향 yaw, 길이 length)의 끝이 다른 성벽 끝 근처면 끝끼리 붙인 자리를 돌려준다.
## 방향이 비슷하면(WALL_SNAP_ANGLE) 이웃과 같은 줄로 맞춘다. 반환 [가운데(지면), yaw, 붙었는지].
func wall_snap(center: Vector3, yaw: float, length: float, ignore: Node = null) -> Array:
	var dir := Vector3(cos(yaw), 0, -sin(yaw))
	var best_d := WALL_SNAP
	var best := [Vector3(center.x, WorldCoords3D.GROUND_Y, center.z), yaw, false]
	# 1) 빈틈 맞추기: 길이가 맞는 두 성벽 끝 사이(꺾인 곳 포함)면 양 끝을 모두 붙인다.
	var ends := []
	for seg in get_tree().get_nodes_in_group("town_wall_segments_3d"):
		var n := seg as Node3D
		if n == null or n == ignore or not n.is_inside_tree() or SiegeTarget3D.is_destroyed(n):
			continue
		var sx := n.global_transform
		var sd := Vector3(sx.basis.x.x, 0, sx.basis.x.z).normalized() * float(n.get_meta("wall_length", WALL_LENGTH)) / 2.0
		for e in [sx.origin + sd, sx.origin - sd]:
			if Vector2(e.x - center.x, e.z - center.z).length() < length / 2.0 + WALL_SNAP:
				ends.append([Vector3(e.x, 0, e.z), n])
	var gap_d := WALL_SNAP
	for i in ends.size():
		for j in range(i + 1, ends.size()):
			if ends[i][1] == ends[j][1]:
				continue
			var a: Vector3 = ends[i][0]
			var b: Vector3 = ends[j][0]
			if absf(a.distance_to(b) - length) > 0.8:
				continue
			var mid := (a + b) / 2.0
			var d := Vector2(mid.x - center.x, mid.z - center.z).length()
			if d < gap_d:
				gap_d = d
				var v := b - a
				var y := atan2(-v.z, v.x)
				# 지금 방향과 가까운 쪽(180° 뒤집힘 방지)
				if absf(wrapf(y - yaw, -PI, PI)) > PI / 2.0:
					y = wrapf(y + PI, -PI, PI)
				best = [Vector3(mid.x, WorldCoords3D.GROUND_Y, mid.z), y, true]
	if best[2]:
		return best
	# 2) 한쪽 끝 붙이기
	for seg in get_tree().get_nodes_in_group("town_wall_segments_3d"):
		var n := seg as Node3D
		if n == null or n == ignore or not n.is_inside_tree() or SiegeTarget3D.is_destroyed(n):
			continue
		var sxf := n.global_transform
		var sdir := Vector3(sxf.basis.x.x, 0, sxf.basis.x.z).normalized()
		var half := float(n.get_meta("wall_length", WALL_LENGTH)) / 2.0
		var turn := wrapf(atan2(-sdir.z, sdir.x) - yaw, -PI / 2.0, PI / 2.0)
		var yaw2 := yaw + turn if absf(turn) < WALL_SNAP_ANGLE else yaw
		var dir2 := Vector3(cos(yaw2), 0, -sin(yaw2))
		for end in [sxf.origin + sdir * half, sxf.origin - sdir * half]:
			for sign in [1.0, -1.0]:
				var own: Vector3 = center + dir * sign * length / 2.0
				var d := Vector2(own.x - end.x, own.z - end.z).length()
				if d < best_d:
					best_d = d
					var c: Vector3 = end - dir2 * sign * length / 2.0
					best = [Vector3(c.x, WorldCoords3D.GROUND_Y, c.z), yaw2, true]
	return best


## 옮기는 건물의 충돌 상자들([전역 변환(크기 제외), 크기]). 회전을 그대로 둔다.
static func lift_shapes(node: Node3D) -> Array:
	var out := []
	for child in node.find_children("*", "CollisionShape3D", true, false):
		var cs := child as CollisionShape3D
		if cs.disabled or cs.shape == null or not cs.shape is BoxShape3D:
			continue
		var xf := cs.global_transform
		out.append([Transform3D(xf.basis.orthonormalized(), xf.origin), (cs.shape as BoxShape3D).size * xf.basis.get_scale()])
	return out


## 성벽 구간은 둘레 모퉁이 탑(TownWallBody)에 끝이 파묻히고 남쪽 성벽은 바위(CityRocks) 위에 서므로, 성벽을 놓고 옮길 때는 둘과의 겹침을 허용한다.
func _wall_join_excludes() -> Array[RID]:
	var rids: Array[RID] = []
	for body in _world().find_children("TownWallBody", "CollisionObject3D", true, false) + _world().find_children("CityRocks", "CollisionObject3D", true, false):
		rids.append((body as CollisionObject3D).get_rid())
	return rids


## 2026-11-29 사용자: 목책 끝에 꺾어(90°) 붙이면 안 지어진다. 끝끼리 맞닿은 구간은 모서리에서 두께만큼
## 서로 파묻히므로, 이 구간 끝(xf 길이 방향 ±length/2)에 끝이 닿아 있는 성벽 구간은 겹침 검사에서 뺀다.
func _end_joined_walls(xf: Transform3D, length: float, ignore: Node = null) -> Array[RID]:
	var rids: Array[RID] = []
	var d := Vector3(xf.basis.x.x, 0, xf.basis.x.z).normalized() * length / 2.0
	var mine := [xf.origin + d, xf.origin - d]
	for seg in get_tree().get_nodes_in_group("town_wall_segments_3d"):
		var n := seg as Node3D
		if n == null or n == ignore or not n.is_inside_tree():
			continue
		var sd := Vector3(n.global_transform.basis.x.x, 0, n.global_transform.basis.x.z).normalized() * float(n.get_meta("wall_length", WALL_LENGTH)) / 2.0
		for e in [n.global_position + sd, n.global_position - sd]:
			# 닿은 끝에서 같은 쪽으로 뻗으면 이어 붙인 것이 아니라 포갠 것이다(같은 자리를 두 번 눌러 또 짓던 것).
			if mine.any(func(m): return Vector2(m.x - e.x, m.z - e.z).length() < 0.6 and (xf.origin - m).normalized().dot((n.global_position - e).normalized()) < 0.9):
				rids.append_array(_bodies_of(n))
				break
	return rids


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
