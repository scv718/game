extends SceneTree

## 새 몬스터 8종 게임 캡처(2026-12-06): 밤에 풀밭(-60,45)에 용병 4명을 세우고 새 몬스터가 역할대로 걸어와 싸우는 모습을 0.1초마다 찍는다.

const OUT := "D:/game-art/mercs_ai/pixellab/monsters_20261206/ingame"
const MONSTERS := ["lizardman_spearman", "lizardman_javelin", "rotten_lizardman", "imp", "flame_imp", "rotten_imp", "dire_boar", "parasite_hound"]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	var mercs := root.get_node("MercenaryRoster")
	var roster3d: Node = get_first_node_in_group("mercenary_roster_3d")
	for m in mercs.get_mercenaries().duplicate():
		mercs.remove_mercenary(m)
	for m in roster3d.get_mercenaries().duplicate():
		roster3d.remove_mercenary(m)
	var looks := [["c0", "crossbow_ranger", MercenaryData.MercClass.ARCHER], ["c1", "m1_bastard", MercenaryData.MercClass.SWORDSMAN],
		["c2", "f1_tsundere", MercenaryData.MercClass.SWORDSMAN], ["c3", "rustcloak_swordsman", MercenaryData.MercClass.SWORDSMAN]]
	for s in looks:
		var m := MercenaryData.new(s[0], s[0], s[2])
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		MercSprite3D.assign_look(s[0], s[1])
		mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	for i in 10:
		await process_frame
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	var center := Vector3(-60, 0, 45)
	var n := 0
	for s in looks:
		var a: Node3D = roster3d.get_actor(s[0])
		if a != null:
			a.global_position = center + Vector3(0, 0, -3 + n * 2)
			a.current_hp = 99999
			n += 1
	var camera := main.get_node("CameraController3D")
	camera.focus_area(center + Vector3(5, 0, 0), Vector2(22, 13))
	var world := get_first_node_in_group("world3d")
	var mons: Array = OS.get_environment("MON").split(",") if OS.get_environment("MON") != "" else MONSTERS   # 2차: MON="a,b" TAG=round2
	var elite_set := OS.get_environment("ELITE").split(",")
	for i in mons.size():
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("cap_new_%d" % i, "Raider", "west")
		e.sprite_look = mons[i]
		var tier := "elite" if elite_set.has(mons[i]) else "common"
		e.set_meta("tier", tier)
		MonsterRoles3D.apply(e, MonsterRoles3D.role_for(mons[i], tier))
		world.add_child(e)
		e.global_position = center + Vector3(12 + (i % 2) * 2.5, 0, -6 + i * 1.7)
		e.current_hp = 99999
		e.state = EnemyActor3D.EnemyState.MOVE
	for k in 40:
		await create_timer(0.1).timeout
		camera.focus_area(center + Vector3(5, 0, 0), Vector2(22, 13))
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/fight%s_%02d.png" % [OUT, OS.get_environment("TAG"), k])
	print("CAPTURE_DONE")
	quit(0)
