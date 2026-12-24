extends SceneTree

## 3D 용병 전신을 찍어 res://ui/figures/<외형>.webp로 저장한다(내부 창, 2026-12-23). 헤드리스 불가.
## 사용: Godot --audio-driver Dummy --path . -s res://tools/capture_merc_figures.gd [-- 외형 ...]  새 3D 용병이 생기면 초상과 함께 다시 돌린다.

const SIZE := 1024
const TALL := 512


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
	cam.basis = Basis.from_euler(Vector3(deg_to_rad(-45), 0, 0))
	cam.size = MercModel3D.HEIGHT * 2.0
	cam.position = Vector3(0, MercModel3D.HEIGHT * 0.6, 0) + cam.basis.z * 60.0
	var looks: Array = Array(OS.get_cmdline_user_args())
	if looks.is_empty():
		looks = MercModel3D._load_rigs().keys()
	for look in looks:
		var visual := Node3D.new()
		view.add_child(visual)
		visual.rotation.y = deg_to_rad(158.0)
		var model := MercModel3D.attach(visual, null, look)
		if model == null:
			print("FIGURE_SKIP ", look)
			visual.queue_free()
			continue
		for i in 8:
			await process_frame
		var player: AnimationPlayer = model._player
		player.play(model._idle, 0.0)
		player.seek(player.get_animation(model._idle).length * 0.2, true)
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := view.get_texture().get_image()
		image = image.get_region(image.get_used_rect().grow(2))
		image.resize(roundi(image.get_width() * float(TALL) / image.get_height()), TALL, Image.INTERPOLATE_LANCZOS)
		image.save_webp("res://ui/figures/%s.webp" % look, true, 0.92)
		print("FIGURE ", look, " ", image.get_size())
		visual.queue_free()
		await process_frame
	quit(0)
