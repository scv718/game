extends Node
class_name WallGarrison3D

## 성벽 수비대(2026-11-29 사용자: "성벽 위에 배치는 그냥 자동으로 가자. 부대 인원이 아니라 거기엔 그냥 궁수가 상시 있는 거야").
## - 밤마다 서문 둘레 돌 성벽 위 자리(WallRampart3D)에 궁수 SIZE명이 저절로 선다. 부대·정예 편성과 따로다.
## - 성벽 궁수는 플레이어 명령(공격·집결·퇴각)을 받지 않고 자리를 지킨다.
## - 죽으면 그 밤은 빈자리, 다음 밤에 다시 채운다. 부대가 해산할 때(전투가 끝난 아침) 함께 내려간다.
## - 능력치는 부대 궁병과 같다(장비점·잡화점 레벨 반영). SquadRoster3D가 자식으로 만든다.

const GROUP := "wall_garrison_3d"
const SIZE := 6
const LOOK := "militia_archer"

var _serial := 0


func _ready() -> void:
	name = "WallGarrison3D"


func actors() -> Array:
	return get_tree().get_nodes_in_group(GROUP).filter(func(a): return is_instance_valid(a) and a.alive)


## 성벽 위 빈자리에 궁수를 세운다. 세운 수를 돌려준다.
func spawn() -> int:
	var world := get_tree().get_first_node_in_group("world3d")
	if world == null:
		return 0
	var need := SIZE - actors().size()
	if need <= 0:
		return 0
	var slots := WallRampart3D.free_slots(get_tree(), WallRampart3D.anchor(get_tree()), need)
	var squads := get_parent()
	var stats: Dictionary = squads.soldier_stats() if squads != null and squads.has_method("soldier_stats") \
		else {"max_hp": 100, "attack_damage": 10}
	var scene: PackedScene = load(SquadRoster3D.MERCENARY_SCENE)
	var day: int = int(get_node("/root/GameTime").get_day_number())
	var n := 0
	for slot in slots:
		_serial += 1
		var data := MercenaryData.new("wall_guard_d%d_%d" % [day, _serial], "성벽 궁수", MercenaryData.MercClass.ARCHER)
		data.max_hp = int(round(float(stats.max_hp) * SquadRoster3D.ARCHER_HP_MULT))
		data.attack_damage = int(stats.attack_damage)
		data.set_defense_zone(MercenaryData.DefenseZone.WEST)
		var actor := scene.instantiate() as MercenaryActor3D
		actor.merc_data = data
		actor.model_look = LOOK
		actor.position = Vector3(slot.pos.x, 0.0, slot.pos.z)
		actor.defense_point = actor.position
		actor.add_to_group(GROUP)
		world.add_child(actor)
		actor.mount_wall(slot.pos, slot.segment)
		n += 1
	return n


func despawn() -> void:
	for a in get_tree().get_nodes_in_group(GROUP):
		if is_instance_valid(a):
			a.queue_free()
