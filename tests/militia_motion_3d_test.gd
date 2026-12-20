extends SceneTree

## 전투 타이머를 그대로 흘리면서 실제 일반병과 적의 신호, 피해, 한 발의 소유권을 확인한다.
const DT := 1.0 / 60.0
var failures := 0
var checks := 0
var tick := 0
var world: Node3D

var baseline := false


func _initialize() -> void:
	call_deferred("_run")


func _check(valid: bool, label: String) -> void:
	checks += 1
	if not valid:
		failures += 1
	print("PASS " if valid else "FAIL ", label)


func _run() -> void:
	baseline = OS.get_cmdline_user_args().has("--before")
	root.get_node("GameTime").set_auto_advance(false)
	world = Node3D.new()
	root.add_child(world)
	current_scene = world
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.rotation_degrees = Vector3(-45, 90, 0)
	camera.current = true
	var pairs := []
	for row in [[false, 3.95], [true, 12.0], [false, 2.4], [true, 3.4], [true, 26.0]]:
		pairs.append(_pair(row[0], row[1], pairs.size()))
	for i in 3:
		await process_frame
	for i in 192:
		await physics_frame
		tick = i
		for pair in pairs:
			_tick_pair(pair)
	for pair in pairs:
		var a = pair.actor
		var label: String = pair.id
		var record: Dictionary = pair.history
		_check(record.signals.size() == 3 and record.hits.size() == 3, label + " three signals and three hits")
		_check(a._model3d == null and a.merc_data.is_ranged() == pair.archer, label + " keeps ordinary combat class")
		_check(pair.target.current_hp == 10000 - 3 * 8, label + " three 8-damage hits")
		_check(record.signals == [0, 60, 120], label + " keeps the immediate first attack and one second cadence")
		var on_time: bool = record.signals.size() == record.hits.size()
		for j in mini(record.signals.size(), record.hits.size()):
			var delay: int = record.hits[j][0] - record.signals[j]
			on_time = on_time and (delay > 0 if pair.archer else delay == 0)
		_check(on_time, label + " melee is immediate and arrow damage arrives in flight order")
		if not baseline:
			var display = a.get("_militia")
			_check(display != null and a._sprite == null and not a._body_mesh.visible, label + " one visible model")
			_check(pair.grip_error < 0.0001 and pair.samples > 0, label + " grip error in body coordinates " + str(pair.grip_error))
			_check(pair.cues == 3, label + " attack frames matched")
			if pair.archer:
				_check(pair.transfers == 3, label + " one arrow handed to flight each time")
				_check(pair.extracted > 0.345 and pair.extracted < 0.361, label + " arrow point clears quiver lip")
				_check(pair.nocks >= 10 and pair.nock_error < 0.001, label + " contact with nock in draw " + str(pair.nock_error))
				_check(pair.shape_error < 0.0001, label + " bow limbs and string flex together")
			else:
				_check(pair.short_grips == 3, label + " shortened spear grip at contact")
		print("MILITIA_EVENTS ", label, " ", JSON.stringify(record))
	if not baseline:
		_check_tower(pairs[0].target)
	world.queue_free()
	for i in 5:
		await process_frame
	print("MILITIA_MOTION_ASSERTIONS=", checks - failures, "/", checks)
	print("MILITIA_MOTION_RESULT=", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)


func _check_tower(target: Node3D) -> void:
	var tower := WatchTower3D.new()
	tower.position = target.global_position + Vector3(0, 0, 12)
	tower.soldiers = 1
	world.add_child(tower)
	tower.set_physics_process(false)
	var m = tower.get("_soldier_model")
	_check(m != null and m.archer, "the watchtower equips the ordinary archer")
	if m == null:
		return
	var shaft: Node3D = m.arrow
	var hp: int = target.get("current_hp")
	_check(tower.fire_soldiers() == 1, "one tower shot")
	_check(shaft != null and shaft.get_parent() == world and m.arrow == null, "the tower releases the arrow in hand")
	_check(hp - int(target.get("current_hp")) == SquadRoster3D.SOLDIER_STATS["attack_damage"], "tower damage stays on its original release tick")
	tower.set_visual_integrity(0.0)
	_check(not m.is_visible_in_tree(), "a destroyed tower hides its archer")


