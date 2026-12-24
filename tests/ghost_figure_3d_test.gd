extends SceneTree

## 망령 3D 모습(2026-12-23): 모델이 있는 용병·병사·던전 몬스터 망령은 모두 3D 몸과 보라 재질로 나오고,
## 산 사람의 재질은 물들지 않으며, 때리는 간격은 그대로다.

const BODY := preload("res://shaders/ghost_body_3d.gdshader")
const FLAT := ["field_alchemist", "beastkin_archer"]   # 전투용 3D 모델이 없다
const EXPECTED := 50

var checks := 0
var failures := 0
var game: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS " if ok else "FAIL ") + message)


func _raise(id: String, look: String, kind := "") -> Node3D:
	var record := DeathRecord.new("")
	record.source_uid = id
	record.display_name = id
	record.source_kind = DeathRecord.SourceKind.MERCENARY if kind == "" else DeathRecord.SourceKind.ENEMY
	record.class_or_type = kind
	var kept: DeathRecord = root.get_node("DeathLedger").record_death(record.to_snapshot())
	var ghost: Node3D = load("res://scenes/ghost_3d.tscn").instantiate()
	ghost.setup_ghost("g_" + id, id, "west", kept.record_id, id)
	ghost.merc_look = look
	ghost.max_hp = 1000
	ghost.attack_interval = 1.0
	game.add_child(ghost)
	return ghost


func _haunted(model: Node) -> bool:
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	return not meshes.is_empty() and meshes.all(func(m):
		for i in m.get_surface_override_material_count():
			var mat := m.get_active_material(i) as ShaderMaterial
			if mat == null or mat.shader != BODY or mat.next_pass == null:
				return false
		return true)


## 상대 앞에 세워 놓고 2초 남짓 싸우게 해 때린 횟수를 센다.
func _strikes(ghost: Node3D, foe: Node3D) -> int:
	var hits := [0]
	ghost.attack_performed.connect(func(_t): hits[0] += 1)
	ghost.global_position = foe.global_position + Vector3(2.5, 0, 0)
	ghost._target = foe
	ghost.state = EnemyActor3D.EnemyState.ATTACK
	for i in 132:
		await physics_frame
	return hits[0]


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	game = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	for i in 30:
		await process_frame
	var living: MercModel3D = null
	var holder := Node3D.new()
	game.add_child(holder)
	living = MercModel3D.attach(holder, null, "m3_knight")

	var spot := Vector3(-900, 0, 400)
	var fighters: Array = []
	for look: String in MercSprite3D.LOOKS + ["beastkin_archer", "militia_spear", "militia_archer"]:
		var ghost := _raise("d_" + look, look)
		ghost.global_position = spot + Vector3(0, 0, 40 * fighters.size())
		if look in FLAT:
			_check(ghost._sprite != null and ghost._merc == null, "%s: 모델이 없어 도트 망령으로 남는다" % look)
			ghost.queue_free()
			continue
		var body: Node3D = ghost._militia if look.begins_with("militia_") else ghost._merc
		_check(body != null and ghost._sprite == null and _haunted(body), "%s: 3D 몸과 무기가 모두 보라 재질이다" % look)
		fighters.append(ghost)
	_check(not _haunted(living), "산 용병의 재질은 그대로다")

	var stage: Script = load("res://scripts/dungeon_battle_stage.gd")
	for kind: String in stage.ENEMY_LOOKS:
		var ghost := _raise("dungeon:ne_ruins:x:" + kind, "", kind)
		_check(ghost._monster_model != null and ghost._monster_model._look == stage.ENEMY_LOOKS[kind] and _haunted(ghost._monster_model), "던전 %s 망령: %s" % [kind, stage.ENEMY_LOOKS[kind]])
		ghost.queue_free()
	var crypt := _raise("dungeon:ne_crypt:x:0", "", "warden")
	_check(crypt._monster_model._look == stage.CRYPT_WARDEN, "묘실 우두머리는 전투창과 같은 모습이다")
	crypt.queue_free()
	var paths := "".join(crypt.model_paths(root.get_node("DeathLedger").get_pending_records().filter(func(r): return r.class_or_type == "skeleton")))
	_check(paths.contains("statue_sentinel.glb") and not paths.contains("sun_colossus"), "돌아올 망령의 모델만 미리 읽는다")

	# 모두 동시에 싸운다. 첫 타는 바로, 그 뒤로 1초마다: 2.2초에 세 번.
	var counts: Array = []
	var foes: Array = []
	for ghost in fighters:
		var foe := StaticBody3D.new()
		foe.set_script(_dummy())
		foe.position = ghost.position
		game.add_child(foe)
		foes.append(foe)
		_tally(counts, ghost, foe)
	while counts.size() < fighters.size():
		await physics_frame
	var off := counts.filter(func(c): return c[1] != 3)
	_check(off.is_empty(), "모든 외형이 공격 간격대로 때린다 %s" % [off])

	var one: Node3D = fighters[0]
	one.take_damage(1)
	_check(is_equal_approx(one._body_mats[0].get_shader_parameter("flash"), 0.55), "맞으면 붉게 번쩍인다")
	for i in 30:
		await physics_frame
	_check(is_zero_approx(one._body_mats[0].get_shader_parameter("flash")), "번쩍임이 꺼진다")
	var label: Label3D = one.get_node("Visual/IdentityLabel")
	_check(label.visible and label.position.y > MercModel3D.HEIGHT, "이름표가 머리 위에 있다")
	one.take_damage(999999)
	_check(not one.alive and one.get_source_record().status == DeathRecord.Status.RESOLVED, "쓰러지면 기록이 끝난다")
	_check(checks == EXPECTED - 1, "검사 수 %d" % checks)
	print("RESULT ghost_figure_3d_test checks=%d failures=%d" % [checks, failures])
	quit(1 if failures > 0 else 0)


func _tally(counts: Array, ghost: Node3D, foe: Node3D) -> void:
	counts.append([ghost.merc_look, await _strikes(ghost, foe)])


func _dummy() -> GDScript:
	var s := GDScript.new()
	s.source_code = "extends StaticBody3D\nvar alive := true\nvar current_hp := 9999\nfunc take_damage(_a, _b = null, _c = null) -> void:\n\tpass\n"
	s.reload()
	return s
