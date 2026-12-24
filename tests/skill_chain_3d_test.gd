extends SceneTree

## 라이트닝 체인 그림(skill_chain.gd): 피해는 시전 순간 한 번, 그림은 정지·표적 소멸·장면 종료를 견디고 몸의 덧씌움을 남기지 않는다.
const CHAIN := preload("res://scripts/vfx/skill_chain.gd")
var _checks := 0
var _errors := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		print("FAIL: ", message)
		_errors += 1


func _fx() -> Array:
	return get_nodes_in_group(&"skill_vfx_3d").filter(func(n): return n is CHAIN)


func _meshes(e: Node3D) -> Array:
	return e._visual.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.is_visible_in_tree())


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	root.get_node("ThreatSystem").set_auto_grow(false)
	var world := Node3D.new()
	root.add_child(world)
	current_scene = world
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.look_at_from_position(Vector3(16, 19, 0), Vector3.ZERO)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 48.0
	var foes: Array = []
	for i in 7:
		var e: Node3D = (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate()
		e.sprite_look = "goblin_warrior"
		world.add_child(e)
		e.global_position = Vector3(4.0 + i * 3.0, 0, 0)
		e.set_physics_process(false)
		e.max_hp = 1000
		e.current_hp = 1000
		foes.append(e)
	await physics_frame
	await physics_frame
	var def: Dictionary = ElementSkills3D.SKILLS.l_chain
	var hits := ElementSkills3D.cast(def, Vector3.ZERO, 10, 30.0, world)
	var lost := foes.map(func(e): return 1000 - e.current_hp)
	_check(hits == 6 and lost.slice(0, 6).all(func(v): return v == lost[0] and v > 0) and lost[6] == 0, "six targets hurt once at the cast: %s" % [lost])
	_check(_fx().size() == 1, "one node draws the whole chain")
	var body := _meshes(foes[0])
	_check(not body.is_empty(), "a monster has a visible mesh")
	await create_timer(0.05).timeout
	_check(body[0].material_overlay != null, "the first body flashes at once")
	_check(_meshes(foes[5])[0].material_overlay == null, "the sixth body waits for its hop")
	paused = true
	var t: float = _fx()[0]._t
	await create_timer(0.1, true).timeout
	_check(_fx()[0]._t == t, "pause freezes the lightning")
	paused = false
	foes[3].free()   # 튀는 중에 표적이 사라진다
	await create_timer(0.4).timeout
	_check(_meshes(foes[5])[0].material_overlay != null, "the chain still reaches the last body")
	await create_timer(0.7).timeout
	_check(foes.all(func(e): return not is_instance_valid(e) or _meshes(e).all(func(m): return m.material_overlay == null)), "no body keeps the shock")
	await create_timer(1.4).timeout
	_check(_fx().is_empty(), "the chain removes itself")
	ElementSkills3D.cast(def, Vector3.ZERO, 10, 30.0, world)
	await create_timer(0.1).timeout
	_fx()[0].free()
	_check(_meshes(foes[0]).all(func(m): return m.material_overlay == null), "an interrupted chain clears the bodies")
	await _gather(world, foes[0])
	world.free()
	await process_frame
	root.get_node("AudioManager").stop_one_shots()
	await create_timer(0.15).timeout
	print("SKILL_CHAIN_3D_ASSERTIONS=%d/%d" % [_checks - _errors, _checks])
	print("SKILL_CHAIN_3D_RESULT=", "PASS" if _errors == 0 else "FAIL")
	quit(0 if _errors == 0 else 1)


## 모으기는 다음 발사가 라이트닝 체인일 때만 나오고 발사하면 사라진다.
func _gather(world: Node3D, foe: Node3D) -> void:
	for ready in ["l_chain", "", "all"]:   # "all": 더 높은 칸이 먼저 나가므로 모으지 않는다
		var m := (load("res://scenes/mercenary_3d.tscn") as PackedScene).instantiate() as MercenaryActor3D
		var data := MercenaryData.new("chain_test_%s" % ready, "moon_selene", MercCandidates.class_of_look("moon_selene"))
		MercSprite3D.assign_look(data.id, "moon_selene")
		data.set_meta("grade", "unique")
		data.level = 10
		m.merc_data = data
		m.model_look = "moon_selene"
		world.add_child(m)
		m.set_physics_process(false)
		var ids := m._ground_skill_slots().map(func(slot): return slot.id)
		_check(ids.has("l_chain") and ids[-1] != "l_chain", "the mage has the chain below a higher skill: %s" % [ids])
		for id in ids:
			m._skill_cds[id] = 0.0 if ready in [id, "all"] else 99.0
		_check(not m._model3d.ready_to_strike(foe, 0.0, 1.0), "windup starts")
		var seen := false
		var early := false
		while m._model3d.time_to_release() > 0.0:
			m._prepare_attack_vfx([])
			var up: bool = m._model3d.has_node(^"ChainGather")
			seen = seen or up
			early = early or (up and m._model3d.time_to_release() > CHAIN.GATHER + 0.001)
			m._model3d.update(0.0, 1.0 / 60.0)
			await process_frame
			if m._model3d.ready_to_strike(foe, 0.0, 1.0):
				break
		_check(seen == (ready == "l_chain") and not early, "lightning gathers only before a chain (%s)" % ready)
		await process_frame
		await process_frame
		_check(not m._model3d.has_node(^"ChainGather"), "the gathered light ends at the release")
		m.free()
