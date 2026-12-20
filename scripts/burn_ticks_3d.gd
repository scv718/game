extends RefCounted

## 예약한 피해 횟수만 센다. 벽시계, 잔불 메시, 타격 이펙트는 화상의 조건이 아니다.
const KEY := &"_combat_burn_ticks"
var _owner_id := 0
var _total := 0
var _original := 0


static func pending(enemy: Variant, original_only := false) -> int:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree() or enemy.is_queued_for_deletion() \
			or enemy.get("alive") == false or not enemy.has_meta(KEY):
		return 0
	var ticks = enemy.get_meta(KEY)
	return ticks._original if original_only else ticks._total


## 기존 발화·불장막·화염 봉쇄는 각각의 1초 간격 타이머와 피해를 그대로 유지한다.
## 전이된 화상은 새 불씨를 받을 수 없게 하지만 다음 전이를 일으키지는 않는다.
static func add(enemy: Node, amount: int, seconds: float, original := true) -> void:
	var count := int(seconds)
	if count <= 0 or amount <= 0 or not is_instance_valid(enemy) or not enemy.is_inside_tree() \
			or enemy.is_queued_for_deletion() or not enemy.get("alive") or not enemy.has_method("take_damage"):
		return
	var ticks = enemy.get_meta(KEY) if enemy.has_meta(KEY) else new()
	if not enemy.has_meta(KEY):
		ticks._owner_id = enemy.get_instance_id()
		enemy.set_meta(KEY, ticks)
		enemy.tree_exiting.connect(ticks._clear)
	ticks._total += count
	if original:
		ticks._original += count
	for i in count:
		enemy.get_tree().create_timer(1.0 + i, false).timeout.connect(ticks._tick.bind(amount, original))


func _tick(amount: int, original: bool) -> void:
	if _owner_id == 0:
		return
	var enemy := instance_from_id(_owner_id)
	if not is_instance_valid(enemy) or enemy.is_queued_for_deletion() or not enemy.get("alive"):
		_clear()
		return
	# 마지막 틱의 피해 신호를 듣는 기술도 이미 끝난 화상을 다시 사용할 수 없다.
	_total -= 1
	if original:
		_original -= 1
	if _total == 0:
		_clear()
	Runes3D.Combat.derived(enemy, amount)


func _clear() -> void:
	var enemy := instance_from_id(_owner_id)
	_owner_id = 0
	if is_instance_valid(enemy):
		enemy.tree_exiting.disconnect(_clear)
		enemy.remove_meta(KEY)
