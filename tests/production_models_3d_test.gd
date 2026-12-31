extends SceneTree

## 실제 고용과 렌더러, 분리된 12층 조우를 검사한다. 일반 지도 층수나 후보 스킬은 바꾸지 않는다.
const Stage := preload("res://scripts/dungeon_battle_stage.gd")
const Claw := preload("res://scripts/sluice_claw_3d.gd")
const Ranks := preload("res://scripts/skill_ranks_3d.gd")
const SLOT := "test_production_models"
var checks := 0
var failures := 0
var contacts := 0
var world: Node
# -- orbin, -- harna 또는 -- noxia 로 같은 고용·저장 경로에서 무기와 공격 표식을 확인한다.
var orbin := OS.get_cmdline_user_args().has("orbin")
var noxia := OS.get_cmdline_user_args().has("noxia")
var harna := OS.get_cmdline_user_args().has("harna")
var appearance := "feather_orbin" if orbin else "eclipse_noxia" if noxia else ("banner_harna" if harna else "shadow_neb")

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot(id: String) -> void:
	var folder := OS.get_environment("MODEL_CHECK_PATH")
	if not folder.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join(id + ".png"))

func run() -> void:
	root.size = Vector2i(1280, 720)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await frames(45)
	world = get_first_node_in_group("world3d")
	await panel()
	await tavern()
	print("MODELS checks=", checks, " failures=", failures)
	quit(0 if failures == 0 else 1)

