extends SceneTree

const OUTPUT := "D:/game-art/building_damage_20261104"
var scene: Node3D
var camera: Camera3D
var overlay: Control

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1920, 1280)
	DisplayServer.window_set_size(root.size)
	scene = Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("201e27")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("cac3db")
	environment.environment.ambient_light_energy = 0.65
	scene.add_child(environment)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, -30, 0)
	light.light_energy = 1.2
	scene.add_child(light)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 55
	scene.add_child(camera)
	camera.position = Vector3(27, 65, 75)
	camera.look_at(Vector3(27, 0, 24))
	var layer := CanvasLayer.new()
	scene.add_child(layer)
	overlay = Control.new()
	overlay.theme = preload("res://scripts/command_theme.gd").create()
	layer.add_child(overlay)
	var families := ["wall", "gate", "keep", "tavern", "inn", "grocery", "equipment", "lumberyard", "quarry", "farm"]
	for page in 2:
		var models := Node3D.new()
		scene.add_child(models)
		for child in overlay.get_children():
			child.free()
		_label("BLENDER · 파손 모델 실물 검수   /   %d" % (page + 1), Vector2(28, 18), 23)
		for col in 4:
			_label(["100% · 정상", "70% · 부분 파손", "30% · 심각한 파손", "0% · 잔해"][col], Vector2(250 + col * 420, 64), 19)
		for row in 5:
			var family: String = families[page * 5 + row]
			var reference: Node3D = load("res://assets/production/damage_states/%s_100.glb" % family).instantiate()
			models.add_child(reference)
			var bounds := _bounds(reference, reference)
			var scale_value := minf(12 / maxf(bounds.size.x, .1), minf(7 / maxf(bounds.size.y, .1), 8 / maxf(bounds.size.z, .1)))
			for col in 4:
				var state: int = [100, 70, 30, 0][col]
				var model := reference if col == 0 else load("res://assets/production/damage_states/%s_%d.glb" % [family, state]).instantiate() as Node3D
				if col != 0:
					models.add_child(model)
				model.scale = Vector3.ONE * scale_value
				model.position = Vector3(col * 18, 0, row * 12) - Vector3(bounds.position.x + bounds.size.x / 2, bounds.position.y, bounds.position.z + bounds.size.z / 2) * scale_value
				BuildingDressing3D._toon_no_shadow(model)
			_label(family, camera.unproject_position(Vector3(-9, 0, row * 12)) + Vector2(-30, 0), 16)
		for i in 12:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OUTPUT + "/damage_gallery_%d.png" % (page + 1))
		models.free()
	print("DAMAGE_GALLERY_RESULT=CAPTURED")
	quit()

func _label(text: String, point: Vector2, font_size: int) -> void:
	var label := Label.new()
	label.text = text
	label.position = point
	label.add_theme_font_size_override("font_size", font_size)
	overlay.add_child(label)

func _bounds(node: Node, model: Node3D) -> AABB:
	var result := AABB()
	if node is MeshInstance3D and node.mesh != null:
		result = (model.global_transform.affine_inverse() * node.global_transform) * node.mesh.get_aabb()
	for child in node.get_children():
		var child_bounds := _bounds(child, model)
		if child_bounds.size != Vector3.ZERO:
			result = child_bounds if result.size == Vector3.ZERO else result.merge(child_bounds)
	return result
