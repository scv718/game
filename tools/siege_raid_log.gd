extends SceneTree

## 자동 시간 밤 습격 한 번을 그대로 흘리고, 적이 무엇을 어떤 순서로 공격했는지 기록한다(렌더 없이도 실행 가능).

var log_lines: Array[String] = []
var hit_counts := {}


func _initialize() -> void:
	call_deferred("_run")


func _label(target: Node) -> String:
	if target is Gate3D:
		return "성문(%s)" % target.get_direction()
	if target.has_method("get_core_type"):
		return "핵심:%s" % target.get_core_type()
	if target.has_meta("service_type"):
		return "시설:%s" % target.get_meta("service_type")
	if target is Wall3D:
		return "성벽"
	if target.is_in_group("mercenaries_3d"):
		return "용병"
	return "%s:%s" % [target.get_class(), target.name]


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 20:
		await process_frame
	var core: Node3D = main.get_node("World3D/Keep")
	time.advance(time.get_phase_duration() + .1)
	time.set_auto_advance(true)
	var start := Time.get_ticks_msec()
	for enemy in get_nodes_in_group("enemies_3d"):
		enemy.attack_performed.connect(func(target):
			var key := _label(target)
			if not hit_counts.has(key):
				log_lines.append("%6.1fs 첫 공격 %s" % [time.get_phase_elapsed(), key])
			hit_counts[key] = hit_counts.get(key, 0) + 1)
	var frames := 0
	while core.alive and time.get_phase() == time.Phase.NIGHT and frames < 30000:
		await physics_frame
		frames += 1
		if frames % 900 == 0:
			var states := []
			for enemy in get_nodes_in_group("enemies_3d"):
				states.append("%s@(%.0f,%.0f) wp=%d" % [EnemyActor3D.EnemyState.keys()[enemy.state], enemy.global_position.x, enemy.global_position.z, enemy._waypoints.size()])
			log_lines.append("%6.1fs 상태 %s" % [time.get_phase_elapsed(), states])
	print("SIEGE_LOG frames=%d keep=%d/%d night=%s" % [frames, core.current_hp, core.max_hp, time.get_phase() == time.Phase.NIGHT])
	for line in log_lines:
		print("SIEGE_LOG " + line)
	for key in hit_counts:
		print("SIEGE_LOG 합계 %s %d" % [key, hit_counts[key]])
	var down := []
	for group in SiegeTarget3D.GROUPS:
		for node in get_nodes_in_group(group):
			if SiegeTarget3D.is_destroyed(node) and not down.has(_label(node)):
				down.append(_label(node))
	print("SIEGE_LOG 무너진 건물 %s" % [down])
	quit(0)
