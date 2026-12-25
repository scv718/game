extends SceneTree

## 2026-12-25 성능: 틱마다 한 번 모아 쓰는 불빛·공성 대상 찾기가 하나씩 훑는 옛 방식과 같은 답을 내는지 본다.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _old_lit(pos: Vector3) -> bool:
	for l in get_nodes_in_group(NightLight3D.LIGHT_GROUP):
		var light := l as Light3D
		if light == null or not light.is_visible_in_tree():
			continue
		var post := light.get_parent() as TorchPost3D
		if post != null and not post.is_burning():
			continue
		if WorldCoords3D.distance_xz(light.global_position, pos) <= float(light.get_meta(NightLight3D.META_RADIUS, 0.0)):
			return true
	for m in get_nodes_in_group("mercenaries_3d"):
		if m.get("alive") != false and WorldCoords3D.distance_xz(m.global_position, pos) <= NightLight3D.CARRY_RADIUS:
			return true
	return false


func _old_nearest(pos: Vector3, limit: float, skip: Dictionary) -> Node3D:
	var best: Node3D = null
	for node in SiegeTarget3D.candidates(self):
		var d := SiegeTarget3D.distance(node, pos)
		if d <= limit and not skip.has(node.get_instance_id()):
			limit = d
			best = node
	return best


## 마을 안팎 600곳에서 두 방식을 견준다.
func _compare(label: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var spots: Array = get_nodes_in_group(NightLight3D.LIGHT_GROUP) + SiegeTarget3D.candidates(self)
	var lit := 0
	var found := 0
	var wrong := 0
	for i in 600:
		var pos: Vector3 = spots[i % spots.size()].global_position + Vector3(rng.randf_range(-20, 20), 0, rng.randf_range(-20, 20))
		var a := NightLight3D.lit_at(self, pos)
		wrong += int(a != _old_lit(pos))
		lit += int(a)
		var skip := {}
		var near := SiegeTarget3D.nearest(self, pos, 12.0, skip)
		wrong += int(near != _old_nearest(pos, 12.0, skip))
		if near != null:   # 못 가는 곳으로 적어 둔 대상은 건너뛴다
			found += 1
			skip[near.get_instance_id()] = true
			wrong += int(SiegeTarget3D.nearest(self, pos, 12.0, skip) != _old_nearest(pos, 12.0, skip))
	_check(wrong == 0, "%s: 옛 방식과 같다(다른 곳 %d)" % [label, wrong])
	_check(lit > 20 and lit < 580 and found > 20, "%s: 밝은 곳 %d, 대상 있는 곳 %d" % [label, lit, found])


func _run() -> void:
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 30:
		await physics_frame
	time._phase = time.Phase.NIGHT
	time._elapsed = time.get_phase_duration() * 0.5
	for i in 5:
		await physics_frame
	var lights := get_nodes_in_group(NightLight3D.LIGHT_GROUP)
	for l in lights:   # 저녁 신호 없이 시각만 옮겼으므로 직접 켠다
		l.show()
	_compare("밤")
	for i in lights.size():
		if i % 2 == 0:
			lights[i].hide()
	_compare("같은 틱에 불빛 절반이 꺼진 뒤")
	lights[1].free()
	var gone: Node3D = SiegeTarget3D.candidates(self)[0]
	gone.free()
	_compare("같은 틱에 불빛과 건물이 없어진 뒤")
	print("BATTLE_SCAN_RESULT=%s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	quit(0 if failures == 0 else 1)