func panel() -> void:
	var expedition := root.get_node("DungeonExpedition")
	expedition.set_process(false)
	expedition.map = DungeonNodeMap.generate(248, true)
	expedition.current_node = 0
	var original: Dictionary = expedition.map.to_snapshot()
	var restored := DungeonNodeMap.from_snapshot(original)
	check(restored.nodes == expedition.map.nodes and restored.nodes.all(func(node): return not node.has("depth")), "legacy map round trip without depth")
	expedition._rng.seed = 248
	var previous: Array = expedition._enemies_for(DungeonNodeMap.BATTLE)
	for depth in [11, 12, 13, 15]:
		expedition.map.nodes[0]["depth"] = depth
		expedition._rng.seed = 248
		var units: Array = expedition._enemies_for(DungeonNodeMap.BATTLE)
		if depth != 12:
			check(units == previous, "unchanged pool at depth %d" % depth)
		else:
			check(units.size() == previous.size() and units[0].kind == Claw.KIND and units.slice(1) == previous.slice(1), "only first slot on normal 12F")
			for kind in [DungeonNodeMap.ELITE, DungeonNodeMap.BOSS, DungeonNodeMap.GHOST]:
				check(expedition._enemies_for(kind).all(func(e): return e.kind != Claw.KIND), "not in " + kind)
	expedition.map.nodes[0]["depth"] = 12
	var foe: Dictionary = expedition._enemies_for(DungeonNodeMap.BATTLE)[0]
	expedition.reset()
	expedition.set_process(true)
	var battle := DungeonPanelBattle.new()
	var party := {"merc_id":"starter_probe", "name":"front", "hp":1000, "max_hp":1000, "dmg":1, "interval":20.0, "ranged":false, "healer":false, "front":true,"potions":[],"runes":[],"skills":[]}
	# 한 번의 준비·접촉·복귀를 프레임별로 검사할 고정 간격이다.
	foe.interval = 1.8
	battle.setup([party], [foe], 248)
	battle.party[0].cd = 15.0
	battle.enemies[0].cd = 1.8
	var layer := CanvasLayer.new()
	layer.layer = 120
	root.add_child(layer)
	var stage := Stage.new()
	layer.add_child(stage)
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.setup(battle, "ne_ruins", "빗살 수문", false, 12)
	await frames(4)
	var view: Dictionary = stage._actors.enemy[0]
	var claw := view.model as Claw
	check(stage._arena.depth == 12 and claw != null, "12F isolated slot / actual gate mesh")
	if claw == null:
		layer.queue_free()
		return
	check(claw.skeleton.get_bone_count() == 53 and claw.player.has_animation("ClawSnap"),"53 bones, attack available")
	check(claw.player.has_animation("SideWalkLeft") and claw.player.has_animation("SideWalk") and claw.player.get_animation_list().size() >= 11, "11 motions")
	var min_z := INF
	var slip := 0.0
	var pinned := {}
	var start_position := claw.global_position
	for i in 89:
		claw.sync(battle.enemies[0], claw._arrival * i / 88.0)
		var frame := i / 2.0
		var feet := 0
		for side in ["R", "L"]:
			for foot in range(1, 5):
				var index := claw.skeleton.find_bone("Contact.%02d.%s" % [foot, side])
				var point := (claw.skeleton.global_transform * claw.skeleton.get_bone_global_pose(index).origin) / Stage.U
				min_z = minf(min_z, point.z)
				if i % 2 != 0:
					continue
				# 인계 리그의 SideWalk 0~32F, BrakeRight 0~12F 지지발 순서.
				var even: bool = (foot % 2 == 0) == (side == "R")
				var all_down := frame in [0.0, 15.0, 16.0, 31.0, 32.0, 44.0]
				if all_down or even == (frame < 16.0 or frame >= 32.0):
					slip = maxf(slip, point.distance_to(pinned.get(index, point)))
					slip = maxf(slip, absf(point.y))
					pinned[index] = point
					feet += 1
				else:
					pinned.erase(index)
		if i % 2 == 0 and feet < 4:
			slip = INF
	print("GATE min support z=", min_z, " drift=", slip)
	check(min_z >= -3.0, "all eight supports inside rear boundary during arrival")
	check(slip < 0.002 and absf(start_position.distance_to(claw.global_position) - 0.75 * claw.scale.x) < 0.001, "planted feet from stride through brake into attack")
	claw.sync(battle.enemies[0], battle.elapsed)
	var start := claw.global_position
	battle.step(0.36)
	await frames(2)
	check(claw.pose == &"SideWalk" and start.distance_to(claw.global_position) > 0.1, "walk moves once on the stage")
	await shot("gate-walk")
	check(view.actor.get_meta(&"ground_anchor", null) == claw, "ground shadow follows moving claw")
	battle.acted.connect(func(attacker, target, healing):
		if attacker.side == "enemy" and not healing:
			contacts += 1
			check(claw.pose == &"ClawSnap" and is_equal_approx(claw.frame, 27.0), "27F on same battle event")
			var expected: Vector3 = stage._actors.party[target.slot].actor.global_position
			check(claw.pinch_center().slide(Vector3.UP).distance_to(expected.slide(Vector3.UP)) < 0.02, "jaw matches the target"))
	battle.step(1.24)
	await frames(2)
	check(is_equal_approx(claw.frame, 21.0) and battle.party[0].hp == 1000, "21F exposed before contact")
	await shot("gate-windup")
	battle.step(0.21)
	await frames(2)
	check(contacts == 1 and battle.party[0].hp == 994, "one hit across marker")
	await shot("gate-contact")
	battle.step(0.85)
	await frames(2)
	check(contacts == 1 and claw.position.is_zero_approx(), "return without secondary damage")
	battle.step(0.7)
	await frames(2)
	battle._damage(battle.party[0],battle.enemies[0],999)
	battle.step(1.0)
	await frames(3)
	check(claw.pose == &"Death" and contacts == 1 and battle.is_over(), "interrupted attack canceled on death")
	claw.advance_death(3.0)
	check(claw.frame == 57.0,"death holds")
	layer.queue_free()
	await frames(3)

