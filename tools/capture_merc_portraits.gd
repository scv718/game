extends SceneTree

## 3D 용병 얼굴을 찍어 res://ui/portraits/<외형>.png로 저장한다(HUD 초상, 2026-12-22). 헤드리스 불가.
## 사용: Godot --audio-driver Dummy --path . -s res://tools/capture_merc_portraits.gd [-- 외형 ...]  새 3D 용병이 생기면 다시 돌린다.

const SIZE := 192


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(SIZE, SIZE)
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.far = 300.0
	view.add_child(cam)
	cam.current = true
	cam.basis = Basis.from_euler(Vector3(deg_to_rad(-24.0), 0, 0))
	cam.size = MercModel3D.HEIGHT * 0.5
	var looks: Array = Array(OS.get_cmdline_user_args())
	if looks.is_empty():
		looks = MercModel3D._load_rigs().keys()
	for look in looks:
		var visual := Node3D.new()
		view.add_child(visual)
		visual.rotation.y = deg_to_rad(158.0)
		var model := MercModel3D.attach(visual, null, look)
		if model == null:
			print("PORTRAIT_SKIP ", look)
			visual.queue_free()
			continue
		for i in 8:
			await process_frame
		for held in [model.shield_hand, model.offhand_hand]:   # 방패가 얼굴을 가린다
			if held != null:
				held.hide()
		var bone := model._skel.find_bone("Head")
		var head := model._skel.global_transform * model._skel.get_bone_global_pose(bone).origin if bone >= 0 else Vector3(0, MercModel3D.HEIGHT * 0.74, 0)
		cam.position = head + cam.basis.y * MercModel3D.HEIGHT * 0.1 + cam.basis.z * 60.0
		await process_frame
		await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png("res://ui/portraits/%s.png" % look)
		print("PORTRAIT ", look, " bone=", bone)
		visual.queue_free()
		await process_frame
	quit(0)
