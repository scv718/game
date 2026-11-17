extends SceneTree

## PixelLab 용병 10명을 실제 용병 씬으로 들판에 세우고 원을 그리며 걷게 해 프레임을 저장한다(무비 메이커). 검수용, 커밋하지 않음.

const CENTER := Vector3(-140, 0, 8)
const FRAMES := 170

var _main: Node
var _f := 0
var _mercs := []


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
		var i := 0
		for look in MercSprite3D.LOOKS:
			var m := (load("res://scenes/mercenary_3d.tscn") as PackedScene).instantiate() as MercenaryActor3D
			m.model_look = look
			world.add_child(m)
			m.process_mode = Node.PROCESS_MODE_DISABLED
			m._sprite.process_mode = Node.PROCESS_MODE_ALWAYS
			_mercs.append([m, CENTER + Vector3(-27 + (i % 5) * 13, 0, -15 + (i / 5) * 9), i * 0.7])
			i += 1
		_main.get_node("CameraController3D").focus_area(CENTER, Vector2(32, 18))
	elif _f > 2:
		for e in _mercs:
			e[2] += d * 1.4
			var m: MercenaryActor3D = e[0]
			m.global_position = (e[1] as Vector3) + Vector3(cos(e[2]), 0, sin(e[2])) * 3.0
			MercSprite3D.update(m._sprite, Vector3(-sin(e[2]), 0, cos(e[2])), 3.0)
	if _f >= FRAMES:
		quit(0)
		return true
	return false
