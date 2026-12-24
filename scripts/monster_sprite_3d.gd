extends RefCounted
class_name MonsterSprite3D

## PixelLab 몬스터 8방향 스프라이트. 시트 한 장 = 8행(방향) x 7열(대기 1 + 걷기 6).
## 칸 크기는 몬스터마다 달라 시트 높이 / 8이다(일반 64, 정예 96, 보스 128~256). 그림 1픽셀 = PIXEL_SIZE m.
## 카메라를 정면으로 보는 BILLBOARD_ENABLED를 쓴다(FIXED_Y는 내려다보는 카메라에서 세로가 눌린다).

const SHEET_DIR := "res://assets/production/ai_monsters/sprites/"
const ATTACK_DIR := "res://assets/production/ai_monsters/attacks/"
const ATTACK_FRAMES := 7
const ATTACK_DURATION := 0.7
## id: [등급, 칸 아래 발 여백(px)]
const LOOKS := {
	"goblin_warrior": ["common", 9],
	"goblin_archer": ["common", 8],
	"wolf": ["common", 8],
	"giant_spider": ["common", 7],
	"corrupted_slime": ["common", 10],
	"skeleton_warrior": ["common", 8],
	"orc_shieldbearer": ["common", 8],
	"ghoul": ["common", 8],
	# 2026-12-06 새 몬스터(종족 + 부패, PixelLab monsters_20261206)
	"lizardman_spearman": ["common", 9],
	"lizardman_javelin": ["common", 8],
	"rotten_lizardman": ["common", 11],
	"imp": ["common", 10],
	"flame_imp": ["common", 9],
	"rotten_imp": ["common", 9],
	"dire_boar": ["common", 7],
	"parasite_hound": ["common", 6],
	# 2026-12-06 2차(ChatGPT 라인업 중 새 기능 없이 들어가는 9종)
	"dead_kobold": ["common", 8],
	"rot_beetle": ["common", 8],
	"hollow_armor": ["common", 9],
	"starved_gnoll": ["common", 11],
	"rift_stalker": ["common", 8],
	# 2026-12-09 3차(라인업 중 새 기능 몬스터: 교란병·지원병, MonsterRoles3D)
	"wandering_wraith": ["common", 5],
	"the_watcher": ["common", 9],
	"giant_troll": ["elite", 12],
	"rotten_minotaur": ["elite", 11],
	"wallbreaker": ["elite", 14],
	"headless_knight": ["elite", 1],
	"lizardman_warlord": ["elite", 10],
	"rift_gargoyle": ["elite", 8],
	"funeral_bellkeeper": ["elite", 9],
	"ragged_flesh_golem": ["boss", 4],
	"crawling_flesh_mass": ["boss", 46],
}
const ROWS := 8
const WALK_FRAMES := 6
const WALK_FPS := 10.0
const PIXEL_SIZE := 0.125 * WorldCoords3D.ACTOR_SCALE
## 2026-11-24 사용자: "몬스터가 너무 작은 것 같다" → 등급별로 크게 그린다(판정·충돌 크기는 그대로, 그림만).
## 일반 64px 칸은 1.4배, 정예 96px는 1.2배, 보스는 이미 커서 그대로.
const TIER_SCALE := {"common": 1.4, "elite": 1.2, "boss": 1.0}
const MOVE_THRESHOLD := 0.05


static func sheet_path(look: String) -> String:
	return SHEET_DIR + look + ".png"


static func has_look(look: String) -> bool:
	return LOOKS.has(look) and ResourceLoader.exists(sheet_path(look))


static var _pools := {}   # 시트는 실행 중에 바뀌지 않으므로 등급마다 한 번만 찾는다(돌려준 배열은 고치지 않는다)


## 등급별로 시트가 실제 있는 id 목록(정렬됨). 습격 spawner가 일반 등급에서 고른다.
static func pool(tier: String) -> Array[String]:
	if _pools.has(tier):
		return _pools[tier]
	var out: Array[String] = []
	for id in LOOKS:
		if LOOKS[id][0] == tier and has_look(id):
			out.append(id)
	out.sort()
	_pools[tier] = out
	return out


