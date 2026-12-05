extends SceneTree

## Capture one Selena void-magic skill as PNG frames for GIF assembly (2026-12-06).
## Env: SKILL=collapse|compress|prison|cut|veil  OUT=<output dir>

const OUT_DIR_DEFAULT := "D:/game-art/mercs_ai/pixellab/south_walk_fix_20261202/ingame/void_gif"
const FRAME_DT := 0.05

var out_dir := OUT_DIR_DEFAULT
var skill := "collapse"
var focus_a: Node3D = null
var focus_b: Node3D = null
var frame_idx := 0


func _initialize() -> void:
	out_dir = OS.get_environment("OUT") if OS.get_environment("OUT") != "" else OUT_DIR_DEFAULT
	skill = OS.get_environment("SKILL") if OS.get_environment("SKILL") != "" else "collapse"
	call_deferred("_run")


func _focus_point() -> Vector3:
	if is_instance_valid(focus_a) and is_instance_valid(focus_b):
		return (focus_a.global_position + focus_b.global_position) * 0.5 + Vector3.UP * 2.5
	if is_instance_valid(focus_a):
		return focus_a.global_position + Vector3.UP * 2.5
	return Vector3(-55, 0, 30)


var crop_w := 640
var crop_h := 480

func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var cam := root.get_viewport().get_camera_3d()
	if cam == null:
		return
	var k := float(img.get_width()) / float(root.get_visible_rect().size.x)
	var p := cam.unproject_position(_focus_point()) * k
	# Crop around focus, then 2x nearest-neighbor zoom. Clamp to stay inside viewport (no black bars).
	var cw := mini(crop_w, img.get_width())
	var ch := mini(crop_h, img.get_height())
	var x := int(p.x) - cw / 2
	var y := int(p.y) - ch / 2
	x = clampi(x, 0, img.get_width() - cw)
	y = clampi(y, 0, img.get_height() - ch)
	var r := Rect2i(x, y, cw, ch)
	var c := img.get_region(r)
	c.resize(c.get_width() * 2, c.get_height() * 2, Image.INTERPOLATE_NEAREST)
	var path := "%s/%s_frame_%03d.png" % [out_dir, label, frame_idx]
	var err := c.save_png(path)
	if err != OK:
		push_error("save failed: %s err=%d" % [path, err])
	frame_idx += 1


func _capture_for(seconds: float, label: String) -> void:
	var frames := int(round(seconds / FRAME_DT))
	for i in frames:
		await create_timer(FRAME_DT).timeout
		await _shot(label)


func _clear_enemies() -> void:
	for e in get_nodes_in_group("enemies_3d"):
		if is_instance_valid(e):
			e.queue_free()
	await process_frame


func _spawn_goblin(world: Node, id: String, pos: Vector3, look := "goblin_warrior", hp := 3000, ranged := false) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup(id, "Raider", "west")
	e.sprite_look = look
	world.add_child(e)
	e.global_position = pos
	e.current_hp = hp
	if ranged:
		MonsterRoles3D.apply(e, MonsterRoles3D.Role.RANGED)
		e.add_to_group("cap_ranged")
	return e


func _run() -> void:
	print("CAPTURE_START skill=", skill)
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

	# Clear existing mercs/soldiers; add only Selena
	var mercs := root.get_node("MercenaryRoster")
	var roster3d: Node = get_first_node_in_group("mercenary_roster_3d")
	for m in mercs.get_mercenaries().duplicate():
		mercs.remove_mercenary(m)
	for m in roster3d.get_mercenaries().duplicate():
		roster3d.remove_mercenary(m)

	var md := MercenaryData.new("sel", "셀레나", MercenaryData.MercClass.MAGE)
	md.set_meta("grade", "legendary")
	md.level = 10
	md.set_defense_zone(MercenaryData.DefenseZone.WEST)
	MercSprite3D.assign_look("sel", "moon_selene")
	mercs.add_mercenary(md)
	main.get_node("MercenaryHireSync3D")._sync()
	for i in 10:
		await process_frame
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame

	# Clear spawned enemies, reposition Selena
	await _clear_enemies()
	var center := Vector3(-60, 0, 30)
	var sel: Node3D = roster3d.get_actor("sel")
	sel.global_position = center
	sel.current_hp = 99999
	var camera := main.get_node("CameraController3D")
	camera.focus_area(center + Vector3(5, 0, 0), Vector2(18, 11))
	var world := get_first_node_in_group("world3d")

	# let settle
	for i in 60:
		await physics_frame
	await create_timer(0.5).timeout
	# re-place selena (she may have moved during settle)
	sel.global_position = center
	sel.velocity = Vector3.ZERO
	await create_timer(0.2).timeout

	match skill:
		"collapse":
			await _do_collapse(sel, world, camera, center)
		"compress":
			await _do_compress(sel, world, camera, center)
		"prison":
			await _do_prison(sel, world, camera, center)
		"cut":
			await _do_cut(sel, world, camera, center)
		"veil":
			await _do_veil(sel, world, camera, center)
		_:
			push_error("Unknown SKILL: %s" % skill)

	print("CAPTURE_DONE skill=%s frames=%d" % [skill, frame_idx])
	quit(0)


