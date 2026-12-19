extends SceneTree

## 2026-12-07 냉기탄·서리 분출 확인: 적 무리 옆에서 쓰고 0.15·0.4·0.9초에 찍는다(서리 분출 = 도트풍 3D 결정).
## 실행: godot --path . --audio-driver Dummy -s tools/capture_frost_burst.gd -- <출력 폴더> [스킬 id,스킬 id]
const DEFAULT_SKILLS := ["i_bolt", "i_burst"]
const TIMES := [24, 46, 52, 66, 90]  # 1/60초 단위(0.4·0.77·0.87·1.1·1.5초)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if not args.is_empty() else "D:/game-art/frost_burst_capture"
	var skills: Array = Array(args[1].split(",")) if args.size() > 1 else DEFAULT_SKILLS
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 60:
		await process_frame
	if args.size() > 2 and args[2] == "smooth":  # 도트 없는 화면 시험: 픽셀 카메라 끔 + 글로우 + 매끈한 이펙트
		for pv in get_nodes_in_group("pixel_view_3d"):
			pv.set_enabled(false)
		for we in main.find_children("*", "WorldEnvironment", true, false):
			var env: Environment = we.environment
			env.glow_enabled = true
			env.glow_intensity = 0.9
			env.glow_bloom = 0.05
			env.glow_hdr_threshold = 1.0
		load("res://scripts/smooth_vfx_3d.gd").enabled = true
	var origin := Vector3(-75, 0, 44)
	var cam: Node = main.get_node("CameraController3D")
	# 두 바퀴 돈다: 첫 바퀴의 셰이더 컴파일 멈춤이 캡처 타이밍을 밀지 않게, 둘째 바퀴 그림이 남는다.
	for sid in skills + skills:
		var foes: Array = []
		for i in 8:
			var e: Node3D = (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate()
			main.add_child(e)
			var a := TAU * i / 8.0
			e.global_position = origin + Vector3(cos(a), 0, sin(a)) * (2.2 + (i % 2) * 1.6) + Vector3(0.5, 0, 0)
			ElementSkills3D.stun(e, 60.0)
			e.max_hp = 99999
			e.current_hp = 99999
			foes.append(e)
		for i in 90:
			await process_frame
		cam.focus_area(origin, Vector2(16, 10))
		for ui in get_nodes_in_group("tavern_interior_ui"):  # 주점 창이 저절로 열려 전장을 가리는 경우가 있다
			ui.close()
		for i in 10:
			await process_frame
		print(sid, " hits=", ElementSkills3D.cast(ElementSkills3D.SKILLS[sid], origin, 50, 15.0, main))
		var done := 0
		for t in TIMES:
			await create_timer((t - done) / 60.0).timeout  # 프레임 수가 아니라 게임 시간으로 기다린다(프레임이 빨리 돌면 어긋났다)
			done = t
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%02d.png" % [out, sid, t])
		for e in foes:
			e.queue_free()
		await create_timer(5.0).timeout
	quit(0)
