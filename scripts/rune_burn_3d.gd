extends Node

## 불의 룬 화상(2026-11-18): 붙은 대상에게 1초마다 피해를 준다. Runes3D.burn이 붙이고, 끝나면 스스로 사라진다.

const TICK := 1.0

var per_second := 0
var left := 0.0
var _tick := TICK


func refresh(p_per_second: int, seconds: float) -> void:
	per_second = maxi(per_second, p_per_second)
	left = maxf(left, seconds)


func _process(delta: float) -> void:
	var target := get_parent()
	if not is_instance_valid(target) or target.get("alive") == false or left <= 0.0:
		queue_free()
		return
	left -= delta
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = TICK
	target.take_damage(per_second)
	if target is Node3D and target.is_inside_tree():
		RangedSkills3D.shot((target as Node3D).global_position + Vector3.UP * 0.6, (target as Node3D).global_position + Vector3.UP * 2.0,
			target.get_parent(), Runes3D.color_of("fire"))