func _pair(archer: bool, distance: float, index: int) -> Dictionary:
	var look := SquadRoster3D.soldier_look(archer)
	var key := look + "_" + str(index)
	var a = load("res://scenes/mercenary_3d.tscn").instantiate()
	var e = load("res://scenes/enemy_3d.tscn").instantiate()
	var kind := MercenaryData.MercClass.ARCHER if archer else MercenaryData.MercClass.SWORDSMAN
	a.merc_data = MercenaryData.new("squad_soldier_d1_%d" % (index + 1), key, kind)
	a.merc_data.attack_damage = 8
	a.model_look = look
	a.position = Vector3(96 * index, 0, 0)
	e.position = a.position + Vector3.FORWARD.rotated(Vector3.UP, index * PI / 2.0) * distance
	e.sprite_look = "goblin_warrior"
	e.max_hp = 10000
	world.add_child(e)
	e.set_physics_process(false)
	world.add_child(a)
	a.set_physics_process(false)
	a.drafted = true
	a._target = e
	a._order_target = e
	var history := {"signals": [], "hits": []}
	a.attack_performed.connect(func(_target): history.signals.append(tick))
	e.hit_taken.connect(func(amount): history.hits.append([tick, amount]))
	return {"id": key, "actor": a, "target": e, "archer": archer, "history": history,
		"cues": 0, "transfers": 0, "samples": 0, "nocks": 0, "short_grips": 0, "extracted": 0.0, "grip_error": 0.0, "nock_error": 0.0, "shape_error": 0.0}


func _tick_pair(pair: Dictionary) -> void:
	var actor = pair.actor
	var m = actor.get("_militia") if not baseline else null
	var old_arrow = m.arrow if m != null and pair.archer else null
	var count: int = pair.history.signals.size()
	if count < 3:
		actor._physics_process(DT)
	if m == null or count >= 3:
		return
	pair.samples += 1
	var mounts = m.Mount
	var left: Transform3D = m.skeleton.get_bone_global_pose(m._left)
	var right: Transform3D = m.skeleton.get_bone_global_pose(m._right)
	var sent: bool = pair.history.signals.size() > count
	if sent and m.player.current_animation == m._motion and absf(m.player.current_animation_position - m._cue) < 0.0001:
		pair.cues += 1
	if pair.archer:
		pair.grip_error = maxf(pair.grip_error, m.weapon.position.distance_to((left * mounts.BOW_HAND).origin))
		if sent and is_instance_valid(old_arrow) and old_arrow.get_parent() == world and m.arrow == null:
			pair.transfers += 1
		if m._clock > m.TAKE_TIME and m._clock < 0.30 and m.arrow != null:
			var point: Vector3 = m.quiver.to_local(m.arrow.to_global(mounts.ARROW_TIP))
			pair.extracted = maxf(pair.extracted, point.y)
		if m._clock >= m.NOCK_TIME and m._clock <= m.BOW_RELEASE:
			var nock: Vector3 = m.weapon.transform * mounts.BOW_NOCK.lerp(mounts.BOW_FULL_DRAW, m.draw)
			var actual: Vector3 = m.to_local(old_arrow.global_position) if sent else m.arrow.position
			pair.nock_error = maxf(pair.nock_error, maxf(nock.distance_to(actual), nock.distance_to(right * mounts.DRAW_HAND)))
			pair.nocks += 1
		for k in 6:
			var expected := maxf(0.0, 1.0 - absf(m.draw * 6.0 - k - 1.0))
			for shape in [k, k + 6]:
				pair.shape_error = maxf(pair.shape_error, absf(m._shape.get_blend_shape_value(shape) - expected))
	else:
		var expected: Transform3D = left * mounts.SHIELD_HAND
		pair.grip_error = maxf(pair.grip_error, maxf(m.shield.position.distance_to(expected.origin), m.shield.basis.z.distance_to(expected.basis.z)))
		var palm: Vector3 = (right * mounts.POLE_HAND).origin
		var grip: float = m.weapon.position.distance_to(palm)
		if sent and grip >= 0.475 and grip < 0.55:
			pair.short_grips += 1
		pair.grip_error = maxf(pair.grip_error, (palm - m.weapon.position).cross(m.weapon.basis.y).length())
