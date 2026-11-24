extends SceneTree

## 치료소·목욕탕 캡처(2026-11-24): 치료소 창, 목욕탕 창, 마을의 치료소·목욕탕 건물.

const OUT := "D:/game-art/care_20261124"


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String, frames: int = 20) -> void:
	for k in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OUT, name])
	print("SHOT ", name)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	time._elapsed = 40.0
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	var roster := root.get_node("MercenaryRoster")
	var care := root.get_node("VillageCare")
	root.get_node("VillageResources").add("wood", 20)
	var names := [["cap_kyle", "카일", MercenaryData.MercClass.SWORDSMAN], ["cap_yuna", "유나", MercenaryData.MercClass.MAGE], ["cap_erin", "에린", MercenaryData.MercClass.HEALER], ["cap_bian", "비앙", MercenaryData.MercClass.ARCHER], ["cap_zena", "제나", MercenaryData.MercClass.WARRIOR]]
	for x in names:
		var m := MercenaryData.new(x[0], x[1], x[2])
		m.max_hp = 160
		roster.add_mercenary(m)
	MercCare3D.set_hp(roster.get_mercenary("cap_kyle"), 52)
	MercCare3D.set_hp(roster.get_mercenary("cap_yuna"), 96)
	MercCare3D.set_hp(roster.get_mercenary("cap_zena"), 30)
	MercCare3D.set_hp(roster.get_mercenary("cap_bian"), 140)
	roster.get_mercenary("cap_erin").set_meta(MercCare3D.FATIGUE, 0.8)
	roster.get_mercenary("cap_bian").set_meta(MercCare3D.FATIGUE, 0.9)
	roster.get_mercenary("cap_yuna").set_meta(MercCare3D.FATIGUE, 0.85)
	care.put_in_bed("cap_zena")
	care.put_in_bed("cap_kyle")
	care.step(10.0)
	var ui := get_first_node_in_group("care_ui")
	ui.open_section("infirmary")
	await _shot("care_1_infirmary")
	care.start_bath("cap_erin")
	care.step(6.0)
	ui.open_section("bath")
	await _shot("care_2_bath")
	ui.close()
	var bath := MercCare3D.find(self, MercCare3D.BATHHOUSE)
	var inf := MercCare3D.find(self, MercCare3D.INFIRMARY)
	var mid: Vector3 = bath.global_position
	main.get_node("CameraController3D").focus_area(mid, Vector2(46, 26))
	await _shot("care_3_town", 60)
	print("CAPTURE_DONE")
	quit(0)
