extends SceneTree

## 성벽 위 바리스타(2026-11-29 사용자: "성벽 위에 바리스타를 놓고 싶다").
## 낮에 돌 성벽 구간 위에 짓고, 밤에 사수 없이 꿰뚫는 큰 화살을 쏜다. 구간이 무너지면 멈추고, 저장된다.

var checks := 0
var failures := 0
var time: Node
var world: Node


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


func _enemy(id: String, pos: Vector3) -> EnemyActor3D:
	var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
	e.setup(id, id, "west")
	e.records_death = false
	e.max_hp = 5000
	e.current_hp = 5000
	world.add_child(e)
	e.global_position = pos
	e.set_physics_process(false)
	return e


func _run() -> void:
	time = root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	world = get_first_node_in_group("world3d")
	var res := root.get_node("VillageResources")
	res.add("wood", 200)
	res.add("stone", 200)

	# ── 낮 건설: 돌 성벽 구간 위에만 ──
	var gate := WallRampart3D.anchor(self)
	var segs := get_nodes_in_group("town_wall_segments_3d").filter(func(s): return WallRampart3D.can_climb(s))
	segs.sort_custom(func(a, b): return WorldCoords3D.distance_xz(a.global_position, gate) < WorldCoords3D.distance_xz(b.global_position, gate))
	_check(segs.size() > 0, "there are stone wall segments near the west gate")
	var seg: Node3D = segs[0]
	var builder := get_first_node_in_group("town_builder_3d")
	_check(builder.begin("ballista"), "the ballista is in the build tools")
	var on_wall := seg.global_position
	builder.update_preview(on_wall)
	_check(builder.preview_state().get("valid", false), "the preview is valid over a stone wall")
	var off_wall := seg.global_position - seg.global_transform.basis.z * 25.0
	builder.update_preview(off_wall)
	_check(not builder.preview_state().get("valid", true), "the preview is invalid off the wall")
	_check(not builder.click_at(off_wall), "it cannot be built on open ground")
	var wood := int(res.get_amount("wood"))
	var stone := int(res.get_amount("stone"))
	_check(builder.click_at(on_wall), "clicking a stone wall builds a ballista")
	await _frames(2)
	var b := seg.get_node_or_null(Ballista3D.NODE_NAME) as Ballista3D
	_check(b != null, "the ballista sits on that wall segment")
	_check(wood - int(res.get_amount("wood")) == int(TownBuilder3D.COSTS["ballista"]["wood"]) and stone - int(res.get_amount("stone")) == int(TownBuilder3D.COSTS["ballista"]["stone"]), "it costs %s" % TownBuilder3D.cost_text(TownBuilder3D.COSTS["ballista"]))
	_check(b != null and absf(b.global_position.y - WallRampart3D.top_y(seg)) < 0.05, "it stands on the wall top")
	var inner := seg.global_transform.affine_inverse() * b.global_position
	_check(inner.z < -1.0, "it stands in the outer lane, leaving the inner lane to archers (local z %.1f)" % inner.z)
	_check(not builder.click_at(on_wall), "a segment holds only one ballista")
	builder.cancel()

	# ── 낮에는 쏘지 않는다 ──
	var out := -seg.global_transform.basis.z
	out.y = 0.0
	out = out.normalized()
	var origin := b.muzzle()
	var e1 := _enemy("bal_e1", Vector3(origin.x, 0, origin.z) + out * 14.0)
	var e2 := _enemy("bal_e2", Vector3(origin.x, 0, origin.z) + out * 24.0)
	var side := out.cross(Vector3.UP).normalized()
	var e3 := _enemy("bal_e3", Vector3(origin.x, 0, origin.z) + out * 18.0 + side * 8.0)
	await _frames(10)
	_check(e1.current_hp == 5000, "by day the ballista does not shoot")

	# ── 밤: 한 줄 꿰뚫기 ──
	_night(true)
	await _frames(5)
	_check(b.shots >= 1, "at night it shoots on its own")
	_check(e1.current_hp == 5000 - Ballista3D.DAMAGE and e2.current_hp == 5000 - Ballista3D.DAMAGE, "the bolt pierces both enemies in a line")
	_check(e3.current_hp == 5000, "an enemy off the line is not hit")
	var shots := b.shots
	await _frames(30)
	_check(b.shots == shots, "it reloads for %.0f s between shots" % Ballista3D.INTERVAL)

	# ── 구간이 무너지면 멈추고, 수리하면 다시 ──
	SiegeTarget3D.damage(seg, 100000)
	await _frames(2)
	_check(SiegeTarget3D.is_destroyed(seg) and not b.is_active(), "a fallen wall segment takes the ballista out")
	b._cd = 0.0
	var hp1 := e1.current_hp
	await _frames(5)
	_check(e1.current_hp == hp1, "a fallen ballista does not shoot")
	_night(false)
	SiegeTarget3D.repair(seg)
	await _frames(2)
	_check(b.is_active(), "repairing the segment brings the ballista back")

	# ── 저장·불러오기 ──
	e1.queue_free()
	e2.queue_free()
	e3.queue_free()
	var seg_pos := seg.global_position
	var saver := get_first_node_in_group("save_game_3d")
	_check(saver != null and saver.save_slot("ballista_test"), "save")
	main.queue_free()
	await _frames(2)
	var main_b: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main_b)
	current_scene = main_b
	await _frames(60)
	_check(Ballista3D.all(self).is_empty(), "a fresh world has no ballista")
	saver = get_first_node_in_group("save_game_3d")
	_check(saver.load_slot_now("ballista_test"), "load")
	await _frames(20)
	var loaded := Ballista3D.all(self)
	_check(loaded.size() == 1 and WorldCoords3D.distance_xz(loaded[0].segment().global_position, seg_pos) < 0.5, "the ballista survives save/load on the same segment")

	print("BALLISTA_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("BALLISTA_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
