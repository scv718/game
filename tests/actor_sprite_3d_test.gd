extends SceneTree

## ActorSprite3D의 sheet 분할, 피벗 연결, 렌더 설정, 이동 애니메이션·방향·flash 회귀 테스트.

const ActorSprite = preload("res://scripts/actor_sprite_3d.gd")
const FRAME_SIZE := Vector2i(16, 24)

var _failed := false
var _passed := 0
var _failures := 0
var _f := 0


func _check(cond: bool, msg: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + msg)
	if cond:
		_passed += 1
	else:
		_failed = true
		_failures += 1


func _process(_d: float) -> bool:
	_f += 1
	if _f == 1:
		_run()
		print("ACTOR_SPRITE_RESULT=%s PASS=%d FAIL=%d" % [
			"PASS" if not _failed else "FAIL", _passed, _failures])
		quit(1 if _failed else 0)
		return true
	return false


func _run() -> void:
	var visual := Node3D.new()
	var body_mesh := MeshInstance3D.new()
	body_mesh.name = "BodyVisual"
	visual.add_child(body_mesh)
	root.add_child(visual)
	var camera := Camera3D.new()
	root.add_child(camera)
	var sprite := ActorSprite.attach_sprite(visual, body_mesh, _make_sheet(), FRAME_SIZE,
		{"idle": [0, 1], "walk": [2, 3]})
	_check(sprite != null, "sprite created")
	if sprite == null:
		visual.free()
		camera.free()
		return

	var pivot := visual.get_node_or_null(ActorModel3D.PIVOT_NAME)
	_check(pivot != null and sprite.get_parent() == pivot, "sprite attached under ActorModel3D pivot")
	_check(not body_mesh.visible, "body mesh hidden")
	_check(is_equal_approx(sprite.pixel_size, ActorSprite.PIXEL_SIZE), "pixel_size is 0.125")
	_check(sprite.billboard == BaseMaterial3D.BILLBOARD_ENABLED, "fixed-Y billboard enabled")
	_check(sprite.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST, "nearest texture filter")
	_check(sprite.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD, "alpha discard enabled")
	_check(not sprite.shaded, "sprite is unshaded")
	_check(not sprite.centered, "sprite uses explicit bottom-center offset")
	_check(sprite.offset == Vector2(-8.0, 0.0), "sprite bottom-center is at actor origin")

	_check(sprite.sprite_frames.has_animation("idle"), "idle animation exists")
	_check(sprite.sprite_frames.get_frame_count("idle") == 2, "idle has two frames")
	_check(sprite.sprite_frames.has_animation("walk"), "walk animation exists")
	_check(sprite.sprite_frames.get_frame_count("walk") == 2, "walk has two frames")
	var last_frame := sprite.sprite_frames.get_frame_texture("walk", 1) as AtlasTexture
	_check(last_frame != null and last_frame.region == Rect2(48, 0, 16, 24),
		"frame indices map to horizontal atlas regions")

	ActorSprite.update_sprite(sprite, Vector3.ZERO, camera)
	_check(sprite.animation == &"idle" and sprite.is_playing(), "stopped: idle plays")
	ActorSprite.update_sprite(sprite, Vector3.RIGHT, camera)
	_check(sprite.animation == &"walk" and sprite.is_playing(), "moving: walk plays")
	_check(not sprite.flip_h, "positive screen-x movement faces right")
	ActorSprite.update_sprite(sprite, Vector3.LEFT, camera)
	_check(sprite.animation == &"walk", "negative screen-x movement keeps walk playing")
	_check(sprite.flip_h, "negative screen-x movement faces left")
	ActorSprite.update_sprite(sprite, Vector3.ZERO, camera)
	_check(sprite.animation == &"idle" and sprite.is_playing(), "stopping switches to idle")
	_check(sprite.flip_h, "last facing persists when stopped")

	ActorSprite.set_flash(sprite, true)
	_check(sprite.modulate == Color(1, 0.35, 0.3), "hit flash applies tint")
	ActorSprite.set_flash(sprite, false)
	_check(sprite.modulate == Color.WHITE, "hit flash restores white modulate")

	visual.free()
	camera.free()


func _make_sheet() -> ImageTexture:
	var image := Image.create(FRAME_SIZE.x * 4, FRAME_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for i in 4:
		image.fill_rect(Rect2i(i * FRAME_SIZE.x, 0, FRAME_SIZE.x, FRAME_SIZE.y),
			Color(0.2 + i * 0.15, 0.4, 0.8, 1.0))
	return ImageTexture.create_from_image(image)
