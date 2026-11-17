extends SceneTree

## 뼈대·걷기 동작을 넣은 AI 몬스터 20종(도트풍 질감)을 서쪽 들판에서 오른쪽(동쪽 성문 쪽)으로 걷게 한다.
## 무비 메이커(--write-movie)로 프레임을 저장해 움직이는 이미지로 묶는다. 검수용, 커밋하지 않음.
## 걷기 1주기 = 1초(24프레임). 큰 몬스터는 동작을 느리게 재생하고, 이동 속도는 키와 재생 속도에 맞춘다.

const DIR := "res://assets/production/ai_monsters/rigged_px/"
const ORIGIN := Vector3(-85, 0, 4)
const ROWS := [
	[4.0, ["plague_rat", "bone_crawler", "flayed_hound", "rift_imp", "carrion_crow", "husk", "ghoul", "hollow_cultist", "rot_zombie", "blood_witch"]],
	[-2.0, ["bog_horror", "death_knight", "wraith", "fallen_captain", "lich_king", "flesh_abomination", "rift_ogre", "bone_golem"]],
	[-11.0, ["abyss_maw", "rift_sovereign"]],
]
const HEIGHT := {"ghoul": 1.8, "flayed_hound": 1.2, "rot_zombie": 1.85, "bone_crawler": 1.1, "plague_rat": 0.9, "rift_imp": 1.2,
	"hollow_cultist": 1.8, "carrion_crow": 1.5, "husk": 1.75, "bog_horror": 2.4, "death_knight": 2.4, "flesh_abomination": 3.6,
	"bone_golem": 5.0, "rift_ogre": 4.5, "wraith": 2.8, "blood_witch": 1.9, "rift_sovereign": 9.0, "lich_king": 3.5,
	"abyss_maw": 8.0, "fallen_captain": 3.2}
const SLOW := ["hollow_cultist", "wraith", "blood_witch", "lich_king", "abyss_maw"]   # 로브·출렁임: 보폭이 작다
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
			var x := -16.0
			for id in ids:
				var h: float = HEIGHT[id]
				x += maxf(h * 0.6, 1.4) / 2.0
				_spawn(world, id, ORIGIN + Vector3(x, 0, row[0]))
				x += maxf(h * 0.6, 1.4) / 2.0 + 0.6
		_main.get_node("CameraController3D").focus_area(ORIGIN + Vector3(0, 0, -3), Vector2(34, 22))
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


func _nearest(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var mat := mi.get_surface_override_material(s) as StandardMaterial3D
			if mat != null:
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for c in node.get_children():
		_nearest(c)
