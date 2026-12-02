extends SceneTree

## 2026-11-23 사용자: "야간전에는 횃불이 있게" (1+2+3 전부).
## 1) 밤에 불빛 밖의 적은 어둠 속: 발밑 표시가 꺼지고 아군 궁수 사거리가 60%로 준다.
## 2) 낮에 횃불대를 지으면 밤에 둘레 10칸을 밝힌다. 꺼지면 어둡고, 낮에 다시 세운다.
## 3) 암살자는 밤에 근처의 타는 횃불대를 먼저 꺼뜨린다.

var checks := 0
var failures := 0
var world: Node
var time: Node


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _night(on: bool) -> void:
	time._phase = time.Phase.NIGHT if on else time.Phase.DAY
	time._elapsed = time.get_phase_duration() * 0.5 if on else 0.0


func _enemy(id: String, pos: Vector3, role := -1) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup(id, id, "west")
	e.records_death = false
	if role >= 0:
		MonsterRoles3D.apply(e, role)
	e.max_hp = 5000
	e.current_hp = 5000
	world.add_child(e)
	e.global_position = pos
	return e


func _run() -> void:
	time = root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	world = get_first_node_in_group("world3d")
	var far := Vector3(-160, 0, -30)

	# ── 1) 어둠 ──
	_check(NightLight3D.lit_at(self, far), "by day everything is lit")
	time._phase = time.Phase.NIGHT
	for p in [0.0, 0.1, 0.95]:
		time._elapsed = time.get_phase_duration() * p
		_check(NightLight3D.lit_at(self, far), "at dusk/evening/pre-dawn (night %d%%) there is no darkness yet" % int(p * 100))
	_night(true)
	_check(not NightLight3D.lit_at(self, far), "at full night an open field far from any light is dark")

	# ── 2) 횃불대 ──
	var torch := TorchPost3D.new()
	world.add_child(torch)
	torch.global_position = far
	await _frames(3)
	_check(torch.is_burning(), "a torch post burns at night")
	_check(NightLight3D.lit_at(self, far + Vector3(8, 0, 0)), "8 units from the torch is lit")
	_check(not NightLight3D.lit_at(self, far + Vector3(13, 0, 0)), "13 units from the torch is dark")

	var in_light := _enemy("nt_lit", far + Vector3(6, 0, 0))
	var in_dark := _enemy("nt_dark", far + Vector3(-16, 0, 0))
	await _frames(30)
	_check(in_light.lit, "an enemy next to the torch is lit")
	_check(not in_dark.lit, "an enemy beyond the torch light is in the dark")
	var marker := in_dark.get_node_or_null("TeamMarker") as Node3D
	_check(marker == null or not marker.visible, "a dark enemy's ground marker is hidden")
	var lit_marker := in_light.get_node_or_null("TeamMarker") as Node3D
	_check(lit_marker == null or lit_marker.visible, "a lit enemy's ground marker shows")

	var archer: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	archer.merc_data = MercenaryData.new("nt_archer", "nt_archer", MercenaryData.MercClass.ARCHER)
	world.add_child(archer)
	archer.global_position = far + Vector3(0, 0, 30)
	archer.set_physics_process(false)
	await _frames(2)
	var full: float = archer._attack_range(in_light)
	var dim: float = archer._attack_range(in_dark)
	_check(is_equal_approx(dim, full * NightLight3D.DARK_RANGE), "archer range on a dark enemy is %d%% (%.1f vs %.1f)" % [int(NightLight3D.DARK_RANGE * 100), dim, full])
	_check(archer._target_score(in_dark, 10.0) > archer._target_score(in_light, 10.0), "at equal distance the archer prefers the lit enemy")
	_check(NightLight3D.lit_at(self, archer.global_position + Vector3(3, 0, 0)), "the ground right around a mercenary is visible")
	archer.global_position = in_light.global_position + Vector3(28, 0, 0)
	archer.defense_point = archer.global_position
	EnemyGrid3D.invalidate()
	_check(archer._resolve_priority_target() == in_light, "ground archer detects a lit enemy 28 units away")
	archer._target = in_light
	_check(archer._in_attack_range(), "ground archer can attack from 28 units away")
	archer.queue_free()
	in_light.queue_free()
	in_dark.queue_free()
	await _frames(2)

	# 꺼지면 어둡고, 낮에 다시 세우면 다시 탄다
	SiegeTarget3D.damage(torch, TorchPost3D.HP)
	await _frames(2)
	_check(torch.is_snuffed() and not torch.is_burning(), "a torch at 0 HP goes out")
	_check(not NightLight3D.lit_at(self, far + Vector3(5, 0, 0)), "a snuffed torch lights nothing")
	_night(false)
	var res := root.get_node("VillageResources")
	res.add("wood", 50)
	var wood_before: int = res.get_amount("wood")
	_check(SiegeTarget3D.repair(torch), "by day a snuffed torch can be set up again")
	_check(wood_before - int(res.get_amount("wood")) <= TorchPost3D.REBUILD["wood"] + TorchPost3D.REPAIR_WOOD, "re-lighting is cheap (%d wood)" % (wood_before - int(res.get_amount("wood"))))
	_night(true)
	await _frames(2)
	_check(torch.is_burning(), "the re-raised torch burns again at night")

	# ── 3) 암살자가 횃불을 끈다 ──
	var keep: Node3D = null
	for c in get_nodes_in_group("core_buildings_3d"):
		if c.has_method("get_core_type") and c.get_core_type() == "keep":
			keep = c
	var torch2 := TorchPost3D.new()
	world.add_child(torch2)
	torch2.global_position = Vector3(-165, 0, 45)
	var assassin := _enemy("nt_assassin", Vector3(-178, 0, 45), MonsterRoles3D.Role.ASSASSIN)
	if keep != null:
		assassin.set_core_target(keep)
	assassin.set_route([], keep.global_position if keep != null else Vector3.ZERO)
	var went := false
	for i in 120:
		await physics_frame
		if assassin.get_structure_target() == torch2:
			went = true
			break
	_check(went, "an assassin at night goes for a burning torch post")
	var out := false
	for i in 900:
		await physics_frame
		if torch2.is_snuffed():
			out = true
			break
	_check(out, "the assassin puts the torch out")
	_check(not NightLight3D.lit_at(self, torch2.global_position + Vector3(3, 0, 0)), "the area goes dark after the assassin snuffs it")
	assassin.queue_free()

	# ── 낮 건설 ──
	_night(false)
	var builder := get_first_node_in_group("town_builder_3d")
	var before := get_nodes_in_group(TorchPost3D.GROUP).size()
	var wood := int(res.get_amount("wood"))
	_check(builder.begin("torch"), "the torch post is in the build tools")
	var spot := Vector3(-150, 0, 15)
	builder.update_preview(spot)
	_check(builder.preview_state().get("visible", false), "building a torch shows a preview")
	_check(builder.click_at(spot), "clicking builds a torch post")
	await _frames(2)
	_check(get_nodes_in_group(TorchPost3D.GROUP).size() == before + 1, "one more torch post stands")
	_check(wood - int(res.get_amount("wood")) == int(TownBuilder3D.COSTS["torch"]["wood"]), "it costs %d wood" % int(TownBuilder3D.COSTS["torch"]["wood"]))
	builder.cancel()

	print("NIGHT_TORCH_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("NIGHT_TORCH_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
