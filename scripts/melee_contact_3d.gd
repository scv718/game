extends RefCounted

## 근접 연계에 공통인 지상 조건. 적 AI와 투사체의 판정에는 관여하지 않는다.
const HEIGHT_EPSILON := 0.1
const BLOCKERS := CollisionLayers3D.MASK_ACTOR_SOLID
const LIFT := Vector3.UP * 1.0


static func melee(actor: Variant) -> bool:
	return is_instance_valid(actor) and actor is MercenaryActor3D and actor.is_inside_tree() \
		and not actor.is_queued_for_deletion() and actor.alive and not actor.on_wall \
		and actor.global_position.y <= 2.0 and actor.merc_data != null and not actor.merc_data.is_ranged() \
		and actor.is_in_group(&"mercenaries_3d")


static func ground_enemy(enemy: Variant) -> bool:
	if not is_instance_valid(enemy) or not enemy is EnemyActor3D or not enemy.is_inside_tree() \
			or enemy.is_queued_for_deletion() or not enemy.alive or not enemy.is_in_group(&"enemies_3d"):
		return false
	return not enemy.on_wall and not enemy.is_airborne() and enemy.global_position.y <= 2.0 and not enemy.is_emerging() \
		and (enemy._climber == null or not enemy._climber.is_climbing())


static func in_reach(actor: MercenaryActor3D, enemy: Node3D, follow_up := false) -> bool:
	var offset := actor.global_position - enemy.global_position
	var reach := actor._attack_range(enemy)
	# 평타가 이미 붙잡은 표적만 본편의 사거리 여유를 인정한다. 새 단검 표적에는 쓰지 않는다.
	if follow_up and actor._target == enemy and actor._in_range_target == enemy:
		reach += MercenaryActor3D.ATTACK_HOLD_MARGIN
	var length2 := offset.slide(Vector3.UP).length_squared()
	if length2 < 0.000001 or length2 > reach * reach:
		return false
	return open_path(actor, enemy)


static func open_path(actor: Node3D, other: Node3D) -> bool:
	if absf(actor.global_position.y - other.global_position.y) > HEIGHT_EPSILON or actor.get_world_3d() != other.get_world_3d():
		return false
	var ray := PhysicsRayQueryParameters3D.create(actor.global_position + LIFT, other.global_position + LIFT, BLOCKERS)
	ray.hit_from_inside = true
	return actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
