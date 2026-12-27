extends RefCounted
class_name MercSprite3D

## PixelLab 8방향 용병 스프라이트. 시트 한 장에 8방향(행)과 대기 1칸 + 공격 6칸 + 걷기 6칸(열)이 들어 있다.
## 그림은 카메라를 정면으로 본다(BILLBOARD_ENABLED). FIXED_Y는 내려다보는 카메라에서 세로가 눌린다.

const SHEET_DIR := "res://assets/production/ai_mercs/sheets/"
## 구형 저장에서 외형을 지정하지 않은 용병의 해시 순서를 보존한다.
const LEGACY_LOOKS := ["dusk_cartographer", "rustcloak_swordsman", "mothbound_scholar", "rose_sash_duelist", "night_courier",
	"mountain_warder", "field_alchemist", "rune_artificer", "crimson_berserker",
	"temple_healer", "battle_medic", "grove_herbalist", "fortress_guardian", "iron_vanguard",
	"greatstaff_mage", "shortwand_elven_mage", "crossbow_ranger", "dagger_shadow_scout", "polearm_lancer",
	"shield_bulwark",  # 2026-12-03 beastkin_archer(비앙)는 뺌. 예전 저장에 남은 비앙은 시트가 있어 그대로 보인다.
	# 2026-12-01 새 용병(2026-12-03 정면 다시 만들며 88칸 시트로 바뀜)
	"m1_bastard", "m2_veteran", "m3_knight", "f2_wanderer", "w2_spark_girl", "s2_tempest_witch", "f1_tsundere", "m1_lighter",
	"navy_musketeer",  # 2026-12-04 첫 레전더리(조총 사수, 궁수 직업)
	"moon_selene",  # 2026-12-06 레전더리 달 마법사(셀레나, 마법사 직업)
	"immortal_knight", "kardin_blade"]  # 2026-12-06 레전더리 전사 발테르(방어형)·카르딘(공격형, 가칭)
const MODEL_LOOKS := ["shadow_neb", "banner_harna", "eclipse_noxia", "feather_orbin"]
const LOOKS := LEGACY_LOOKS + MODEL_LOOKS
## 막기 칸(2026-11-30, 방패병): 시트 폭이 19칸이면 13칸부터 막기 6칸(0 유지 + 1~5 피격, 흰 효과). 맞을 때만 재생한다.
const BLOCK_COL := 13
const BLOCK_FRAMES := 6
const BLOCK_FPS := 12.0
## 시트 행 순서. 월드 +X = 동쪽(화면 오른쪽), +Z = 남쪽(화면 아래).
const DIRS := ["south", "south-east", "east", "north-east", "north", "north-west", "west", "south-west"]
const CELL := 88
const ATTACK_FRAMES := 6
const ATTACK_FPS := 14.0
const WALK_FRAMES := 6
const WALK_FPS := 10.0
## 칸 아래쪽 여백(px): 그림을 칸 가운데에 놓았을 때 발이 원점에 오도록 내린다.
const FEET_OFFSET := 20.0
const PIXEL_SIZE := 0.125 * WorldCoords3D.ACTOR_SCALE
const MOVE_THRESHOLD := 0.05


## 용병 id로 외형을 고른다(같은 용병은 항상 같은 외형).
## 고용 때 정해진 외형(주점 후보). 없으면 id 해시로 고른다.
static var assigned_looks := {}


static func assign_look(merc_id: String, look: String) -> void:
	assigned_looks[merc_id] = look


static func look_for(merc_id: String) -> String:
	if assigned_looks.has(merc_id):
		return assigned_looks[merc_id]
	# 새 게임 기본 병사는 일반 창병 외형으로 통일한다(MercenaryHireSync3D.STARTERS).
	if merc_id.begins_with("starter_"):
		return STARTER_LOOK
	return LEGACY_LOOKS[absi(hash(merc_id)) % LEGACY_LOOKS.size()]

const STARTER_LOOK := "polearm_lancer"


static func sheet_path(look: String) -> String:
	if look in MODEL_LOOKS:
		return "res://ui/portraits/" + look + ".png"
	return SHEET_DIR + look + ".png"


## 망령 시트(2026-11-17): 같은 외형에 보라 균열을 입힌 판. tools/art/make_ghost_sheets.py가 만든다.
const GHOST_DIR := "res://assets/production/ai_mercs/ghost/"


static func ghost_path(look: String) -> String:
	return GHOST_DIR + look + ".png"


