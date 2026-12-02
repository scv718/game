extends SceneTree

## 방패병(shield_bulwark) 게임 캡처(2026-11-30): 서쪽에 방패병·검사를 두고 밤에 몬스터와 붙여 막기를 찍는다.

const OUT := "D:/game-art/mercs_ai/pixellab/shield_mercs_20261130/ingame"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])


func _run() -> void:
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
	# 숙소 정원이 차 있으면 추가가 안 되므로 기존 병사를 비운다.
	for m in mercs.get_mercenaries().duplicate():
		mercs.remove_mercenary(m)
	for m in roster3d.get_mercenaries().duplicate():
		roster3d.remove_mercenary(m)
	for s in [["cap_shield", "바르크", "shield_bulwark"], ["cap_sword", "칼렌", "iron_vanguard"]]:
		var m := MercenaryData.new(s[0], s[1], MercenaryData.MercClass.SWORDSMAN)
		m.set_defense_zone(MercenaryData.DefenseZone.WEST)
		MercSprite3D.assign_look(s[0], s[2])
		mercs.add_mercenary(m)
	main.get_node("MercenaryHireSync3D")._sync()
	for i in 10:
		await process_frame
	time.advance(time.get_phase_duration() + 0.1)   # 용병은 밤에만 월드에 나온다
	for i in 10:
		await process_frame
	for e in get_nodes_in_group("enemies_3d"):
		e.queue_free()
	var roster: Node = get_first_node_in_group("mercenary_roster_3d")
	var center := Vector3(-60, 0, 30)
	var camera := main.get_node("CameraController3D")
	var shield: Node3D = roster.get_actor("cap_shield")
	shield.global_position = center
	roster.get_actor("cap_sword").global_position = center + Vector3(3, 0, 1)
	camera.focus_area(center + Vector3(1, 0, 0), Vector2(10, 6))
	for i in 20:
		await physics_frame
	await _shot("night_idle")
	var world := get_first_node_in_group("world3d")
	for off in [Vector3(-3, 0, 0), Vector3(-3, 0, 2), Vector3(-4, 0, -2)]:
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("cap_gob_%d" % int(off.z), "Raider", "west")
		e.sprite_look = "goblin_warrior"
		world.add_child(e)
		e.global_position = center + off
		e.state = EnemyActor3D.EnemyState.MOVE
	camera.focus_area(center + Vector3(-1, 0, 0), Vector2(10, 6))
	shield.current_hp = 99999   # 캡처 중 쓰러지지 않게
	var sprite: AnimatedSprite3D = shield._sprite
	var shots := 0
	for i in 400:
		await physics_frame
		if not is_instance_valid(sprite):
			break
		if shots < 4 and String(sprite.animation).begins_with("block_") and sprite.frame == 1:
			await _shot("night_block_%d" % shots)
			print("BLOCK_SHOT ", sprite.animation)
			shots += 1
	await _shot("night_fight")
	print("CAPTURE_DONE blocks=", shots)
	quit(0)