func _freeze_selena(sel: Node3D) -> void:
	sel.set_physics_process(false)
	sel.velocity = Vector3.ZERO


func _do_collapse(sel: Node3D, world: Node, camera: Node, center: Vector3) -> void:
	_freeze_selena(sel)
	# Cluster of enemies to collapse
	var targets: Array = []
	for off in [Vector3(8,0,-2), Vector3(9,0,1), Vector3(10,0,-1), Vector3(8,0,3), Vector3(11,0,2), Vector3(9,0,-4)]:
		targets.append(_spawn_goblin(world, "c_%d_%d" % [int(off.x), int(off.z)], center + off))
	for i in 10:
		await physics_frame
	# center on collapse point (densest cluster near selena)
	var near := RangedSkills3D.enemies_in_range(self, sel.global_position, 30.0)
	var collapse_center := RangedSkills3D._densest(near, float(ElementSkills3D.SKILLS.s_collapse.radius))
	var focus_node := Node3D.new()
	world.add_child(focus_node)
	focus_node.global_position = collapse_center
	focus_a = focus_node
	focus_b = focus_node
	crop_w = 900
	crop_h = 680
	camera.focus_area(collapse_center, Vector2(22, 14))
	await create_timer(0.2).timeout
	# cast
	var def: Dictionary = ElementSkills3D.SKILLS.s_collapse
	VoidSpace3D.collapse(def, sel.global_position, 120, 30.0, world, sel.merc_data)
	# capture: buildup (1s delay) + impact + ~0.3s after shockwave, then trim tail
	await _capture_for(1.6, "void_collapse")


func _do_compress(sel: Node3D, world: Node, camera: Node, center: Vector3) -> void:
	_freeze_selena(sel)
	# Spread goblins widely so pull is visible (within radius ~9 of compress center)
	var spots := [Vector3(4,0,-5), Vector3(12,0,-4), Vector3(14,0,2), Vector3(5,0,6), Vector3(11,0,6), Vector3(15,0,-1), Vector3(3,0,1)]
	var targets: Array = []
	for i in spots.size():
		targets.append(_spawn_goblin(world, "cp_%d" % i, center + spots[i]))
	for i in 10:
		await physics_frame
	# focus on compress center (average of enemies in range)
	var mid := Vector3.ZERO
	for t in targets:
		mid += t.global_position
	mid /= targets.size()
	var focus_node := Node3D.new()
	world.add_child(focus_node)
	focus_node.global_position = mid
	focus_a = focus_node
	focus_b = focus_node
	crop_w = 1100
	crop_h = 820
	camera.focus_area(mid, Vector2(28, 18))
	await create_timer(0.2).timeout
	var def: Dictionary = ElementSkills3D.SKILLS.s_compress
	VoidSpace3D.compress(def, sel.global_position, 80, 30.0, world, sel.merc_data)
	# capture pull + settle
	await _capture_for(1.8, "void_compress")


func _do_prison(sel: Node3D, world: Node, camera: Node, center: Vector3) -> void:
	_freeze_selena(sel)
	# One strong enemy to imprison, a couple others for context
	var boss := _spawn_goblin(world, "pr_boss", center + Vector3(9, 0, 1), "goblin_warrior", 5000)
	_spawn_goblin(world, "pr_m1", center + Vector3(6, 0, -4), "goblin_warrior", 800)
	_spawn_goblin(world, "pr_m2", center + Vector3(12, 0, 4), "goblin_warrior", 800)
	for i in 10:
		await physics_frame
	focus_a = sel
	focus_b = boss
	camera.focus_area((sel.global_position + boss.global_position) * 0.5 + Vector3(0,0,0), Vector2(16, 10))
	await create_timer(0.2).timeout
	var def: Dictionary = ElementSkills3D.SKILLS.s_prison
	VoidSpace3D.prison(def, sel.global_position, 120, 30.0, world, sel.merc_data)
	# record at least 2.6s (prison lasts 4s)
	await _capture_for(2.6, "void_prison")


