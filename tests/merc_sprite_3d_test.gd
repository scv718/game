extends SceneTree

## PixelLab 용병 스프라이트 회귀 테스트: 시트 존재, 방향 판정, 공격 재생, 용병 액터 연결.

var _failed := false
var _f := 0
var _start := 0


func _check(cond: bool, msg: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + msg)
	if not cond:
		_failed = true


func _process(_d: float) -> bool:
	_f += 1
	if _f == 1:
		_run()
	elif _f == 3:
		_after_attack()
		_start = Time.get_ticks_msec()
	elif _f > 3 and Time.get_ticks_msec() - _start > 900:
		_check(String(_sprite.animation).begins_with("idle_"), "returns to idle after the attack")
		_merc.free()
		quit(1 if _failed else 0)
		return true
	return false


var _merc: MercenaryActor3D
var _sprite: AnimatedSprite3D


func _run() -> void:
	for look in MercSprite3D.LOOKS:
		_check(ResourceLoader.exists(MercSprite3D.sheet_path(look)), "sheet exists: " + look)
	_check(MercSprite3D.dir_name(Vector3(0, 0, 1)) == "south", "+Z faces south")
	_check(MercSprite3D.dir_name(Vector3(1, 0, 0)) == "east", "+X faces east")
	_check(MercSprite3D.dir_name(Vector3(0, 0, -1)) == "north", "-Z faces north")
	_check(MercSprite3D.dir_name(Vector3(-1, 0, 0)) == "west", "-X faces west")
	_check(MercSprite3D.dir_name(Vector3(1, 0, 1)) == "south-east", "diagonal faces south-east")
	_check(MercSprite3D.dir_name(MercSprite3D.facing_from_yaw(atan2(-1.0, 0.0))) == "east", "yaw convention maps to east")
	_check(MercSprite3D.look_for("merc_a") == MercSprite3D.look_for("merc_a"), "same merc keeps the same look")
	_merc = (load("res://scenes/mercenary_3d.tscn") as PackedScene).instantiate() as MercenaryActor3D
	# 세오는 Tripo 모델을 쓰므로 실제 시트로 남아 있는 궁수의 호환 경로를 확인한다.
	_merc.model_look = "beastkin_archer"
	root.add_child(_merc)
	_sprite = _merc._sprite
	_check(_sprite != null, "mercenary uses a sprite")
	_check(_sprite.billboard == BaseMaterial3D.BILLBOARD_ENABLED, "sprite faces the camera without squash")
	_check(not _merc.get_node("Visual/BodyVisual").visible, "capsule placeholder hidden")
	_check(_sprite.sprite_frames.get_frame_count(&"attack_south") == MercSprite3D.ATTACK_FRAMES, "attack has six frames")
	_check(_sprite.sprite_frames.get_frame_count(&"walk_north") == MercSprite3D.WALK_FRAMES, "walk has six frames")
	MercSprite3D.update(_sprite, Vector3(1, 0, 0), 2.0)
	_check(_sprite.animation == &"walk_east" and _sprite.is_playing(), "moving east plays walk_east")
	MercSprite3D.update(_sprite, Vector3(1, 0, 0), 0.0)
	_check(_sprite.animation == &"idle_east", "stopping shows idle_east")
	# 방패병(2026-11-30): 막기 칸이 있는 외형만 맞을 때 막기를 재생하고, 걷기가 막기를 끊지 않는다.
	var holder := Node3D.new()
	root.add_child(holder)
	var crossbow := MercSprite3D.attach(holder, null, "crossbow_ranger")
	_check(crossbow != null and crossbow.sprite_frames.get_frame_count(&"attack_east") == MercSprite3D.ATTACK_FRAMES,
			"crossbow sheet is still available as a fallback")
	var shield := MercSprite3D.attach(holder, null, "shield_bulwark")
	_check(shield != null and shield.sprite_frames.get_frame_count(&"block_south") == MercSprite3D.BLOCK_FRAMES, "shield look has block frames")
	_check(MercSprite3D.play_block(shield, Vector3(1, 0, 0)) and shield.animation == &"block_east", "hit on a shield look plays block_east")
	MercSprite3D.update(shield, Vector3(1, 0, 0), 2.0)
	_check(shield.animation == &"block_east", "walking does not interrupt a block")
	_check(not MercSprite3D.play_block(_sprite, Vector3(1, 0, 0)), "looks without block frames keep the red flash")
	holder.free()
	_merc.attack_performed.emit(null)


func _after_attack() -> void:
	_check(String(_sprite.animation).begins_with("attack_"), "attack signal plays an attack animation")
	var attack_name := _sprite.animation
	MercSprite3D.update(_sprite, Vector3(1, 0, 0), 2.0)
	_check(_sprite.animation == attack_name, "walking does not interrupt an attack")
