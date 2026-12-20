extends RefCounted
class_name VoidSpace3D

## 셀레나(moon_selene) 공간 마법(2026-12-06 사용자 컨셉 "공간의 지배자", 무속성. 이름·수치는 초안).
## 수치·설명은 ElementSkills3D.SKILLS의 s_*. 압축·붕괴는 ElementSkills3D.cast(area)를 그대로 쓰고, 여기는 감옥·절단·장막만.
## 그림(2026-12-06 PixelLab 전용, assets/vfx/void_space): void_cut · void_prison(반복) · void_compress · void_collapse · void_veil.
## 룬 연계(2026-12-06 사용자 컨셉): 스킬은 그대로, 셀레나가 낀 룬이 효과를 더한다. 같은 룬 여럿이면 겹쳐 세진다.
## 합성 룬은 재료 룬 둘 다로 친다(수증기 = 불+물, 모래폭풍 = 바람+대지, 폭풍 = 넷 다).
## shortcut: 번개(절단 연쇄 방전)·자연(장막 아군 회복)은 그 룬이 게임에 아직 없어 빠짐. 룬이 생기면 RUNE_PARENTS와 여기 효과를 더한다.
const RUNE_PARENTS := {"steam": ["fire", "water"], "sandstorm": ["wind", "earth"], "tempest": ["fire", "water", "wind", "earth"]}
const FIRE_BURST := 0.4      # 불: 붕괴 뒤 화염 폭발(붕괴 피해의 40%) + 화상 3초
const FIRE_BURN := 0.1
const WATER_SLOW := [0.5, 3.0]   # 물: 압축에 휘말린 적 50% 둔화 3초
const EARTH_PRISON := 0.5    # 대지: 감옥 시간 +50%
const WIND_COMPRESS := 0.3   # 바람: 압축 범위 +30%
const VEIL_RADIUS := 9.0
const CUT_DELAY := 0.2   # 공간 절단: 공격 그림 3번째 칸(14fps)쯤 베인다
const VEIL_READY_META := "void_veil_ready"


## 공간 절단(패시브): 평타 위력 x power, 적 방어(armor < 1, 받는 피해 감소)의 pierce만큼 무시.
## take_damage가 armor를 곱하므로 미리 나눠 둔다.
static func cut_damage(target: Node, dmg: int) -> int:
	var def: Dictionary = ElementSkills3D.SKILLS["s_cut"]
	var out := float(dmg) * float(def.power)
	var armor = target.get("armor") if is_instance_valid(target) else null
	if armor != null and float(armor) > 0.0 and float(armor) < 1.0:
		out *= (float(armor) + (1.0 - float(armor)) * float(def.pierce)) / float(armor)
	return maxi(1, roundi(out))


## 이 룬이 셀레나에게 몇 개 작동하는가(합성 룬은 재료로도 센다).
static func rune_power(merc: MercenaryData, id: String) -> float:
	var p := 0.0
	for r in Runes3D.resolve(Runes3D.equipped(merc)).active:
		if r == id or id in RUNE_PARENTS.get(r, []):
			p += 1.0
	return p


## 차원 감옥: 사거리 안에서 체력이 가장 많은(위협적인) 적 하나를 stun초 동안 가둔다. 맞힌 수(0/1).
static func prison(def: Dictionary, origin: Vector3, dmg: int, reach: float, parent: Node, merc: MercenaryData = null) -> int:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return 0
	var best: Node3D = null
	for e in RangedSkills3D.enemies_in_range(parent.get_tree(), origin, reach):
		if ElementSkills3D.is_stunned(e):
			continue   # 이미 묶인 적은 건너뛴다
		if best == null or int(e.get("current_hp")) > int(best.get("current_hp")):
			best = e
	if best == null:
		return 0
	var secs := float(def.stun) * (1.0 + EARTH_PRISON * rune_power(merc, "earth"))
	ElementSkills3D.stun(best, secs)
	if best.has_method("take_damage"):
		best.take_damage(maxi(1, roundi(dmg * float(def.get("power", 0.0)))))
	var cage := ElementSkills3D._fx("void_prison", best.global_position + Vector3.UP * 4.5 * WorldCoords3D.ACTOR_SCALE, best, 99)
	if cage != null:
		cage.modulate.a = 0.85   # 갇힌 적이 비쳐 보이게
		parent.get_tree().create_timer(secs).timeout.connect(func(): if is_instance_valid(cage): cage.queue_free())
	return 1


