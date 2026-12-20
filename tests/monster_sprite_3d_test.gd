extends SceneTree

## PixelLab 몬스터 스프라이트 회귀 테스트: 시트 존재, 방향별 애니메이션, 적 액터 연결, 폴백 순서.

class SpriteEnemy extends EnemyActor3D:
	func _attach_monster_model() -> MonsterModel3D:
		return null

var _failed := false
var _f := 0


func _check(cond: bool, msg: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + msg)
	if not cond:
		_failed = true


func _process(_d: float) -> bool:
	_f += 1
	if _f == 1:
		_run()
		quit(1 if _failed else 0)
		return true
	return false


func _run() -> void:
	for id in MonsterSprite3D.LOOKS:
		_check(MonsterSprite3D.has_look(id), "sheet exists: " + id)
	var common := MonsterSprite3D.pool("common")
	_check(common.size() == 23, "common pool has the eight pilot monsters, thirteen 2026-12-06 monsters and the 2026-12-09 wraith and watcher")
	_check(MonsterSprite3D.pool("elite") == ["funeral_bellkeeper", "giant_troll", "headless_knight", "lizardman_warlord", "rift_gargoyle", "rotten_minotaur", "wallbreaker"], "elite pool is the troll, the four 2026-12-06 elites and the 2026-12-09 gargoyle and bellkeeper")
	_check(MonsterSprite3D.pool("boss").size() == 2, "boss pool has two bosses")
	_check(not MonsterSprite3D.has_look("does_not_exist"), "unknown look is rejected")

	var scene := load("res://scenes/enemy_3d.tscn") as PackedScene
	var e := scene.instantiate() as EnemyActor3D
	e.set_script(SpriteEnemy)
	e.sprite_look = "wolf"
	e.model_id = "ghoul"
	root.add_child(e)
	var sprite: AnimatedSprite3D = e._sprite
	_check(sprite != null, "sprite_look attaches a sprite")
	_check(e._walk_player == null, "sprite takes precedence over the 3D model")
	_check(not e._body_mesh.visible, "capsule placeholder hidden")
	_check(sprite.billboard == BaseMaterial3D.BILLBOARD_ENABLED, "sprite faces the camera without squash")
	_check(sprite.sprite_frames.get_frame_count(&"walk_east") == MonsterSprite3D.WALK_FRAMES, "walk has six frames")
	_check(sprite.sprite_frames.get_frame_count(&"idle_north-west") == 1, "idle has one frame")
	MonsterSprite3D.update(sprite, Vector3(1, 0, 0), 2.0)
	_check(sprite.animation == &"walk_east" and sprite.is_playing(), "moving east plays walk_east")
	MonsterSprite3D.update(sprite, Vector3(-1, 0, 0), 0.0)
	_check(sprite.animation == &"idle_west", "stopping shows idle_west")
	MonsterSprite3D.set_flash(sprite, true)
	_check(sprite.modulate != Color.WHITE, "hit flash tints the sprite")
	MonsterSprite3D.set_flash(sprite, false)
	_check(sprite.modulate == Color.WHITE, "hit flash restores the colour")
	e.free()

	var troll := scene.instantiate() as EnemyActor3D
	troll.set_script(SpriteEnemy)
	troll.sprite_look = "giant_troll"
	root.add_child(troll)
	var troll_cell := (load(MonsterSprite3D.sheet_path("giant_troll")) as Texture2D).get_height() / MonsterSprite3D.ROWS
	_check(troll_cell == 96, "troll uses a 96 px cell")
	_check(is_equal_approx(troll._sprite.offset.x, -48.0), "sprite is centred on its cell")
	troll.free()

	var fallback := scene.instantiate() as EnemyActor3D
	fallback.sprite_look = "does_not_exist"
	fallback.model_id = "ghoul"
	root.add_child(fallback)
	_check(fallback._sprite == null and fallback._walk_player != null, "unknown sprite_look falls back to the 3D monster")
	fallback.free()

	var plain := scene.instantiate() as EnemyActor3D
	root.add_child(plain)
	_check(plain._sprite == null and plain._walk_player == null, "no look: raider model stays")
	plain.free()