func tavern() -> void:
	var building: Node
	for b in get_nodes_in_group("core_buildings_3d"):
		if b.get_core_type() == "tavern":
			building = b
	var res := root.get_node("VillageResources")
	res.add("gold",1000)
	building.set_meta("upgrade_level",3)
	var expected_name := "오르빈" if orbin else "녹시아" if noxia else ("하르나" if harna else "네브")
	var expected_class := MercenaryData.MercClass.WARRIOR if harna else MercenaryData.MercClass.ROGUE
	if noxia:
		expected_class = MercenaryData.MercClass.MAGE
	elif orbin:
		expected_class = MercenaryData.MercClass.ARCHER
	var selected := {}
	for trial in range(1,5000):
		MercCandidates.game_seed = trial
		for c in MercCandidates.today(self):
			# 평타 시점 검사에는 무작위 빗나감이 없는 실제 모집 후보를 사용한다.
			if c.look == appearance and not "clumsy" in c.traits and not "rapid" in c.traits:
				selected = c
				break
		if not selected.is_empty():
			break
	print("SEED ",MercCandidates.game_seed)
	check(not selected.is_empty(), "production candidate roll at tavern lv3")
	if selected.is_empty():
		return
	var id: String = selected.id
	check(selected.name == expected_name and selected.merc_class == expected_class and selected.grade == "legendary",appearance + " identity and class")
	building.get_node("Interact").interact(null)
	await frames(8)
	var ui := TavernInteriorUI.find(self)
	check(ui != null and ui.visible and ui._stage.actors.has(id),"visible guest")
	if noxia or orbin:
		var guest: Node = ui._stage.actors[id]
		check(guest.player != null and guest.player.is_playing() and guest.has_node("TavernMotion"), "guest idle and greeting ready")
	await shot("tavern-room")
	ui.select(id)
	await frames(32)
	await shot("tavern")
	var gold: int = res.get_amount("gold")
	var roster := root.get_node("MercenaryRoster")
	check(ui.hire(id) and not ui.hire(id) and res.get_amount("gold") == gold - selected.cost,"paid once")
	ui.close()
	await frames(4)
	var hero: MercenaryData = roster.get_mercenary(id)
	check(hero != null and MercSprite3D.look_for(id) == appearance and Ranks.kit_of(hero).size() == (0 if harna or orbin else 5),"normal roster and registered skill count")
	var detail: Node = load("res://scripts/merc_detail_window_3d.gd").open_in(self,id)
	await frames(25)
	await shot("detail")
	detail.close()
	await frames(4)
	var service := get_first_node_in_group("save_game_3d")
	check(service.save_slot(SLOT),"save")
	MercSprite3D.assigned_looks.erase(id)
	check(service.load_slot_now(SLOT),"reload")
	await frames(6)
	hero = roster.get_mercenary(id)
	check(hero != null and hero.display_name == expected_name and hero.merc_class == expected_class and MercSprite3D.look_for(id) == appearance and hero.get_meta("grade") == "legendary","restored identity")
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	hero.set_defense_zone(MercenaryData.DefenseZone.WEST)
	time.advance(time.get_phase_duration()+0.1)
	await frames(12)
	await shot("default-camera")
	var actor := get_first_node_in_group("mercenary_roster_3d").get_actor(id) as MercenaryActor3D
	check(actor != null and actor._model3d != null,"night spawn from roster")
	if actor == null or actor._model3d == null:
		return
	var model := actor._model3d
	if orbin:
		check(model._skel.get_bone_count() == 79 and model.has_meta(&"bow_gear"), "79 bones and bow")
		var gear = model.get_meta(&"bow_gear")
		check(is_instance_valid(gear.quiver) and is_instance_valid(gear.shaft), "quiver and arrow")
		var bow := model._player.get_animation("stance/longbow")
		check(bow != null and absf(bow.get_marker_time("release") - 0.668) < 0.001, "bow release marker")
	elif noxia:
		var skel := model._skel
		check(skel.get_bone_count() == 98 and skel.has_node("LegendHair") and skel.has_node("NeedleTrim"), "98 bones, hair and trim")
		check(model.weapon_hand != null and model.weapon_back != null and model._carry != null and model._carry.get_script().resource_path.ends_with("/eclipse_noxia/carry.gd"), "needle and custom carry")
		var cast := model._player.get_animation("stance/needle_cast")
		check(cast != null and absf(cast.get_marker_time("release") - 0.458) < 0.001, "needle release marker")
	elif harna:
		check(model._skel.get_bone_count() == 94 and model._skel.has_node("LegendHair"), "94 bones and hair modifier")
		check(model.weapon_hand != null and model.weapon_back != null and model._carry != null and model._carry.get_script().resource_path.ends_with("/banner_harna/carry.gd"), "standard and custom carry")
		var drive := model._player.get_animation("stance/standard_drive")
		check(drive != null and absf(drive.get_marker_time("release") - 0.421) < 0.001, "standard release marker")
	else:
		check(model._skel.get_bone_count() == 80 and model._skel.find_bone("Coattail_R") >= 0 and model._skel.find_bone("Coattail_L") >= 0,"80 bone runtime skin")
		check(model.weapon_hand != null and model.weapon_back != null and model.offhand_hand != null and model.offhand_back != null and model._carry != null,"two hands and both belt mounts")
		var clip := model._player.get_animation("stance/split_cross")
		check(clip != null and absf(clip.get_marker_time("release") - 0.224) < 0.001,"right strike marker")
	get_first_node_in_group("camera_controller_3d").focus_area(actor.global_position,Vector2(8,8))
	await frames(12)
	await shot("night")
	if not harna and not orbin and not noxia:
		await strike(hero,true)   # 실제 고용한 네브의 엇갈린 칼끝
	await strike(hero,false)
	if harna or noxia or orbin:
		return
	var trial := MercenaryData.new("trial_only","네브",MercenaryData.MercClass.ROGUE)
	MercSprite3D.assign_look(trial.id,"legend_neb")
	trial.set_meta("grade","legendary")
	check(Ranks.kit_of(trial).size() == 5 and MercCandidates.TRAITS.born(trial.id,"legend_neb",trial.merc_class) == ["hunter_eye","loner"], "separate five skill test")
	await strike(trial,true)
	MercSprite3D.assigned_looks.erase(trial.id)

