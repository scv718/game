extends SceneTree
## 2026-12-11 개울 다리·큰 강 다리 통행: 본편을 띄워 용병을 한쪽 둑에 두고 건너편으로 이동 명령(게임 최고 2배속).
## 건너편에 닿는지, 물 위를 지날 때 다리 폭 안에 있는지(다리 옆 깊은 물로 건너지 않는지) 본다.
## 실행: godot --headless --path . -s tests/bridge_crossing_3d_test.gd
const NATURAL := preload("res://scripts/natural_world_3d.gd")
var fails := 0
func _initialize(): call_deferred("_run")
func _ok(c: bool, m: String) -> void:
	print(("PASS: " if c else "FAIL: ") + m)
	if not c: fails += 1
func _in_water(p: Vector3, which: String) -> bool:
	if which == "creek":
		return FortressLayout3D.in_stream(Vector2(p.x, p.z))
	return absf(p.x - NATURAL.river_x(p.z)) < NATURAL.river_width(p.z) * 0.5
func _run():
	root.get_node("GameTime").set_auto_advance(false)
	var main = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 240: await physics_frame
	var rb: Node3D = main.find_child("RiverBridge", true, false)
	var cb: Node3D = null
	for n in main.find_children("*", "Node3D", true, false):
		if n.scene_file_path.ends_with("creek_bridge.glb"): cb = n
	_ok(rb != null and cb != null, "두 다리가 장면에 있다")
	Engine.time_scale = 2.0
	for spec in [["creek", cb, Vector3(176.0, 0, 18.3), Vector3(222.0, 0, 24.8)], ["river", rb, Vector3(326.0, 0, 15.1), Vector3(396.0, 0, 8.6)], ["river_south", rb, Vector3(330.0, 0, -4.0), Vector3(392.0, 0, -8.0)], ["river_north", rb, Vector3(330.0, 0, 26.0), Vector3(392.0, 0, 24.0)]]:
		var bridge: Node3D = spec[1]
		var a: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
		a.merc_data = MercenaryData.new("cross_" + spec[0], "cross", 0)
		main.add_child(a)
		a.global_position = spec[2]
		a.defense_point = spec[2]
		for i in 10: await physics_frame
		a.order_move(spec[3])
		var dir: Vector3 = bridge.global_transform.basis.x.normalized()
		var worst := 0.0
		var wet := 0
		var arrived := false
		var trail := []
		for f in 60 * 60:
			await physics_frame
			var p := a.global_position
			if f % 30 == 0: trail.append("(%.1f,%.1f)" % [p.x, p.z])
			if _in_water(p, "creek" if spec[0] == "creek" else "river"):
				wet += 1
				var rel := p - bridge.global_position
				worst = maxf(worst, absf(rel.dot(Vector3(-dir.z, 0, dir.x))))
			if Vector2(p.x, p.z).distance_to(Vector2(spec[3].x, spec[3].z)) < 2.5:
				arrived = true
				break
		print("TRAIL %s %s" % [spec[0], " ".join(trail.slice(0, 6))])
		_ok(arrived, "%s: 건너편 길 (%.1f, %.1f)에 도착 (최종 %s)" % [spec[0], spec[3].x, spec[3].z, a.global_position])
		_ok(wet > 0, "%s: 물 구간을 실제로 지났다 (%d 프레임)" % [spec[0], wet])
		var half: float = (3.6 if spec[0] == "creek" else 4.0) * 0.5 * bridge.scale.x
		_ok(worst <= half, "%s: 물 위에서 다리 중심선에서 최대 %.2f 벗어남 (다리 반폭 %.2f)" % [spec[0], worst, half])
		a.queue_free()
	Engine.time_scale = 1.0
	print("BRIDGE_CROSSING_RESULT=", "PASS" if fails == 0 else "FAIL")
	quit(1 if fails else 0)
