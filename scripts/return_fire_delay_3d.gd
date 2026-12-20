extends Node3D

## 다음 일반 사격이 가능해질 때까지는 대기 표식이다. 적의 이동·공격 간격은 건드리지 않는다.
const Art := preload("res://scripts/vfx/skill_return_fire.gd")
const EPS := 0.00001

var waiting := false
var left: float
var release_tick := -1
var _hold: float
var _born: int
var _foe: EnemyActor3D
var _mount: Node3D
var _voice: AudioStreamPlayer


static func apply(foe: EnemyActor3D, def: Dictionary) -> void:
	if not foe.alive or foe.is_queued_for_deletion() or foe._return_fire_delay != null:
		return
	var mark := new()
	mark.name = &"ReturnFireDelay"
	mark.process_mode = Node.PROCESS_MODE_PAUSABLE
	mark.process_physics_priority = -10
	mark.top_level = true
	mark._foe = foe
	mark._born = Engine.get_physics_frames()
	mark._hold = def.hold
	mark.left = def.duration
	foe._return_fire_delay = mark
	foe.add_child(mark)
	foe.death_started.connect(mark._clear.unbind(1), CONNECT_ONE_SHOT)
	mark._mount = Art.socket(foe)
	Art.follow(mark, foe, mark._mount, 0.0)
	Art.clasp(mark)


## 사거리·대치 이동·공격 차례 검사를 모두 통과한 실제 일반 사격에서만 부른다.
func defer_shot() -> bool:
	if not waiting:
		waiting = true
		left = _hold
		_voice = Art.tighten(self)
	elif left <= EPS:
		_clear()
		return false
	return true


func _physics_process(delta: float) -> void:
	if not _foe.alive or _foe.is_queued_for_deletion() or _foe.role != MonsterRoles3D.Role.RANGED:
		_clear()
		return
	if Engine.get_physics_frames() == _born:
		return
	left = maxf(0.0, left - delta)
	if left <= EPS:
		if not waiting or release_tick >= 0:
			_clear()
			return
		# 이 한 틱만 AI의 분산 갱신을 깨운다. 표적이 사라졌어도 다음 차례까지 묶지 않는다.
		release_tick = Engine.get_physics_frames()
	if _voice != null:
		_voice.pitch_scale = maxf(Engine.time_scale, 0.01)


func _process(_delta: float) -> void:
	Art.follow(self, _foe, _mount, 1.0 - left / _hold if waiting else 0.0)


func _clear() -> void:
	_detach()
	queue_free()


func _exit_tree() -> void:
	_detach()
	if not is_queued_for_deletion():
		queue_free()


func _detach() -> void:
	if is_instance_valid(_foe) and _foe._return_fire_delay == self:
		_foe._return_fire_delay = null