## visual 아래에 스프라이트를 붙이고 body_mesh를 숨긴다. 시트가 없으면 null(캡슐 유지).
static func attach(visual: Node3D, body_mesh: MeshInstance3D, look: String) -> AnimatedSprite3D:
	if visual == null or not has_look(look):
		return null
	var sheet := load(sheet_path(look)) as Texture2D
	if sheet == null:
		return null
	var cell := sheet.get_height() / ROWS
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	for r in MercSprite3D.DIRS.size():
		var idle := StringName("idle_" + MercSprite3D.DIRS[r])
		frames.add_animation(idle)
		frames.add_frame(idle, _cell(sheet, cell, 0, r))
		var walk := StringName("walk_" + MercSprite3D.DIRS[r])
		frames.add_animation(walk)
		frames.set_animation_speed(walk, WALK_FPS)
		for c in WALK_FRAMES:
			frames.add_frame(walk, _cell(sheet, cell, c + 1, r))
		var attack_path: String = ATTACK_DIR + look + "/" + MercSprite3D.DIRS[r].replace("west", "east") + ".png"
		if ResourceLoader.exists(attack_path):
			var attack_sheet := load(attack_path) as Texture2D
			if attack_sheet != null and attack_sheet.get_height() == cell and attack_sheet.get_width() == cell * ATTACK_FRAMES:
				var attack := StringName("attack_" + MercSprite3D.DIRS[r])
				frames.add_animation(attack)
				frames.set_animation_loop(attack, false)
				frames.set_animation_speed(attack, ATTACK_FRAMES / ATTACK_DURATION)
				for c in ATTACK_FRAMES:
					frames.add_frame(attack, _cell(attack_sheet, cell, c, 0))
	var pivot := Node3D.new()
	pivot.name = ActorModel3D.PIVOT_NAME
	visual.add_child(pivot)
	var sprite := AnimatedSprite3D.new()
	sprite.name = "MonsterSprite"
	sprite.sprite_frames = frames
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = false
	sprite.centered = false
	sprite.offset = Vector2(-cell / 2.0, -float(LOOKS[look][1]))
	sprite.pixel_size = PIXEL_SIZE * float(TIER_SCALE.get(str(LOOKS[look][0]), 1.0))
	sprite.animation = &"idle_south"
	pivot.add_child(sprite)
	if body_mesh != null:
		body_mesh.visible = false
	return sprite


static func _cell(sheet: Texture2D, cell: int, col: int, row: int) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(col * cell, row * cell, cell, cell)
	return atlas


## 이동 속도에 따라 바라보는 방향의 걷기나 대기를 재생한다.
static func update(sprite: AnimatedSprite3D, facing: Vector3, speed: float) -> void:
	if sprite == null:
		return
	if String(sprite.animation).begins_with("attack_") and sprite.is_playing():
		return
	sprite.flip_h = false
	var anim := StringName(("walk_" if speed > MOVE_THRESHOLD else "idle_") + MercSprite3D.dir_name(facing))
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)


static func play_attack(sprite: AnimatedSprite3D, facing: Vector3, interval: float = 1.0) -> bool:
	if sprite == null:
		return false
	var direction := MercSprite3D.dir_name(facing)
	var animation := StringName("attack_" + direction)
	if not sprite.sprite_frames.has_animation(animation):
		return false
	sprite.sprite_frames.set_animation_speed(animation, ATTACK_FRAMES / maxf(0.05, minf(interval, ATTACK_DURATION)))
	sprite.flip_h = direction.contains("west")
	sprite.stop()
	sprite.play(animation)
	return true


## 피격 번쩍임: 스프라이트 색만 바꾼다.
static func set_flash(sprite: AnimatedSprite3D, on: bool) -> void:
	if sprite != null:
		sprite.modulate = Color(1.0, 0.35, 0.3) if on else Color.WHITE
