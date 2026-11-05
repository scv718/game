extends RefCounted
class_name WorkerSprite3D

## 주민 일꾼 도트 스프라이트(2026-11-05, PixelLab: 벌목꾼·광부). 시트: 8행(방향) × [대기 1 + 걷기 N + 작업 M] 칸.
## 시트와 칸 정보는 tools/art/build_worker_sheets.py가 assets/production/ai_workers/<look>.png/.json으로 만든다.
## 작업 중(벌목 GATHER / 채광 MINE)에는 작업 모션을 반복, 이동 중에는 걷기, 아니면 대기.

const SHEET_DIR := "res://assets/production/ai_workers/"
const DIRS := ["south", "south-east", "east", "north-east", "north", "north-west", "west", "south-west"]
const WALK_FPS := 8.0
const WORK_FPS := 9.0
const PIXEL_SIZE := 0.1
const MOVE_THRESHOLD := 0.05


static func has_look(look: String) -> bool:
	return ResourceLoader.exists(SHEET_DIR + look + ".png") and FileAccess.file_exists(SHEET_DIR + look + ".json")


static func attach(visual: Node3D, look: String) -> AnimatedSprite3D:
	if visual == null or not has_look(look):
		return null
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHEET_DIR + look + ".json"))
	var sheet := load(SHEET_DIR + look + ".png") as Texture2D
	var cell := int(info.cell)
	var walk_n := int(info.walk_frames)
	var work_n := int(info.work_frames)
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	for r in DIRS.size():
		var idle := StringName("idle_" + DIRS[r])
		frames.add_animation(idle)
		frames.add_frame(idle, _cell(sheet, cell, 0, r))
		var walk := StringName("walk_" + DIRS[r])
		frames.add_animation(walk)
		frames.set_animation_speed(walk, WALK_FPS)
		for c in walk_n:
			frames.add_frame(walk, _cell(sheet, cell, 1 + c, r))
		var work := StringName("work_" + DIRS[r])
		frames.add_animation(work)
		frames.set_animation_speed(work, WORK_FPS)
		for c in work_n:
			frames.add_frame(work, _cell(sheet, cell, 1 + walk_n + c, r))
		if work_n == 0:
			frames.add_frame(work, _cell(sheet, cell, 0, r))
	var pivot := Node3D.new()
	pivot.name = ActorModel3D.PIVOT_NAME
	visual.add_child(pivot)
	var sprite := AnimatedSprite3D.new()
	sprite.name = "WorkerSprite"
	sprite.sprite_frames = frames
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = false
	sprite.centered = false
	sprite.offset = Vector2(-cell / 2.0, -float(info.feet))
	sprite.pixel_size = PIXEL_SIZE
	sprite.animation = &"idle_south"
	pivot.add_child(sprite)
	return sprite


static func _cell(sheet: Texture2D, cell: int, col: int, row: int) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(col * cell, row * cell, cell, cell)
	return atlas


static func update(sprite: AnimatedSprite3D, facing: Vector3, speed: float, working: bool) -> void:
	if sprite == null:
		return
	var kind := "work_" if working else ("walk_" if speed > MOVE_THRESHOLD else "idle_")
	var anim := StringName(kind + MercSprite3D.dir_name(facing))
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)
