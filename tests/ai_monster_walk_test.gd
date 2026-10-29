extends SceneTree

## AI 몬스터 외형 + 걷기 동작 연결 회귀 테스트.
##   1. model_id가 있는 EnemyActor3D는 AI 몬스터 모델을 붙이고 "walk" AnimationPlayer를 잡는다(루프).
##   2. 이동 속도 > 0이면 걷기를 재생하고 속도에 비례해 재생 속도를 바꾸며, 멈추면 일시정지한다.
##   3. model_id가 없으면 기존 raider 모델(걷기 없음)로 남는다.
##   4. Spawner가 일반 등급 외형 풀에서 고른 id는 전부 실제 파일이 있다.

var _failed := false
var _f := 0


func _check(cond: bool, msg: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + msg)
	if not cond:
		_failed = true


func _process(_d: float) -> bool:
	_f += 1
	if _f == 1:
		_run()
		quit(1 if _failed else 0)
		return true
	return false


func _run() -> void:
	for id in ActorModel3D.AI_COMMON:
		_check(ResourceLoader.exists(ActorModel3D.ai_monster_path(id)), "AI monster asset exists: " + id)
		_check(ActorModel3D.AI_HEIGHT.has(id), "AI monster height known: " + id)

	var scene := load("res://scenes/enemy_3d.tscn") as PackedScene
	var e := scene.instantiate() as EnemyActor3D
	e.model_id = "ghoul"
	root.add_child(e)
	var player: AnimationPlayer = e._walk_player
	_check(player != null, "ghoul enemy has walk AnimationPlayer")
	_check(e._visual.get_node_or_null(ActorModel3D.PIVOT_NAME) != null, "ghoul model attached under pivot")
	_check(not e._body_mesh.visible, "capsule placeholder hidden")
	if player != null:
		_check(player.get_animation(ActorModel3D.WALK_ANIM).loop_mode == Animation.LOOP_LINEAR, "walk loops")
		ActorModel3D.update_walk(player, 0.0, 1.8)
		_check(not player.is_playing(), "standing still: walk not playing")
		ActorModel3D.update_walk(player, 1.35, 1.8)
		_check(player.is_playing() and player.current_animation == ActorModel3D.WALK_ANIM, "moving: walk plays")
		_check(is_equal_approx(player.speed_scale, 1.0), "speed 1.35 m/s at 1.8 m height -> speed_scale 1.0")
		ActorModel3D.update_walk(player, 100.0, 1.8)
		_check(is_equal_approx(player.speed_scale, 3.0), "speed_scale clamped to 3.0")
		ActorModel3D.update_walk(player, 0.0, 1.8)
		_check(not player.is_playing(), "stopping pauses walk")
	e.free()

	var r := scene.instantiate() as EnemyActor3D
	root.add_child(r)
	_check(r._walk_player == null, "no model_id: no walk player")
	_check(r._visual.get_node_or_null(ActorModel3D.PIVOT_NAME) != null, "no model_id: raider model still attached")
	r.free()

	var bad := scene.instantiate() as EnemyActor3D
	bad.model_id = "does_not_exist"
	root.add_child(bad)
	_check(bad._walk_player == null and bad._visual.get_node_or_null(ActorModel3D.PIVOT_NAME) != null,
		"unknown model_id falls back to raider")
	bad.free()
