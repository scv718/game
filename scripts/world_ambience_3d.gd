extends Node

const FRONTIER := preload("res://scripts/frontier_3d.gd")
const TREES := preload("res://scripts/pixel_tree_visual_3d.gd")
const CELL := 48.0
const ZONES := ["amb_forest", "amb_river", "amb_corruption", "amb_dungeon"]
var _players := {}
var _canopy := {}
var _world: Node
var _camera: Node3D
var _targets := {}
var _last := Vector2.INF
var _in_dungeon := false
var outside_db := 0.0


func setup(start: Callable) -> void:
	_camera = get_tree().get_first_node_in_group("camera_controller_3d") as Node3D
	_world = get_tree().get_first_node_in_group("natural_world_3d")
	for id in ZONES:
		var player: AudioStreamPlayer = start.call(id)
		if player != null:
			_players[id] = player
			player.stream_paused = true
	if _world == null:
		return
	# 벌목 가능한 나무는 개별 노드다. 렌더러가 없는 경우에도 이 위치는 월드에 남는다.
	for tree in get_tree().get_nodes_in_group("resource_nodes_3d"):
		if tree is WorldTree3D:
			_add_tree(tree.global_position)
	# 더미 렌더러의 MultiMesh 변환은 전부 원점이다. 이때 마을에 가짜 숲을 만들지 않는다.
	if DisplayServer.get_name() == "headless":
		return
	for node in _world.get_children():
		if not node is MultiMeshInstance3D:
			continue
		var batch: MultiMesh = node.multimesh
		if batch == null or not batch.mesh is QuadMesh:
			continue
		var mat := batch.mesh.material as ShaderMaterial
		if mat == null or mat.shader not in [TREES.WIND, TREES.WINTER]:
			continue
		var xf: Transform3D = node.global_transform
		for i in batch.instance_count:
			_add_tree(xf * batch.get_instance_transform(i).origin)


func _add_tree(pos: Vector3) -> void:
	var cell := Vector2i((Vector2(pos.x, pos.z) / CELL).floor())
	_canopy[cell] = mini(16, int(_canopy.get(cell, 0)) + 1)


func forest_at(p: Vector2) -> float:
	var q := p / CELL - Vector2(0.5, 0.5)
	var base := Vector2i(q.floor())
	var f := q - q.floor()
	var top := lerpf(_canopy.get(base, 0), _canopy.get(base + Vector2i.RIGHT, 0), f.x)
	var bottom := lerpf(_canopy.get(base + Vector2i.DOWN, 0), _canopy.get(base + Vector2i.ONE, 0), f.x)
	return smoothstep(0.8, 11.0, lerpf(top, bottom, f.y))


func _sample(p: Vector2, dungeon: bool) -> void:
	_last = p
	_in_dungeon = dungeon
	_targets = {"amb_dungeon": 1.0 if dungeon else 0.0}
	outside_db = 0.0
	if dungeon or not is_instance_valid(_world):
		return
	var forest := forest_at(p)
	var edge := absf(p.x - float(_world.river_x(p.y))) - float(_world.river_width(p.y)) * 0.5
	var river := 1.0 - smoothstep(0.0, 64.0, edge)
	var corruption := 1.0 if FRONTIER.is_corrupt(p) else 0.0
	_targets.amb_river = river
	_targets.amb_forest = forest * (1.0 - corruption)
	_targets.amb_corruption = corruption
	outside_db = -maxf(20.0 * corruption, 5.0 * maxf(forest, river))


func update_mix(delta: float, dungeon: bool) -> void:
	var pos := _camera.global_position if is_instance_valid(_camera) else Vector3.ZERO
	var p := Vector2(pos.x, pos.z)
	if _last.distance_squared_to(p) > 1.0 or dungeon != _in_dungeon:
		_sample(p, dungeon)
	var mix := 1.0 - exp(-delta * 2.6)
	for id in _players:
		var player: AudioStreamPlayer = _players[id]
		var goal := float(_targets.get(id, 0.0)) * db_to_linear(float(SoundBank.LOOPS[id].db))
		if goal <= 0.0 and player.volume_db <= -59.9:
			if not player.stream_paused:
				player.stream_paused = true
			continue
		if player.stream_paused:
			player.stream_paused = false
		player.volume_linear = maxf(0.001, lerpf(player.volume_linear, goal, mix))