func _do_cut(sel: Node3D, world: Node, camera: Node, center: Vector3) -> void:
	# Keep Selena fixed and drive the cut effect manually so she never walks out of frame.
	_freeze_selena(sel)
	var target := _spawn_goblin(world, "cut_t1", center + Vector3(5.5, 0, 0.5), "goblin_warrior", 8000)
	_spawn_goblin(world, "cut_t2", center + Vector3(7.0, 0, -2.0), "goblin_warrior", 8000)
	for i in 10:
		await physics_frame
	# fixed focus between Selena and target; fixed camera/crop
	var mid := (sel.global_position + target.global_position) * 0.5
	var focus_node := Node3D.new()
	world.add_child(focus_node)
	focus_node.global_position = mid
	focus_a = focus_node
	focus_b = focus_node
	crop_w = 700
	crop_h = 520
	camera.focus_area(mid + Vector3(0, 0, 0), Vector2(14, 9))
	await create_timer(0.3).timeout
	# show 4 slashes: orb flight then void_cut fx + damage (same visual path as game)
	for n in 4:
		if not is_instance_valid(sel) or not is_instance_valid(target):
			break
		var from_pos: Vector3 = sel.global_position + Vector3.UP * 2.0
		var to_pos: Vector3 = target.global_position + Vector3.UP * 1.2
		var flight := RangedSkills3D.orb(from_pos, to_pos, world, Color(0.75, 0.55, 1.0))
		# capture approach
		await _capture_for(0.25, "void_cut")
		# land: show void_cut slash on goblin
		if is_instance_valid(target):
			ElementSkills3D._fx("void_cut", target.global_position + Vector3.UP * 2.5, world)
			target.take_damage(120)
			print("cut slash ", n)
		# capture impact + linger
		await _capture_for(0.55, "void_cut")


func _pin_cooldowns(sel: Node3D) -> void:
	# fire-and-forget pinner using a timer chain
	var t := Timer.new()
	t.wait_time = 0.1
	t.one_shot = false
	t.timeout.connect(func():
		if is_instance_valid(sel):
			sel._skill_cds["s_collapse"] = 999.0
			sel._skill_cds["s_compress"] = 999.0
			sel._skill_cds["s_prison"] = 999.0
	)
	root.add_child(t)
	t.start()


func _do_veil(sel: Node3D, world: Node, camera: Node, center: Vector3) -> void:
	_freeze_selena(sel)
	# Ally near Selena to protect
	var ally_m := MercenaryData.new("ally1", "Ally", MercenaryData.MercClass.WARRIOR)
	ally_m.set_meta("grade", "common")
	ally_m.level = 5
	ally_m.set_defense_zone(MercenaryData.DefenseZone.WEST)
	var mercs := root.get_node("MercenaryRoster")
	mercs.add_mercenary(ally_m)
	var main_node := current_scene
	if main_node != null and main_node.has_node("MercenaryHireSync3D"):
		main_node.get_node("MercenaryHireSync3D")._sync()
	for i in 10:
		await process_frame
	var roster3d: Node = get_first_node_in_group("mercenary_roster_3d")
	var ally: Node3D = roster3d.get_actor("ally1")
	if ally == null:
		# fallback: use selena as ally target (veil_blocks checks mercenaries near target)
		ally = sel
	else:
		ally.global_position = center + Vector3(3, 0, 1)
		ally.set_physics_process(false)
		ally.velocity = Vector3.ZERO
	# Ranged shooter enemy
	var shooter := _spawn_goblin(world, "veil_shooter", center + Vector3(16, 0, 0), "goblin_archer", 2000, true)
	shooter.set_physics_process(false)
	for i in 10:
		await physics_frame
	focus_a = sel
	focus_b = ally
	camera.focus_area(center + Vector3(6, 0, 0), Vector2(18, 10))
	await create_timer(0.2).timeout

	# Do 3 veil blocks ~0.8s apart
	for n in 3:
		# clear veil cooldown
		if sel.has_meta(VoidSpace3D.VEIL_READY_META):
			sel.remove_meta(VoidSpace3D.VEIL_READY_META)
		# fire a visible shot toward ally
		var from_pos: Vector3 = shooter.global_position + Vector3.UP * 1.2
		var to_pos: Vector3 = ally.global_position + Vector3.UP * 1.2
		RangedSkills3D.shot(from_pos, to_pos, world, Color(1.0, 0.9, 0.5))
		var blocked := VoidSpace3D.veil_blocks(ally, shooter.global_position)
		print("veil trigger ", n, " blocked=", blocked)
		# capture the effect window
		await _capture_for(0.8, "void_veil")

	# a little tail
	await _capture_for(0.4, "void_veil")