func strike(hero: MercenaryData, trial: bool) -> void:
	var actor: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	actor.merc_data = hero
	actor.model_look = appearance
	world.add_child(actor)
	actor.set_physics_process(false)
	actor.global_position = FortressLayout3D.spread3(Vector3(-60,0,120))
	var foe: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	foe.setup(appearance + "_test_" + str(trial), "target", "west")
	foe.records_death = false
	foe.max_hp = 5000
	world.add_child(foe)
	foe.current_hp = 5000
	foe.global_position = actor.global_position + Vector3(16.55 if noxia or orbin else 1.5, 0, 0)
	foe.set_physics_process(false)
	EnemyGrid3D.invalidate()
	var model := actor._model3d
	for i in 40:
		model.update(12.0,1.0/60.0)
		await physics_frame
	check(model.weapon_back.visible and (harna or noxia or orbin or model.offhand_back.visible),"weapons stowed on run")
	actor._target = foe
	if noxia or orbin:
		if orbin:
			await bow_shot(actor, foe)
		else:
			await needle_pair(actor, foe)
		actor.queue_free()
		foe.queue_free()
		await frames(4)
		return
	actor._attack_cd = 0.5 if harna else 0.3
	actor._skill_cds = {"dagger_legend_ankle":99.0,"dagger_legend_decoy":99.0}
	if not harna and not trial:
		actor._skill_cds["dagger_legend_cross"] = 99.0  # 기본 공격 검사
	var damage_ticks := []
	for i in (132 if harna else 49):
		await physics_frame
		var hp := foe.current_hp
		model.update(0.0,1.0/60.0)
		actor._attack_cd = maxf(0.0,actor._attack_cd - 1.0/60.0)
		if (harna and damage_ticks.size() < 2) or (not harna and actor._attack_cd <= 0.31 and damage_ticks.is_empty()):
			actor._attack_step()
		if foe.current_hp != hp:
			damage_ticks.append([i,hp - foe.current_hp,model.released_now()])
	print("STRIKE trial=",trial," ticks=",damage_ticks," hp=",foe.current_hp," skill=",actor.last_skill)
	check(model.weapon_hand.visible and (harna or model.offhand_hand.visible),"weapons in hand")
	if harna:
		check(damage_ticks.size() == 2 and damage_ticks[0][2] and damage_ticks[1][2], "two standard hits at release")
	elif trial:
		check(actor.last_skill == "엇갈린 칼끝" and foe.current_hp < 5000,"trial skill landed with Neb model")
	else:
		check(damage_ticks.size() == 1 and damage_ticks[0][2] and 5000 - foe.current_hp == damage_ticks[0][1],"one damage at release, no damage on left follow through")
	actor.queue_free()
	foe.queue_free()
	await frames(4)

