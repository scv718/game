extends SceneTree

var checks := 0
var failures := 0
var core_attacks := 0
var failed_events := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)

func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	var core: Node3D = main.get_node("World3D/Keep")
	core.max_hp = 16
	root.add_child(main)
	current_scene = main
	for i in 30:
		await process_frame
	_check(core.current_hp == 16 and core.is_defense_target(), "keep initializes configured durability")
	var bounds: AABB = core.get_defense_bounds()
	var point := Vector3(bounds.position.x - 2.5, 0, bounds.get_center().z)
	_check(core.get_defense_distance(point) <= EnemyActor3D.ATTACK_RANGE, "attack distance uses the actual building boundary")
	var spawner := main.get_node("FirstEncounterSpawner3D")
	time.advance(time.get_phase_duration() + .1)
	for i in 3:
		await process_frame
	for raider in spawner.get_enemies():
		_check(raider._core_target == core, "village raid explicitly receives its keep target")
	var enemy: Node3D = load("res://scenes/enemy_3d.tscn").instantiate()
	enemy.position = point
	main.get_node("World3D").add_child(enemy)
	enemy.set_route([], core.global_position)
	await create_timer(.15).timeout
	_check(core.current_hp == 16, "unconfigured encounter cannot damage village keep")
	enemy.set_core_target(core)
	enemy.attack_performed.connect(func(target):
		if target == core:
			core_attacks += 1)
	core.defense_failed.connect(func(_target): failed_events += 1)
	for i in 180:
		if not core.alive:
			break
		await physics_frame
	_check(core_attacks == 2, "two natural default-damage attacks destroy the configured test keep")
	_check(core.current_hp == 0 and not core.alive, "keep durability reaches zero without forced damage")
	_check(failed_events == 1, "defense failure emitted exactly once")
	_check(paused and time.get_time_scale() == 0, "keep collapse pauses actual combat")
	_check(core.get_node("DamagePresentation").damage_state == 0, "keep collapse shows Blender rubble")
	_check(core.get_node_or_null("CollisionShape3D") == null, "collapsed keep releases its body collider")
	var shape_count := 0
	for body in core.find_children("*", "StaticBody3D", true, false):
		for child in body.get_children():
			if child is CollisionShape3D:
				shape_count += 1
	_check(shape_count == 0, "collapsed keep releases mesh colliders too")
	var ui := get_first_node_in_group("command_hud_3d")
	ui._refresh()
	_check(ui.core_alert.visible and ui.restart_button != null and ui.restart_button.text == "새 게임", "HUD shows actual defense failure with a new game button")
	_check(ui._field.watch.gate_plate.is_visible_in_tree() and ui._field.watch.gate_plate.accessibility_name == "거점 0/16", "night defense status uses actual keep durability")
	_check(ui.event_items.any(func(entry): return entry.text.contains("거점 붕괴")), "failure is a critical combat event")
	core.take_damage(8)
	_check(failed_events == 1, "repeated damage cannot repeat failure")
	var death_count: int = root.get_node("DeathLedger").get_death_count()
	_check(death_count == 0, "a building does not create a biological ghost record")
	spawner.despawn_encounter()
	_check(spawner.spawn_encounter() == 0, "failed village does not silently start another raid")
	time.set_time_scale(1)
	paused = false
	print("KEEP_DEFENSE_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("KEEP_DEFENSE_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
