extends SceneTree

## 2026-11-25 사용자 "감시탑도 부서져야": 감시탑이 공성 대상이 되고, 파손 모델·사격 중단·수리가 맞물리는지.

var checks := 0
var failures := 0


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
	root.add_child(main)
	current_scene = main
	for i in 30:
		await process_frame
	var service: Node = get_first_node_in_group("save_game_3d")
	while service == null or not service.is_ready():
		await process_frame
		service = get_first_node_in_group("save_game_3d")

	var towers: Array = WatchTower3D.towers(self)
	_check(towers.size() >= 1, "a watchtower exists (%d)" % towers.size())
	var tower: WatchTower3D = towers[0]
	var holder: Node3D = tower.get_parent()
	_check(SiegeTarget3D.is_target(tower), "watchtower is a siege target")
	_check(SiegeTarget3D.candidates(self).has(tower), "watchtower is among siege candidates")
	_check(SiegeTarget3D.max_hp(tower) == SiegeTarget3D.TOWER_HP, "tower hp %d" % SiegeTarget3D.max_hp(tower))
	var b := SiegeTarget3D.bounds(tower)
	_check(b.size.x > 4.0 and b.size.z > 4.0 and b.has_point(Vector3(holder.global_position.x, b.get_center().y, holder.global_position.z)),
		"siege bounds cover the tower body (%s)" % str(b.size))
	var presentation := tower.get_node_or_null("DamagePresentation")
	_check(presentation != null, "tower has a damage presentation")
	var original: Node3D = presentation._original if presentation != null else null
	_check(original != null and original.visible, "standing tower model is shown at full hp")

	# 적이 탑 옆에 있으면 탑을 공성 대상으로 고른다.
	var enemy: Node3D = (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate()
	enemy.setup("tower_siege_enemy", "Raider", "west")
	get_first_node_in_group("world3d").add_child(enemy)
	enemy.set_physics_process(false)
	enemy.global_position = SiegeTarget3D.attack_point(tower, holder.global_position + Vector3(-12, 0, 0))
	if not is_instance_valid(enemy._core_target):
		enemy._core_target = get_first_node_in_group("core_buildings_3d")
	enemy.siege_enabled = true
	enemy._siege_scan_cd = 0.0
	var picked: Node3D = enemy._find_siege_target(0.1)
	_check(picked == tower, "an enemy beside the tower picks it (%s)" % (picked.name if picked != null else "null"))
	enemy.queue_free()

	# 손상 → 파손 모델, 무너지면 쏘지 않음.
	time.set_phase(time.Phase.NIGHT) if time.has_method("set_phase") else null
	SiegeTarget3D.damage(tower, 100)
	_check(presentation.damage_state == 70, "150/250 hp shows the 70%% model (%d)" % presentation.damage_state)
	_check(original != null and not original.visible, "standing model hidden once damaged")
	_check(tower.is_active(), "damaged tower still fires")
	var fell := SiegeTarget3D.damage(tower, 1000)
	_check(fell and SiegeTarget3D.is_destroyed(tower), "tower collapses at 0 hp")
	_check(presentation.damage_state == 0, "ruined model at 0 hp")
	_check(not tower.is_active(), "collapsed tower stops firing")
	_check(not tower._figures.visible, "garrison figure hidden on a ruined tower")
	_check(not SiegeTarget3D.candidates(self).has(tower) or not SiegeTarget3D.is_target(tower), "ruined tower is no longer targeted")

	# 낮에 수리하면 다시 선다.
	if time.has_method("set_phase"):
		time.set_phase(time.Phase.DAY)
	var res := root.get_node("VillageResources")
	for k in ["wood", "stone"]:
		res.add(k, 500) if res.has_method("add") else null
	var ok := SiegeTarget3D.repair(tower)
	_check(ok, "ruined tower can be repaired by day")
	_check(not SiegeTarget3D.is_destroyed(tower) and tower.is_active(), "repaired tower fires again")
	_check(tower._figures.visible, "garrison figure back after repair")

	print("WATCH_TOWER_SIEGE_RESULT=%s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(1 if failures > 0 else 0)
