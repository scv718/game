extends SceneTree

## 2026-11-22 사용자: 목책이 부서지는 게 안 보임 / 목책·성벽·성문을 누르면 HP가 보이게 / 목책 가시성.
## 목책 외형(두 줄 말뚝·가로대·흙둑·말뚝 끝), 피해 연출(기울기·무너짐·수리 복구), 체력 바·마우스 설명·낮 클릭 창.

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print(("PASS: " if condition else "FAIL: ") + message)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _visuals(piece: Node) -> Array:
	return piece.get_children().filter(func(c): return c.has_meta("wall_visual"))


func _click(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion)
	await _frames(2)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		root.push_input(click)
		await process_frame


func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	var world := get_first_node_in_group("world3d")
	var parent := world.find_child("TownWall3D", true, false)
	var piece := TownWall3D.make_segment(TownBuilder3D.WALL_STYLE, FortressLayout3D.BUILDING_SCALE, TownBuilder3D.WALL_LENGTH)
	piece.set_meta(SiegeTarget3D.META_PLAYER_WALL, true)
	parent.add_child(piece)
	piece.global_transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(-112, 0, 6))
	await _frames(2)

	# 외형
	# 2026-12-11: 말뚝·가로대·흙둑·말뚝 끝이 메시 하나(TownWall3D.palisade_mesh)로 바뀌었다.
	var look: Array = _visuals(piece).filter(func(c): return c.has_meta("palisade_key"))
	_check(look.size() == 1 and (look[0] as MeshInstance3D).mesh.get_surface_count() == 2, "a palisade has its stake/rail/berm mesh with glowing tips (%d parts)" % _visuals(piece).size())
	var cs: CollisionShape3D = piece.get_children().filter(func(c): return c is CollisionShape3D)[0]
	_check(is_equal_approx((cs.shape as BoxShape3D).size.z, float(TownWall3D.STYLES["palisade"]["thick"]) * FortressLayout3D.BUILDING_SCALE), "collision thickness is unchanged")

	# 피해 연출
	var first: Node3D = _visuals(piece)[0]
	var base := first.transform
	SiegeTarget3D.damage(piece, int(SiegeTarget3D.max_hp(piece) * 0.6))
	await _frames(12)
	_check(not first.transform.basis.is_equal_approx(base.basis) and first.transform.origin.y < base.origin.y, "a damaged palisade leans and sags")
	var lean_hurt := absf(first.transform.basis.get_euler().x)
	SiegeTarget3D.damage(piece, 99999)
	await _frames(12)
	_check(SiegeTarget3D.is_destroyed(piece) and absf(first.transform.basis.get_euler().x) > lean_hurt + 0.3, "a destroyed palisade falls over")
	root.get_node("VillageResources").add("wood", 500)
	root.get_node("VillageResources").add("stone", 500)
	SiegeTarget3D.repair(piece)
	await _frames(2)
	var restored := first.transform.basis.is_equal_approx(base.basis) if SiegeTarget3D.current_hp(piece) >= SiegeTarget3D.max_hp(piece) else absf(first.transform.basis.get_euler().x) < lean_hurt + 0.01
	_check(not SiegeTarget3D.is_destroyed(piece) and restored, "repairing stands it back up")

	# 체력 바·마우스 설명
	var hud := get_first_node_in_group("command_hud_3d")
	var health: StructureHealth3D = hud.hud.get_node_or_null("StructureHealth")
	_check(health != null, "the HUD has a structure health overlay")
	# 카메라가 보는 화면 가운데 땅으로 목책을 옮겨 잰다(카메라 이동 없이)
	var cam := root.get_viewport().get_camera_3d()
	var o := cam.global_position
	var dirv := -cam.global_transform.basis.z
	var ground := o + dirv * (-o.y / dirv.y) if absf(dirv.y) > 0.01 else Vector3(o.x, 0, o.z)
	piece.global_position = Vector3(ground.x, 0, ground.z)
	await _frames(3)
	SiegeTarget3D.damage(piece, 30)
	var h := float(TownWall3D.STYLES["palisade"]["wall_h"]) * FortressLayout3D.BUILDING_SCALE
	var mid := cam.unproject_position(piece.global_position + Vector3.UP * h * 0.5)
	var bars := health.scan(mid)
	# 화면 투영(마우스 올리기·체력 바 위치)은 실제 카메라가 있어야 한다. -s 테스트에서는 카메라 스크립트가
	# 컴파일 순서 문제로 준비되지 않을 수 있어(카메라가 원점) tools/capture_palisade_look.gd에서 확인한다.
	if not cam.is_position_behind(piece.global_position) and cam.global_position.length() > 1.0:
		_check(health.hovered == piece, "hovering the palisade picks it (%s)" % [health.hovered])
		_check(bars.any(func(b): return absf(b[1] - StructureHealth3D.ratio_of(piece)) < 0.001), "a damaged palisade gets a health bar")
	_check(StructureHealth3D.name_of(piece) == "목책", "it is named 목책")
	var full_walls := get_nodes_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP).filter(func(w): return w != piece and StructureHealth3D.ratio_of(w) >= 0.999 and not SiegeTarget3D.is_destroyed(w))
	_check(bars.size() <= get_nodes_in_group(SiegeTarget3D.WALL_SEGMENT_GROUP).size() - full_walls.size() + get_nodes_in_group("gates_3d").size(), "undamaged walls show no bar")
	var gate: Gate3D = get_nodes_in_group("gates_3d")[0]
	gate.set_closed()
	gate.take_damage(50)
	_check(StructureHealth3D.ratio_of(gate) < 1.0 and not StructureHealth3D.is_down(gate) and StructureHealth3D.name_of(gate).ends_with("문"), "gate health and name are readable (%s %.2f)" % [StructureHealth3D.name_of(gate), StructureHealth3D.ratio_of(gate)])

	hud._event("성벽 아래 알림", true)
	hud._refresh()
	await _frames(4)
	var alert: Rect2 = hud.events.get_global_rect()
	var label := health._tooltip_rect(alert.position - Vector2(20, 16), Vector2(160, 64))
	_check(hud.tags.marks.z_index < health.z_index, "health values stay above squad flags")
	_check(alert.has_area() and label.has_area() and not label.intersects(alert), "wall tooltip avoids the event log")
	_check(not health._tooltip_rect(hud.dock.get_global_rect().get_center(), Vector2(160, 64)).has_area(), "the command bar hides underlying wall tooltips")

	# 같은 위치에서 원정 편성창이 클릭을 받고, 닫은 뒤에만 목책이 선택된다.
	var expedition := get_first_node_in_group("expedition_ui")
	expedition.open()
	await _frames(4)
	_check(not health._tooltip_rect(mid, Vector2(160, 64)).has_area(), "opening an expedition hides wall tooltips")
	await _click(mid)
	_check(expedition.is_open() and hud.selected_building == null, "clicking expedition controls never selects a wall behind the panel")
	expedition.close()
	await _frames(3)
	await _click(mid)
	await _frames(3)
	_check(hud.selected_building == piece and hud.context_panel.visible, "clicking a palisade by day opens its repair window")
	print("STRUCTURE_HEALTH_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("STRUCTURE_HEALTH_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