## 공간 압축: 사거리 안 적들의 한가운데를 모으는 점으로, 그 둘레 radius 안 적을 끌어와 경직. 맞힌 수.
## (area의 "가장 붐비는 곳"은 적 하나 위라서 넓게 퍼진 적을 못 모았다.)
static func compress(def: Dictionary, origin: Vector3, dmg: int, reach: float, parent: Node, merc: MercenaryData = null) -> int:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return 0
	var tree := parent.get_tree()
	var near := RangedSkills3D.enemies_in_range(tree, origin, reach)
	if near.is_empty():
		return 0
	var center := Vector3.ZERO
	for e in near:
		center += e.global_position
	center /= near.size()
	var wide := 1.0 + WIND_COMPRESS * rune_power(merc, "wind")
	var hits := EnemyGrid3D.near(tree, center, float(def.radius) * wide)
	if hits.is_empty():
		return 0
	var fx := ElementSkills3D._fx(str(def.vfx), center + Vector3.UP * 0.05, parent)
	if fx != null:
		fx.pixel_size *= wide
	ElementSkills3D._land(def, hits, center, maxi(1, roundi(dmg * float(def.power))), Vector3.ZERO, parent)
	var water := rune_power(merc, "water")
	if water > 0.0:
		for e in hits:
			RangedSkills3D._slow(e, WATER_SLOW[0], WATER_SLOW[1] * water)
	return hits.size()


## 차원 붕괴: 가장 붐비는 곳을 붕괴(delay초 뒤 피해). 불 룬이면 0.25초 뒤 화염 폭발이 이어진다. 맞힌 수.
static func collapse(def: Dictionary, origin: Vector3, dmg: int, reach: float, parent: Node, merc: MercenaryData = null) -> int:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return 0
	var tree := parent.get_tree()
	var near := RangedSkills3D.enemies_in_range(tree, origin, reach)
	if near.is_empty():
		return 0
	var radius := float(def.radius)
	var center := RangedSkills3D._densest(near, radius)
	var hits := EnemyGrid3D.near(tree, center, radius)
	if hits.is_empty():
		return 0
	ElementSkills3D._fx(str(def.vfx), center + Vector3.UP * 0.05, parent)
	var d := maxi(1, roundi(dmg * float(def.power)))
	var fire := rune_power(merc, "fire")
	tree.create_timer(float(def.delay)).timeout.connect(func():
		if not is_instance_valid(parent):
			return
		ElementSkills3D._land(def, hits, center, d, Vector3.ZERO, parent)
		if fire > 0.0:
			tree.create_timer(0.25).timeout.connect(_fire_burst.bind(center, radius, d, fire, parent)))
	return hits.size()


static func _fire_burst(center: Vector3, radius: float, d: int, fire: float, parent: Node) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	ElementSkills3D._fx("fx_fire_burst", center + Vector3.UP * 0.5, parent)
	for k in 4:   # 무너진 자리 둘레로 불길
		var off := Vector3(cos(k * TAU / 4.0), 0.0, sin(k * TAU / 4.0)) * radius * 0.5
		ElementSkills3D._fx("fx_fire_burst", center + off + Vector3.UP * 0.5, parent)
	for e in EnemyGrid3D.near(parent.get_tree(), center, radius):
		if is_instance_valid(e) and e.get("alive") and e.has_method("take_damage"):
			Runes3D.Combat.derived(e, maxi(1, roundi(d * FIRE_BURST * fire)))
			Runes3D.burn(e, maxi(1, roundi(d * FIRE_BURN * fire)), 3.0)


## 허수의 장막(패시브): 적 원거리 공격이 target을 맞히기 직전에 부른다. 9 안에 장막이 열린 셀레나가 있으면
## 그 셀레나당 cooldown초마다 하나를 지우고 true(피해 없음).
static func veil_blocks(target: Node, shooter_pos = null) -> bool:   # shooter_pos: 화살이 날아온 쪽(그림 방향)
	if not (target is Node3D) or not target.is_inside_tree():
		return false
	var now := Time.get_ticks_msec()
	for m in target.get_tree().get_nodes_in_group("mercenaries_3d"):
		if not is_instance_valid(m) or m.get("alive") == false or m.get("merc_data") == null:
			continue
		if now < int(m.get_meta(VEIL_READY_META, 0)):
			continue
		if WorldCoords3D.distance_xz(m.global_position, (target as Node3D).global_position) > VEIL_RADIUS:
			continue
		if not ElementSkills3D.has_unlocked(m.merc_data, "s_veil"):
			continue
		m.set_meta(VEIL_READY_META, now + int(float(ElementSkills3D.SKILLS["s_veil"].block_every) * 1000.0))
		var t := target as Node3D
		var from: Vector3 = shooter_pos if shooter_pos is Vector3 else m.global_position
		var travel := Vector3(t.global_position.x - from.x, 0.0, t.global_position.z - from.z).normalized()
		# 포털은 아군과 쏜 적 사이(아군 앞 1.8)에 열려 화살을 삼킨다
		ElementSkills3D._fx("void_veil", t.global_position - travel * 1.8 + Vector3.UP * 2.0, t.get_parent(), 1, travel)
		return true
	return false
