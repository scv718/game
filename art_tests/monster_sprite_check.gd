extends SceneTree

## PixelLab 몬스터 11종을 실제 적 씬으로 들판에 세우고 원을 그리며 걷게 해 프레임을 저장한다(무비 메이커). 검수용, 커밋하지 않음.

const CENTER := Vector3(-140, 0, 8)
const FRAMES := 170

var _main: Node
var _f := 0
var _enemies := []


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(1600, 900))
	root.size = Vector2i(1600, 900)


func _process(d: float) -> bool:
	_f += 1
	if _f == 1:
		root.get_node("GameTime").set_auto_advance(false)
		root.get_node("ThreatSystem").set_auto_grow(false)
		_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
		root.add_child(_main)
		current_scene = _main
	elif _f == 2:
		var world: Node3D = _main.get_node("World3D")
		var ids: Array = MonsterSprite3D.LOOKS.keys()
		for i in ids.size():
			var e := (load("res://scenes/enemy_3d.tscn") as PackedScene).instantiate() as EnemyActor3D
			e.sprite_look = ids[i]
			world.add_child(e)
			e.process_mode = Node.PROCESS_MODE_DISABLED
			e._sprite.process_mode = Node.PROCESS_MODE_ALWAYS
			_enemies.append([e, CENTER + Vector3(-27 + (i % 4) * 16, 0, -14 + (i / 4) * 14), i * 0.8])
		_main.get_node("CameraController3D").focus_area(CENTER, Vector2(36, 20))
	elif _f > 2:
		for en in _enemies:
			en[2] += d * 1.1
			var e: EnemyActor3D = en[0]
			e.global_position = (en[1] as Vector3) + Vector3(cos(en[2]), 0, sin(en[2])) * 3.5
			MonsterSprite3D.update(e._sprite, Vector3(-sin(en[2]), 0, cos(en[2])), 3.0)
	if _f >= FRAMES:
		quit(0)
		return true
	return false