## visual 아래에 스프라이트를 붙이고 body_mesh를 숨긴다. 시트가 없으면 null(캡슐 유지).
static func attach(visual: Node3D, body_mesh: MeshInstance3D, look: String, ghost := false) -> AnimatedSprite3D:
	if look in MODEL_LOOKS:
		return null  # 초상 이미지는 동작 시트가 아니다.
	var path := ghost_path(look) if ghost and ResourceLoader.exists(ghost_path(look)) else sheet_path(look)
	if visual == null or not ResourceLoader.exists(path):
		return null
	var sheet := load(path) as Texture2D
	var cell := cell_of(sheet)
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	for r in DIRS.size():
		var idle := StringName("idle_" + DIRS[r])
		frames.add_animation(idle)
		frames.add_frame(idle, _cell(sheet, 0, r, cell))
		var attack := StringName("attack_" + DIRS[r])
		frames.add_animation(attack)
		frames.set_animation_loop(attack, false)
		frames.set_animation_speed(attack, ATTACK_FPS)
		for c in ATTACK_FRAMES:
			frames.add_frame(attack, _cell(sheet, c + 1, r, cell))
		var walk := StringName("walk_" + DIRS[r])
		frames.add_animation(walk)
		frames.set_animation_speed(walk, WALK_FPS)
		for c in WALK_FRAMES:
			frames.add_frame(walk, _cell(sheet, c + 1 + ATTACK_FRAMES, r, cell))
		if sheet.get_width() >= cell * (BLOCK_COL + BLOCK_FRAMES):
			var block := StringName("block_" + DIRS[r])
			frames.add_animation(block)
			frames.set_animation_loop(block, false)
			frames.set_animation_speed(block, BLOCK_FPS)
			for c in BLOCK_FRAMES:
				frames.add_frame(block, _cell(sheet, BLOCK_COL + c, r, cell))
	var pivot := Node3D.new()
	pivot.name = ActorModel3D.PIVOT_NAME
	visual.add_child(pivot)
	var sprite := AnimatedSprite3D.new()
	sprite.name = "MercSprite"
	sprite.sprite_frames = frames
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.shaded = false
	sprite.centered = false
	sprite.offset = Vector2(-cell / 2.0, -FEET_OFFSET)
	sprite.pixel_size = PIXEL_SIZE
	sprite.animation = &"idle_south"
	pivot.add_child(sprite)
	if body_mesh != null:
		body_mesh.visible = false
	return sprite


static func _cell(sheet: Texture2D, col: int, row: int, cell: int = CELL) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(col * cell, row * cell, cell, cell)
	return atlas


## 시트 한 칸 크기(행 = 8방향). 지금 시트는 모두 88(128 시트도 읽는다). 그림은 칸 가로 가운데, 발은 칸 아래에서 FEET_OFFSET.
static func cell_of(sheet: Texture2D) -> int:
	return int(sheet.get_height() / DIRS.size()) if sheet != null else CELL


## 초상화용 얼굴 영역(88칸 기준 (20,18,48,48)을 칸 크기에 맞춰 옮긴다).
static func portrait_region(sheet: Texture2D) -> Rect2:
	if sheet != null and sheet.resource_path.begins_with("res://ui/portraits/"):
		return Rect2(26, 14, 140, 140)
	var d := cell_of(sheet) - CELL
	return Rect2(20 + d / 2.0, 18 + d, 48, 48)


## 게임 카메라의 yaw(라디안). 시트의 8방향은 화면 기준(south = 화면 아래)이라, 카메라가 돌아 있으면 그만큼 빼고 고른다.
## 2026-12-16 서쪽 카메라(yaw 90도) 뒤로 모든 용병·몬스터가 90도 틀린 쪽을 보던 문제. CameraController3D가 정한다.
static var view_yaw := 0.0


## 바라보는 방향(XZ)을 8방향 이름으로 바꾼다.
## yaw: 그 그림을 비추는 카메라의 yaw(던전 전투 화면처럼 따로 도는 카메라는 직접 넘긴다).
static func dir_name(facing: Vector3, yaw: float = view_yaw) -> String:
	var angle := atan2(facing.x, facing.z) - yaw   # 화면 아래 0, 화면 오른쪽 +90도
	return DIRS[posmod(int(round(angle / (TAU / 8.0))), 8)]


## 액터의 yaw 규약(-Z가 정면)에서 바라보는 방향을 구한다.
static func facing_from_yaw(yaw: float) -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


## 공격 중이 아니면 이동 속도에 따라 방향에 맞는 걷기나 대기를 재생한다.
static func update(sprite: AnimatedSprite3D, facing: Vector3, speed: float) -> void:
	if sprite == null:
		return
	var cur := String(sprite.animation)
	if (cur.begins_with("attack_") or cur.begins_with("block_")) and sprite.is_playing():
		return
	var anim := StringName(("walk_" if speed > MOVE_THRESHOLD else "idle_") + dir_name(facing))
	if sprite.animation != anim or not sprite.is_playing():
		sprite.play(anim)


static func play_attack(sprite: AnimatedSprite3D, facing: Vector3) -> void:
	if sprite != null and not (String(sprite.animation).begins_with("block_") and sprite.is_playing()):
		sprite.play(StringName("attack_" + dir_name(facing)))


## 막기 그림이 있는 외형이면 맞을 때 막기를 재생하고 true. 공격(방패 밀치기)보다 우선하고, 막는 중이면 이어 간다.
static func play_block(sprite: AnimatedSprite3D, facing: Vector3) -> bool:
	if sprite == null:
		return false
	var block := StringName("block_" + dir_name(facing))
	if not sprite.sprite_frames.has_animation(block):
		return false
	if not (String(sprite.animation).begins_with("block_") and sprite.is_playing()):
		sprite.play(block)
	return true


## 피격 번쩍임: 스프라이트 색만 바꾼다.
static func set_flash(sprite: AnimatedSprite3D, on: bool) -> void:
	if sprite != null:
		sprite.modulate = Color(1.0, 0.35, 0.3) if on else Color.WHITE
