extends RefCounted
class_name ActorSprite3D

## 용병·적 Actor에 붙이는 재사용 가능한 도트 스프라이트 외형.
## 3D 모델과 같은 피벗 이름을 쓰고 캡슐은 숨기기만 하므로 기존 Actor 계약을 바꾸지 않는다.
## BILLBOARD_ENABLED가 부모 Visual의 yaw와 무관하게 월드 Y를 유지한 채 칸메라를 향하게 한다.

const PIXEL_SIZE := 0.125
const MOVE_THRESHOLD := 0.05


## 가로 스트립 또는 행 우선 grid sheet의 frame index를 AtlasTexture 애니메이션으로 만든다.
static func attach_sprite(visual: Node3D, body_mesh: MeshInstance3D, sheet: Texture2D,
		frame_size: Vector2i, frames: Dictionary) -> AnimatedSprite3D:
	if visual == null or sheet == null or frame_size.x <= 0 or frame_size.y <= 0:
		return null
	var sprite_frames := SpriteFrames.new()
	sprite_frames.clear_all()
	var columns := maxi(1, sheet.get_width() / frame_size.x)
	var rows := maxi(1, sheet.get_height() / frame_size.y)
	for animation_name in frames:
		sprite_frames.add_animation(animation_name)
		sprite_frames.set_animation_loop(animation_name, true)
		for index in frames[animation_name]:
			var frame_index := int(index)
			if frame_index < 0 or frame_index >= columns * rows:
				continue
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(
				Vector2((frame_index % columns) * frame_size.x,
					(frame_index / columns) * frame_size.y),
				Vector2(frame_size))
			sprite_frames.add_frame(animation_name, atlas)

	var pivot := Node3D.new()
	pivot.name = ActorModel3D.PIVOT_NAME
	visual.add_child(pivot)
	var sprite := AnimatedSprite3D.new()
	sprite.name = "ActorSprite"
	sprite.sprite_frames = sprite_frames
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = false
	sprite.centered = false
	sprite.offset = Vector2(-float(frame_size.x) * 0.5, 0.0)
	sprite.pixel_size = PIXEL_SIZE
	pivot.add_child(sprite)
	if body_mesh != null:
		body_mesh.visible = false
	return sprite


## XZ 이동 속도로 idle/walk를 고르고, 칸메라 오른쪽 축 기준 이동 방향으로 좌우를 뒤집는다.
static func update_sprite(sprite: AnimatedSprite3D, velocity: Vector3, camera: Camera3D) -> void:
	if sprite == null:
		return
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	var animation := &"walk" if horizontal_speed > MOVE_THRESHOLD else &"idle"
	if sprite.sprite_frames != null and sprite.sprite_frames.has_animation(animation):
		if sprite.animation != animation or not sprite.is_playing():
			sprite.play(animation)
	if horizontal_speed <= MOVE_THRESHOLD or camera == null:
		return
	var screen_x := velocity.dot(camera.global_transform.basis.x)
	if absf(screen_x) > 0.0001:
		sprite.flip_h = screen_x < 0.0


## 피격 flash는 스프라이트 tint만 바꾸며, 해제하면 원래 흰색 곱셈 색으로 복원한다.
static func set_flash(sprite: AnimatedSprite3D, on: bool, color := Color(1, 0.35, 0.3)) -> void:
	if sprite == null:
		return
	sprite.modulate = color if on else Color.WHITE
