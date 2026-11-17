extends SceneTree

## AI 용병 3명(애니풍, 도트풍 질감)을 서쪽 들판에서 걷게 하고, 뒤에 같은 3명·기존 용병·구울을 세워 크기를 비교한다.
## 무비 메이커(--write-movie)로 프레임을 저장해 움직이는 이미지로 묶는다. 검수용, 커밋하지 않음.
## 걷기 1주기 = 1초(24프레임). 큰 몬스터는 동작을 느리게 재생하고, 이동 속도는 키와 재생 속도에 맞춘다.

const DIR := "res://assets/production/ai_mercs/rigged_px/"
const ORIGIN := Vector3(-85, 0, 4)
const ROWS := [
	[2.0, ["militia_spearman", "hunter_archer", "herbalist"]],
]
const HEIGHT := {"militia_spearman": 1.75, "hunter_archer": 1.75, "herbalist": 1.7}
const SLOW := ["herbalist"]   # 치마: 보폭이 작다
const FRAMES := 150

var _main: Node
var _f := 0
var _walkers := []   # [노드, 속도 m/s]


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)


func _process(d: float) -> bool:
	_f += 1
	if _f == 1:
		root.get_node("GameTime").set_auto_advance(false)
		root.get_node("ThreatSystem").set_auto_grow(false)
		_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
		root.add_child(_main)
		current_scene = _main
	elif _f == 2:
		var world: Node3D = _main.get_node("World3D")
		for row in ROWS:
			var ids: Array = row[1]
			var x := -4.0
			for id in ids:
				var h: float = HEIGHT[id]
				x += maxf(h * 0.6, 1.4) / 2.0
				_spawn(world, id, ORIGIN + Vector3(x, 0, row[0]))
				x += maxf(h * 0.6, 1.4) / 2.0 + 1.6
		var sx := -4.0
		for id in ["militia_spearman", "hunter_archer", "herbalist"]:
			_still(world, DIR + id + ".glb", ORIGIN + Vector3(sx, 0, -2.5))
			sx += 1.8
		_still(world, ActorModel3D.MERC, ORIGIN + Vector3(sx, 0, -2.5))
		_still(world, "res://assets/production/ai_monsters/rigged_px/ghoul.glb", ORIGIN + Vector3(sx + 1.8, 0, -2.5))
		_main.get_node("CameraController3D").focus_area(ORIGIN + Vector3(0, 0, -1), Vector2(9, 5.5))
	else:
		for w in _walkers:
			(w[0] as Node3D).global_position.x += w[1] * d
	if _f >= FRAMES:
		quit(0)
		return true
	return false


func _spawn(world: Node3D, id: String, pos: Vector3) -> void:
	var e := (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate() as Node3D
	world.add_child(e)
	e.global_position = pos
	e.process_mode = Node.PROCESS_MODE_DISABLED
	var visual := e.get_node("Visual") as Node3D
	var old := visual.get_node_or_null(ActorModel3D.PIVOT_NAME)
	if old != null:
		old.free()
	var pivot := ActorModel3D.attach(visual, e.get_node("Visual/BodyVisual"), DIR + id + ".glb")
	visual.rotation.y = PI + PI / 2.0      # 정면을 +X(오른쪽, 이동 방향)로
	_nearest(pivot)
	var h: float = HEIGHT[id]
	var rate := clampf(1.8 / sqrt(h), 0.45, 1.5)
	var ap := pivot.find_children("*", "AnimationPlayer", true, false)
	if ap.size() > 0:
		var p := ap[0] as AnimationPlayer
		p.process_mode = Node.PROCESS_MODE_ALWAYS
		var anim := p.get_animation("walk")
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
		p.play("walk")
		p.speed_scale = rate
	else:
		print("NO_ANIM ", id)
	var speed := h * 0.75 * rate * (0.45 if id in SLOW else 1.0)
	_walkers.append([e, speed])


func _still(world: Node3D, path: String, pos: Vector3) -> void:
	var e := (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate() as Node3D
	world.add_child(e)
	e.global_position = pos
	e.process_mode = Node.PROCESS_MODE_DISABLED
	var visual := e.get_node("Visual") as Node3D
	var old := visual.get_node_or_null(ActorModel3D.PIVOT_NAME)
	if old != null:
		old.free()
	_nearest(ActorModel3D.attach(visual, e.get_node("Visual/BodyVisual"), path))


func _nearest(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var mat := mi.get_surface_override_material(s) as StandardMaterial3D
			if mat != null:
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for c in node.get_children():
		_nearest(c)
