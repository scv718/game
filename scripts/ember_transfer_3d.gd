extends RefCounted

## 불씨 전이는 시전할 때 출발점만, 첫 적중 때 수신자만 확정한다.
const BURNS := preload("res://scripts/burn_ticks_3d.gd")
const FX := preload("res://scripts/vfx/skill_ember_transfer.gd")
const BLOCKERS := CollisionLayers3D.WALL | CollisionLayers3D.GATE
const RAY_HEIGHT := Vector3.UP * 1.0
const HEIGHT_EPSILON := 0.1


static func _live(enemy: Variant) -> bool:
	if not is_instance_valid(enemy) or not enemy.is_inside_tree() or enemy.is_queued_for_deletion() \
			or not enemy.is_in_group("enemies_3d") or not enemy.get("alive") or not enemy.has_method("take_damage"):
		return false
	var climber := enemy.get("_climber") as WallClimber3D
	return climber == null or not climber.is_climbing()


static func _open(from: Vector3, on_wall: bool, enemy: Node3D) -> bool:
	var to := enemy.global_position
	if (enemy.get("on_wall") == true) != on_wall or absf(to.y - from.y) > HEIGHT_EPSILON:
		return false
	if to.is_equal_approx(from):
		return true
	var ray := PhysicsRayQueryParameters3D.create(from + RAY_HEIGHT, to + RAY_HEIGHT, BLOCKERS)
	ray.hit_from_inside = true
	return enemy.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


## 거리가 같을 때 격자 순회 순서가 달라져도 같은 대상을 고른다.
static func _closer(distance: float, enemy: Node3D, best: float, selected: Node3D) -> bool:
	if selected == null:
		return true
	if is_equal_approx(distance, best):
		return enemy.get_instance_id() < selected.get_instance_id()
	return distance < best


static func _neighbor(source: Node3D, radius: float) -> Node3D:
	var at := source.global_position
	var selected: Node3D
	var best := INF
	for other in EnemyGrid3D.near(source.get_tree(), at, radius):
		if other == source or not _live(other) or BURNS.pending(other) > 0:
			continue
		var distance := WorldCoords3D.distance_xz(at, other.global_position)
		if _closer(distance, other, best, selected) and _open(at, source.get("on_wall") == true, other):
			selected = other
			best = distance
	return selected


static func _source(parent: Node, caster: Node3D, origin: Vector3, reach: float, radius: float) -> Node3D:
	var selected: Node3D
	var best := INF
	for enemy in EnemyGrid3D.near(parent.get_tree(), origin, reach):
		if BURNS.pending(enemy, true) == 0 or not _live(enemy):
			continue
		var distance := WorldCoords3D.distance_xz(origin, enemy.global_position)
		if not _closer(distance, enemy, best, selected):
			continue
		if is_instance_valid(caster) and caster.has_method("_attack_range") and distance > caster._attack_range(enemy):
			continue
		if _neighbor(enemy, radius) != null:
			selected = enemy
			best = distance
	return selected


static func cast(def: Dictionary, origin: Vector3, attack: int, reach: float, parent: Node, caster: Node3D, power_damage: int) -> int:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion() or parent.get_tree().paused:
		return 0
	if is_instance_valid(caster):
		var data := caster.get("merc_data") as MercenaryData
		if not caster.is_inside_tree() or caster.is_queued_for_deletion() or caster.get("alive") == false \
				or data == null or data.merc_class != MercenaryData.MercClass.MAGE:
			return 0
	var source := _source(parent, caster, origin, reach, def.radius)
	if source == null:
		return 0
	var damage := maxi(1, roundi(power_damage * float(def.power)))
	var tick := maxi(1, roundi(attack * float(def.tick_power)))
	var duration := RangedSkills3D.flight_time(origin, source.global_position, true)
	FX.launch(parent, caster, origin, source, duration, _impact.bind(weakref(parent), weakref(source), def, damage, tick))
	return 1


static func _impact(parent_ref: WeakRef, source_ref: WeakRef, def: Dictionary, damage: int, tick: int) -> void:
	var parent: Node = parent_ref.get_ref()
	var source: Node3D = source_ref.get_ref()
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion() or not _live(source):
		return
	# 처치로 그룹에서 빠지거나 사라져도 이 지점과 대상은 유지한다. 화상이 끝났으면 첫 피해만 준다.
	var at := source.global_position
	var on_wall: bool = source.get("on_wall") == true
	var neighbor := _neighbor(source, def.radius) if BURNS.pending(source, true) > 0 else null
	var start := FX.touch(parent, source)
	Runes3D.Combat.direct(def.get("rune_action", {}), source, damage)
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion() or not _live(neighbor):
		return
	FX.transfer(parent, start, neighbor, def.hop_time,
			_arrive.bind(weakref(parent), at, on_wall, weakref(neighbor), tick, int(def.ticks)))


static func _arrive(parent_ref: WeakRef, from: Vector3, on_wall: bool, receiver_ref: WeakRef, tick: int, count: int) -> void:
	var parent: Node = parent_ref.get_ref()
	var receiver: Node3D = receiver_ref.get_ref()
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion() or not _live(receiver):
		return
	# 다른 불씨가 먼저 닿아도 후보를 다시 뽑지 않는다.
	if BURNS.pending(receiver) != 0 or not _open(from, on_wall, receiver):
		return
	BURNS.add(receiver, tick, count, false)
	FX.ignite(receiver, float(count))
