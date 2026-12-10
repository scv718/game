extends SceneTree

## 2026-12-11 목책 단계 외형: Lv1 목책(뾰족 말뚝 한 줄 + 가로대) → Lv2 강화 목책(두 줄·쇠 끝·버팀목) → Lv3 돌 성벽.
## 외형만 바뀌고 충돌·체력·저장 형식은 그대로인지, 파손 메시·저장 복원·건설 미리보기까지 확인한다.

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


func _look(piece: Node) -> MeshInstance3D:
	for c in piece.get_children():
		if c.has_meta("palisade_key"):
			return c
	return null


func _box(piece: Node) -> Vector3:
	for c in piece.get_children():
		if c is CollisionShape3D:
			return ((c as CollisionShape3D).shape as BoxShape3D).size
	return Vector3.ZERO


func _segment(parent: Node, pos: Vector3) -> StaticBody3D:
	var piece := TownWall3D.make_segment(TownBuilder3D.WALL_STYLE, FortressLayout3D.BUILDING_SCALE, TownBuilder3D.WALL_LENGTH)
	piece.set_meta(SiegeTarget3D.META_PLAYER_WALL, true)
	parent.add_child(piece)
	piece.global_position = pos
	return piece


func _run() -> void:
	root.get_node("GameTime").set_auto_advance(false)
	var res := root.get_node("VillageResources")
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)
	res.add("wood", 500)
	res.add("stone", 500)
	EngineerWorks3D.find(self).set_meta(EngineerWorks3D.META_LEVEL, 2)
	var parent: Node = get_first_node_in_group("world3d").find_child("TownWall3D", true, false)
	var st: Dictionary = TownWall3D.STYLES["palisade"]
	var s := FortressLayout3D.BUILDING_SCALE
	var box := Vector3(TownBuilder3D.WALL_LENGTH, float(st["wall_h"]) * s, float(st["thick"]) * s)

	# Lv1
	var a := _segment(parent, Vector3(-200, 0, -60))
	var b := _segment(parent, Vector3(-188, 0, -60))
	var lv1 := _look(a)
	_check(lv1 != null and not bool(lv1.get_meta("palisade_key")[1]), "a new palisade wears the Lv1 stake look")
	_check(lv1 != null and lv1.mesh.get_surface_count() == 2, "stakes/rails/berm + glowing tips are one mesh with two surfaces")
	_check(lv1 != null and _look(b).mesh == lv1.mesh, "segments of the same length share one cached mesh")
	_check(_box(a).is_equal_approx(box), "Lv1 collision box unchanged %s" % _box(a))
	var aabb1 := lv1.get_aabb()
	_check(absf(aabb1.position.z) * s <= box.z / 2.0 + 0.05 and absf(aabb1.end.z) * s <= box.z / 2.0 + 0.05, "Lv1 look stays inside the collision thickness")
	var lv1_verts: int = lv1.mesh.surface_get_array_len(0)
	var lv1_mesh: Mesh = lv1.mesh

	# Lv2 (강화) — 피해를 입은 채로 보강해도 피해 연출은 남는다
	SiegeTarget3D.damage(a, 20)
	_check(SiegeTarget3D.reinforce_wall(a), "reinforce (%s)" % SiegeTarget3D.reinforce_block(a))
	await _frames(2)
	var lv2 := _look(a)
	_check(lv2 != null and bool(lv2.get_meta("palisade_key")[1]) and lv2.mesh != lv1_mesh, "reinforcing swaps to the Lv2 look")
	_check(a.get_children().filter(func(c): return c.has_meta("wall_visual")).size() == 1, "the old look is removed (no stacked visuals)")
	_check(lv2.get_aabb().size.y > aabb1.size.y * 1.15, "Lv2 stands taller (%.2f vs %.2f)" % [lv2.get_aabb().size.y, aabb1.size.y])
	_check(lv2.mesh.surface_get_array_len(0) > lv1_verts * 1.5, "Lv2 has more parts: double row, braces, iron bands, stone footing")
	_check(absf(lv2.get_aabb().position.z) * s <= box.z / 2.0 + 0.05 and absf(lv2.get_aabb().end.z) * s <= box.z / 2.0 + 0.05, "Lv2 look stays inside the collision thickness")
	_check(_box(a).is_equal_approx(box), "Lv2 collision box unchanged (pathing untouched)")
	_check(not lv2.transform.basis.is_equal_approx(Basis.IDENTITY.scaled(Vector3.ONE * s)), "damage taken before reinforcing still shows (lean)")
	_check(SiegeTarget3D.max_hp(a) == SiegeTarget3D.REINFORCED_WALL_HP, "HP rules unchanged (300)")

	# 파손 메시: 절반 아래면 부러진 말뚝, 수리하면 원래대로
	var intact: Mesh = lv2.mesh
	SiegeTarget3D.damage(a, int(SiegeTarget3D.max_hp(a) * 0.6))
	_check(lv2.mesh != intact and lv2.mesh.surface_get_array_len(0) < intact.surface_get_array_len(0), "below half HP the look shows snapped stakes")
	SiegeTarget3D.damage(a, 99999)
	_check(SiegeTarget3D.is_destroyed(a) and _box(a) == Vector3.ZERO, "destroyed: falls and stops blocking")
	SiegeTarget3D.repair(a)
	await _frames(2)
	_check(not SiegeTarget3D.is_destroyed(a) and _box(a).is_equal_approx(box), "repair restores collision")
	if SiegeTarget3D.current_hp(a) >= SiegeTarget3D.max_hp(a) / 2:
		_check(lv2.mesh == intact, "repair restores the intact Lv2 look")

	# Lv3: 돌 성벽(기존 모델)
	var c := _segment(parent, Vector3(-200, 0, -30))
	c.set_meta(SiegeTarget3D.META_REINFORCED, true)
	TownWall3D.mark_reinforced(c)
	TownWall3D.restyle_segment(c, "fortress")
	_check(_look(c) == null and str(c.get_meta("wall_style")) == "fortress", "Lv3 stone wall drops the palisade look")
	_check(_box(c).z > box.z * 3.0, "Lv3 stone wall collision is the thick fortress box")

	# 저장 복원: 강화 여부·피해, 그리고 "reinforced" 키 없는 옛 저장
	var saver := get_first_node_in_group("save_game_3d")
	var xf := Transform3D(Basis.IDENTITY, Vector3(-176, 0, -30))
	var r2: Node3D = saver._rebuild({"type": "town_wall", "length": 12.0, "style": "palisade", "reinforced": true, "xf": xf})
	_check(r2 != null and _look(r2) != null and bool(_look(r2).get_meta("palisade_key")[1]), "a saved reinforced palisade loads with the Lv2 look")
	var old: Node3D = saver._rebuild({"type": "town_wall", "length": 12.0, "style": "palisade", "xf": xf})
	_check(old != null and _look(old) != null and not bool(_look(old).get_meta("palisade_key")[1]), "an old save entry (no 'reinforced' key) loads as Lv1")
	SaveGame3D._set_siege_hp(r2, 100, SiegeTarget3D.REINFORCED_WALL_HP)
	_check(_look(r2).mesh == TownWall3D.palisade_mesh(TownBuilder3D.WALL_LENGTH / s, true, true), "a saved damaged palisade loads with the damaged look")

	# 건설 미리보기도 새 목책
	var builder: TownBuilder3D = get_first_node_in_group("town_builder_3d")
	builder.begin("town_wall")
	builder.update_preview(Vector3(-200, 0, 20))
	await _frames(2)
	var ghost: Node = builder._ghost_model
	_check(ghost != null and ghost.has_meta("palisade_key") and (ghost as MeshInstance3D).material_override != null, "the build preview shows the new palisade (blueprint)")
	builder.cancel()

	print("PALISADE_TIER_ASSERTIONS=%d/%d" % [checks - failures, checks])
	print("PALISADE_TIER_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