# 주점에서 고용해 다시 불러온 마법사로 두 발의 발사·비행·피해를 따로 계측한다.
func needle_pair(actor: MercenaryActor3D, foe: EnemyActor3D) -> void:
	var model := actor._model3d
	var releases: Array[int] = []
	var hits: Array[int] = []
	var hp := foe.current_hp
	actor._attack_cd = 0.5
	var spell_tick := -1
	var knot_tick := -1
	for tick in 228:
		await physics_frame
		if foe.current_hp != hp:
			if spell_tick >= 0 and absi(tick - spell_tick - 150) <= 1:
				knot_tick = tick
			else:
				hits.append(tick)
			hp = foe.current_hp
		model.update(0.0, 1.0 / 60.0)
		actor._attack_cd = maxf(0.0, actor._attack_cd - 1.0 / 60.0)
		if releases.size() >= 2:
			continue
		var first := world.get_child_count()
		actor._attack_step()
		if not model.released_now():
			continue
		# 조여드는 매듭을 먼저 쓰고, 재사용 대기 중인 두 평타를 계측한다.
		if spell_tick < 0 and not actor.last_skill.is_empty():
			spell_tick = tick
			print("MAGE ", actor.last_skill, " tick=", tick)
			check(actor.last_skill == "조여드는 매듭" and actor._skill_cds.has("s_knot"), "normal mage skill on first cast")
			actor.last_skill = ""
			continue
		releases.append(tick)
		var hand := model.weapon_hand
		var socket := (hand.get_child(0) as Node3D).position + Vector3.UP * 0.50
		var origin := hand.global_transform * socket
		var flights := 0
		for i in range(first, world.get_child_count()):
			var projectile := world.get_child(i) as MeshInstance3D
			if projectile and projectile.name == &"SkillFlight":
				flights += 1
				var error := projectile.global_position.distance_to(origin)
				print("NEEDLE launch error=", error)
				check(error < 0.001, "orb starts inside the needle tip")
		check(hand.visible and flights == 1, "one orb at release")
	check(knot_tick >= 0, "knot damage after 2.5 seconds")
	print("NEEDLE releases=", releases, " hits=", hits, " hp=", hp, " skill=", actor.last_skill)
	check(spell_tick >= 0 and releases.size() == 2 and releases[0] - spell_tick == 60 and releases[1] - releases[0] == 60, "two casts one second apart")
	check(hits.size() == 2 and releases.size() == 2 and hits[1] - hits[0] == 60 and absi(hits[0] - releases[0] - 46) <= 1 and actor.last_skill.is_empty(), "two delayed basic hits")


func bow_shot(actor: MercenaryActor3D, foe: EnemyActor3D) -> void:
	var model := actor._model3d
	var gear = model.get_meta(&"bow_gear")
	model.set_meta(&"bow_trace", true)
	actor._attack_cd = 0.5
	var hits: Array[int] = []
	var launches: Array[int] = []
	var hp := foe.current_hp
	for tick in 210:
		await physics_frame
		if foe.current_hp != hp:
			hits.append(tick)
			hp = foe.current_hp
		model.update(0.0, 1.0 / 60.0)
		actor._attack_cd = maxf(0.0, actor._attack_cd - 1.0 / 60.0)
		if not launches.is_empty():
			continue
		actor._attack_step()
		if not gear.flight_log.is_empty():
			launches.append(tick)
			check(model.released_now() and gear.mode == "released", "arrow transfers at release")
	print("BOW launch=", launches, " hits=", hits, " skill=", actor.last_skill)
	check(gear.flight_log.size() == 1 and launches.size() == 1, "one arrow transferred")
	if not launches.is_empty():
		# 이 표적은 16.55m 거리이며 화살은 초당 28m 이동한다.
		var flight_ticks := ceili(60.0 * actor.global_position.distance_to(foe.global_position) / RangedSkills3D.SHOT_SPEED)
		check(hits.size() == 1 and absi(hits[0] - launches[0] - flight_ticks) <= 1, "one delayed arrow hit")
