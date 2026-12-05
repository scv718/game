extends SceneTree

## 주민 걷기 확인 캡처(2026-12-02): 남쪽으로 걷는 주민을 확대해 찍고, 이동 방향과 재생 중인 애니메이션을 적는다.

const OUT := "D:/game-art/mercs_ai/pixellab/south_walk_fix_20261202/ingame"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 120:
		await physics_frame
	var life: Node = null
	for n in main.find_children("*", "", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("villager_life_3d.gd"):
			life = n
	print("villagers=", life.villagers.size() if life else -1)
	var camera := main.get_node("CameraController3D")
	var shots := 0
	var last := {}
	for i in 1800:
		await physics_frame
		for v in life.villagers:
			if not is_instance_valid(v.node) or v.sprite == null:
				continue
			var p: Vector3 = v.node.global_position
			var d: Vector3 = p - last.get(v, p)
			last[v] = p
			if shots < 6 and d.length() > 0.01 and d.z > absf(d.x) * 2.0 and String(v.sprite.animation).begins_with("walk_"):
				camera.focus_area(p, Vector2(6, 3.5))
				for k in 3:
					await physics_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/res_new_%d.png" % [OUT, shots])
				print("SHOT ", shots, " anim=", v.sprite.animation, " move=", d.normalized(), " look=", v.sprite.sprite_frames.resource_name)
				shots += 1
				for k in 20:
					await physics_frame
				break
		if shots >= 6:
			break
	print("CAPTURE_DONE ", shots)
	quit(0)
