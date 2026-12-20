extends RefCounted
class_name SquadTactics3D

## 부대장 직업별 부대 전술(2026-11-18, 정예 vs 부대장 차별화 1단계). 부대장의 힘은 본인이 아니라 부대를 통해 나온다.
## - 검사 부대장 = 돌격: 부대가 교전에 들어가면 부대 전원이 잠시 빨라지고 세진다.
## - 궁수 부대장 = 일제 사격: 부대장과 부대 궁병이 같은 적에게 한꺼번에 화살을 쏜다(강한 한 방).
## - 마법사 부대장 = 보호막: 부대장 곁의 부대원에게 피해를 막아 주는 보호막을 씌운다.
## 밤에 SquadRoster3D._process가 부대마다 tick()을 부른다. 부대장이 살아 있고 적이 가까울 때만 쓴다.

const ENGAGE_RANGE := 10.0
const TACTICS := {
	MercenaryData.MercClass.SWORDSMAN: {"id": "charge", "name": "돌격", "cooldown": 15.0, "speed": 1.5, "attack": 1.3, "seconds": 4.0,
		"desc": "교전하면 부대 전원이 4초간 이동 +50% · 공격 +30%"},
	MercenaryData.MercClass.ARCHER: {"id": "volley", "name": "일제 사격", "cooldown": 10.0, "power": 1.5, "reach": 22.0,
		"desc": "부대장과 궁병이 같은 적에게 한꺼번에 쏜다(1발당 공격 ×1.5)"},
	MercenaryData.MercClass.MAGE: {"id": "shield", "name": "보호막", "cooldown": 18.0, "ratio": 0.3, "seconds": 6.0, "radius": 8.0,
		"desc": "곁의 부대원에게 6초간 최대 체력 30%만큼 피해를 막는 보호막"},
}
const VOLLEY_COLOR := Color("e8d9a8")


static func tactic_for(leader: MercenaryData) -> Dictionary:
	if leader == null:
		return {}
	# 2026-11-21: 전사·창병·도적은 검사처럼 돌격, 힐러는 마법사처럼 보호막.
	var c := leader.merc_class
	if c == MercenaryData.MercClass.HEALER:
		c = MercenaryData.MercClass.MAGE
	elif not leader.is_ranged():
		c = MercenaryData.MercClass.SWORDSMAN
	return TACTICS.get(c, {})


## 부대 전술 한 줄 설명(부대 창).
static func describe(leader: MercenaryData) -> String:
	var t := tactic_for(leader)
	if t.is_empty():
		return ""
	return "부대 전술: %s — %s (%d초마다)" % [t.name, t.desc, int(t.cooldown)]


static func _nearest_enemy(tree: SceneTree, origin: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	var best_d := reach
	for e in tree.get_nodes_in_group("enemies_3d"):
		if not is_instance_valid(e) or e.get("alive") == false:
			continue
		var d := WorldCoords3D.distance_xz(e.global_position, origin)
		if d <= best_d:
			best_d = d
			best = e
	return best


## 부대 하나의 전술을 쓸 수 있으면 쓴다. 썼으면 전술 id, 아니면 "".
## leader: 부대장 Actor, members: 부대원 Actor(부대장 제외).
static func tick(leader: Node3D, members: Array) -> String:
	if leader == null or not is_instance_valid(leader) or leader.get("alive") == false:
		return ""
	var t := tactic_for(leader.merc_data)
	if t.is_empty():
		return ""
	var tree := leader.get_tree()
	var foe := _nearest_enemy(tree, leader.global_position, ENGAGE_RANGE)
	if foe == null:
		return ""
	var alive := members.filter(func(m): return is_instance_valid(m) and m.get("alive") != false)
	match str(t.id):
		"charge":
			for m in alive + [leader]:
				m.apply_tactic_buff(float(t.speed), float(t.attack), float(t.seconds))
			VFX_PLAY.call("critical_burst", leader.global_position + Vector3.UP * 1.5, leader.get_parent())
		"volley":
			var shooters := alive.filter(func(m): return m.merc_data != null and m.merc_data.is_ranged())
			shooters.append(leader)
			var target := _nearest_enemy(tree, leader.global_position, float(t.reach))
			if target == null:
				return ""
			var action := Runes3D.Combat.action(leader)
			for s in shooters:
				if not is_instance_valid(target) or target.get("alive") == false:
					break
				RangedSkills3D.shot(s.global_position + Vector3.UP * 1.2, target.global_position + Vector3.UP, s.get_parent(), VOLLEY_COLOR)
				Runes3D.Combat.direct(action, target, maxi(1, roundi(float(s.merc_data.attack_damage) * float(t.power))))
		"shield":
			var fx: Dictionary = leader.rune_fx if leader.get("rune_fx") is Dictionary else {}
			var boost := 1.0 + 0.15 * float(fx.get("earth", 0))
			for m in alive + [leader]:
				if WorldCoords3D.distance_xz(m.global_position, leader.global_position) <= float(t.radius):
					m.apply_tactic_shield(roundi(float(m.merc_data.max_hp) * float(t.ratio) * boost + 0.000001), float(t.seconds))
					if m == leader and fx.has("obsidian"):
						Runes3D.Combat.shield(leader, "obsidian", 0.08 * fx.obsidian)
	return str(t.id)


static var VFX_PLAY := func(name: String, pos: Vector3, parent: Node) -> void:
	preload("res://scripts/vfx_player_3d.gd").play(name, pos, parent)
