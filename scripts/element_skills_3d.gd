extends RefCounted
class_name ElementSkills3D

## 속성 스킬(2026-12-01 사용자 확정, 노트 02 결정 기록).
## - 캐릭터(외형)마다 속성이 정해져 있다. 속성이 없는 캐릭터(노엘·테오·하람·비앙 등)는 예전 등급 스킬(RangedSkills3D.SKILLS)을 쓴다.
## - 정예마다 스킬 칸 3개, Lv1·Lv5·Lv10에 하나씩 열린다. 등급이 칸에 들어가는 단계를 정한다(SLOT_TIERS).
## - 단계: basic(기본, 속성마다 3개) · mid(중급) · high(상급). 궁극은 아직 없다.
## - 대지 속성은 맡은 캐릭터가 없어 이번엔 넣지 않았다(돌벽은 길막기라 따로 작업).

const VFX := preload("res://scripts/vfx_player_3d.gd")

const LOOK_ELEMENTS := {
	"mothbound_scholar": "water", "greatstaff_mage": "water", "crossbow_ranger": "ice",
	"w2_spark_girl": "lightning", "s2_tempest_witch": "lightning", "f1_tsundere": "fire", "m1_lighter": "fire",
}
const ELEMENT_NAMES := {"lightning": "번개", "fire": "불", "water": "물", "ice": "얼음"}
const ELEMENT_COLORS := {"lightning": Color("c69bff"), "fire": Color("ffb066"), "water": Color("7cc8ff"), "ice": Color("bfeaff")}
const UNLOCK_LEVELS := [1, 5, 10]
## 2026-12-01 사용자 "새 표". 레전더리 캐릭터는 아직 없다.
const SLOT_TIERS := {
	"common": ["basic", "basic", "basic"], "rare": ["basic", "basic", "mid"], "unique": ["basic", "mid", "mid"],
	"epic": ["basic", "mid", "high"], "legendary": ["mid", "high", "high"],
}
## 레벨업: 정예가 밤을 넘기면 아침에 1 오른다(MercenaryRoster3D). 최대 레벨.
const MAX_LEVEL := 10
const TIER_NAMES := {"basic": "기본", "mid": "중급", "high": "상급"}

## kind: single(한 명) · proj_aoe(맞은 자리 소폭발) · self_aoe(시전자 주변) · area(가장 붐비는 곳) · chain(튀는 번개)
##       cone(앞 부채꼴) · line(직선 관통)
## delay: 피해가 들어가는 시점(초, 그림이 땅에 닿을 때)
## 효과: stun(초) · slow([배율, 초]) · burn([초당 피해 배율, 초]) · push(밀어내는 거리) · pull(끌어모으기)
## power는 정예 공격력 배수. 수치는 프로토타입(조정 가능).
const SKILLS := {
	# 번개 — 순간 피해·경직·연쇄
	"l_bolt": {"name": "전격탄", "element": "lightning", "tier": "basic", "kind": "single", "power": 1.7, "cooldown": 5.0, "proj": "bolt_lightning", "hit": "chain_hit"},
	"l_shock": {"name": "전기 충격", "element": "lightning", "tier": "basic", "kind": "single", "power": 1.2, "stun": 0.8, "cooldown": 7.0, "hit": "chain_hit"},
	"l_discharge": {"name": "방전", "element": "lightning", "tier": "basic", "kind": "self_aoe", "power": 1.0, "radius": 4.0, "cooldown": 8.0, "vfx": "fx_discharge", "hit": "chain_hit"},
	"l_chain": {"name": "라이트닝 체인", "element": "lightning", "tier": "mid", "kind": "chain", "power": 1.6, "count": 6, "cooldown": 10.0, "vfx": "chain_strike", "hit": "chain_hit"},
	"l_storm": {"name": "보라 낙뢰", "element": "lightning", "tier": "high", "kind": "area", "power": 2.6, "radius": 5.5, "stun": 0.5, "delay": 0.3, "cooldown": 15.0, "vfx": "aoe_lightning"},
	# 불 — 폭발·화상·지속 범위
	"f_lance": {"name": "화염창", "element": "fire", "tier": "basic", "kind": "single", "power": 2.0, "cooldown": 6.0, "hit": "fire_lance_rare"},
	"f_fireball": {"name": "화염구", "element": "fire", "tier": "basic", "kind": "proj_aoe", "power": 1.4, "radius": 2.5, "cooldown": 7.0, "proj": "fire_lance_rare", "vfx": "fx_fire_burst"},
	"f_ignite": {"name": "발화", "element": "fire", "tier": "basic", "kind": "single", "power": 0.8, "burn": [0.5, 4.0], "cooldown": 7.0, "hit": "fx_burn"},
	"f_wall": {"name": "불장막", "element": "fire", "tier": "mid", "kind": "area", "power": 1.3, "radius": 4.5, "burn": [0.35, 3.0], "cooldown": 11.0, "vfx": "aoe_fire_wall"},
	"f_meteor": {"name": "메테오", "element": "fire", "tier": "high", "kind": "area", "power": 3.0, "radius": 6.0, "delay": 0.75, "cooldown": 16.0, "vfx": "aoe_meteor"},
	# 물 — 밀치기·끌어모으기·관통(진형 붕괴)
	"w_bolt": {"name": "물탄", "element": "water", "tier": "basic", "kind": "single", "power": 1.6, "cooldown": 5.0, "proj": "bolt_water", "hit": "fx_water_splash"},
	"w_spray": {"name": "물보라", "element": "water", "tier": "basic", "kind": "cone", "power": 1.0, "reach": 9.0, "angle": 70.0, "cooldown": 7.0, "hit": "fx_water_splash"},
	"w_jet": {"name": "물줄기", "element": "water", "tier": "basic", "kind": "line", "power": 1.2, "count": 6, "width": 1.4, "cooldown": 7.0, "proj": "bolt_water", "hit": "fx_water_splash"},
	"w_geyser": {"name": "물기둥", "element": "water", "tier": "mid", "kind": "single", "power": 1.8, "stun": 1.5, "cooldown": 9.0, "hit": "water_geyser"},
	"w_wave": {"name": "해일", "element": "water", "tier": "mid", "kind": "cone", "power": 1.4, "reach": 11.0, "angle": 60.0, "push": 5.0, "delay": 0.4, "cooldown": 11.0, "vfx": "water_wave"},
	"w_vortex": {"name": "소용돌이", "element": "water", "tier": "high", "kind": "area", "power": 2.2, "radius": 5.5, "pull": true, "cooldown": 15.0, "vfx": "water_vortex"},
	# 얼음 — 감속·빙결(진격 저지)
	"i_lance": {"name": "서리창", "element": "ice", "tier": "basic", "kind": "single", "power": 1.8, "slow": [0.6, 2.0], "cooldown": 6.0, "hit": "frost_lance_rare"},
	"i_bolt": {"name": "냉기탄", "element": "ice", "tier": "basic", "kind": "single", "power": 1.2, "slow": [0.45, 3.0], "cooldown": 6.0, "proj": "frost_lance_rare", "hit": "fx_frost_burst"},
	"i_burst": {"name": "서리 분출", "element": "ice", "tier": "basic", "kind": "self_aoe", "power": 0.8, "radius": 4.5, "slow": [0.5, 3.0], "cooldown": 9.0, "vfx": "fx_frost_burst"},
	"i_spikes": {"name": "얼음 송곳", "element": "ice", "tier": "mid", "kind": "area", "power": 1.6, "radius": 4.5, "slow": [0.5, 3.0], "delay": 0.5, "cooldown": 11.0, "vfx": "aoe_ice_spikes"},
	"i_prison": {"name": "서리 감옥", "element": "ice", "tier": "high", "kind": "area", "power": 2.0, "radius": 5.0, "stun": 1.2, "slow": [0.4, 4.0], "cooldown": 15.0, "vfx": "frost_prison_unique"},
}


static func element_of_look(look: String) -> String:
	return str(LOOK_ELEMENTS.get(look, ""))


## 이 속성·단계의 스킬 id(표 순서).
static func pool(element: String, tier: String) -> Array:
	return SKILLS.keys().filter(func(id): return SKILLS[id].element == element and SKILLS[id].tier == tier)


## 등급·속성으로 정해지는 3칸(열림 여부와 관계없이). 같은 단계 칸은 표 순서대로 서로 다른 스킬을 채운다.
static func slot_ids(element: String, grade: String) -> Array:
	var tiers: Array = SLOT_TIERS.get(grade, SLOT_TIERS["common"])
	var used := {}
	var out: Array = []
	for tier in tiers:
		var ids := pool(element, tier)
		var k := int(used.get(tier, 0))
		used[tier] = k + 1
		if not ids.is_empty():
			out.append(ids[k % ids.size()])
	return out


## 정예의 스킬 칸: [{id, def, unlock}]. 속성 없는 캐릭터는 예전 등급 스킬 1개(Lv1).
static func slots_for(merc: MercenaryData) -> Array:
	if merc == null:
		return []
	var element := element_of_look(MercSprite3D.look_for(merc.id))
	if element == "":
		var old := RangedSkills3D.skill_for(merc)
		return [] if old.is_empty() else [{"id": "legacy", "def": old, "unlock": 1}]
	var grade := str(merc.get_meta("grade", "common"))
	var out: Array = []
	var ids := slot_ids(element, grade)
	for i in ids.size():
		out.append({"id": ids[i], "def": SKILLS[ids[i]], "unlock": UNLOCK_LEVELS[i]})
	return out


## 지금 쓸 수 있는(열린) 스킬.
static func unlocked(merc: MercenaryData) -> Array:
	return slots_for(merc).filter(func(s): return merc.level >= int(s.unlock))


## 쿨타임이 끝난 열린 스킬 중 높은 칸부터 하나 쓴다. cds = {스킬 id: 남은 초}. 쓰면 그 스킬 이름, 못 쓰면 "".
static func try_cast(merc: MercenaryData, cds: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node) -> String:
	var list := unlocked(merc)
	list.reverse()
	for s in list:
		if float(cds.get(s.id, 0.0)) > 0.0:
			continue
		var def: Dictionary = s.def
		var hits := RangedSkills3D.cast(def, origin, base_damage, reach, parent) if s.id == "legacy" else cast(def, origin, base_damage, reach, parent)
		if hits > 0:
			cds[s.id] = float(def.cooldown)
			return str(def.name)
	return ""


## 칸 설명 한 줄씩: "Lv5 화염구 (기본·7초)". 
static func describe(element: String, grade: String) -> Array:
	var ids := slot_ids(element, grade)
	var out: Array = []
	for i in ids.size():
		var d: Dictionary = SKILLS[ids[i]]
		out.append("Lv%d %s (%s · %d초)" % [UNLOCK_LEVELS[i], d.name, TIER_NAMES[d.tier], int(d.cooldown)])
	return out


static func tick(cds: Dictionary, delta: float) -> void:
	for id in cds:
		cds[id] = maxf(0.0, float(cds[id]) - delta)


## 속성 스킬 한 번. 맞힌 적 수를 돌려준다(0이면 안 쓴 것으로 본다).
static func cast(def: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node) -> int:
	if def.is_empty() or not is_instance_valid(parent) or not parent.is_inside_tree():
		return 0
	var tree := parent.get_tree()
	var near := RangedSkills3D.enemies_in_range(tree, origin, reach)
	if near.is_empty():
		return 0
	var dmg := maxi(1, roundi(base_damage * float(def.get("power", 1.0))))
	var color: Color = ELEMENT_COLORS.get(str(def.get("element", "")), Color.WHITE)
	var first: Node3D = near[0]
	var dir := Vector3(first.global_position.x - origin.x, 0.0, first.global_position.z - origin.z).normalized()
	var hits: Array = []
	var center := origin
	match str(def.get("kind", "")):
		"single":
			hits = [first]
		"proj_aoe":
			center = first.global_position
			hits = EnemyGrid3D.near(tree, center, float(def.get("radius", 2.5)))
		"self_aoe":
			hits = EnemyGrid3D.near(tree, origin, float(def.get("radius", 4.0)))
		"area":
			center = RangedSkills3D._densest(near, float(def.get("radius", 4.0)))
			hits = EnemyGrid3D.near(tree, center, float(def.get("radius", 4.0)))
		"chain":
			hits = _chain(near, int(def.get("count", 6)))
		"cone":
			var cos_half := cos(deg_to_rad(float(def.get("angle", 60.0)) / 2.0))
			for e in RangedSkills3D.enemies_in_range(tree, origin, float(def.get("reach", reach))):
				var rel := Vector3(e.global_position.x - origin.x, 0.0, e.global_position.z - origin.z)
				if rel.length() < 0.5 or rel.normalized().dot(dir) >= cos_half:
					hits.append(e)
		"line":
			var d2 := Vector2(dir.x, dir.z)
			for e in near:
				var rel := Vector2(e.global_position.x - origin.x, e.global_position.z - origin.z)
				if rel.dot(d2) > 0.0 and absf(rel.cross(d2)) <= float(def.get("width", 1.4)):
					hits.append(e)
				if hits.size() >= int(def.get("count", 6)):
					break
	if hits.is_empty():
		return 0
	# 큰 그림(범위 이펙트)
	var vfx := str(def.get("vfx", ""))
	if vfx != "":
		match str(def.get("kind", "")):
			"area", "self_aoe":
				_fx(vfx, center + Vector3.UP * 0.05, parent)
			"cone":
				_fx(vfx, first.global_position, parent, 1, dir)
			"chain":
				_fx(vfx, hits[0].global_position, parent)
	# 날아가는 투사체가 있으면 닿을 때 피해, 없으면 바로
	var proj := str(def.get("proj", ""))
	# delay: 떨어지는 그림(메테오·낙뢰·송곳)이 땅에 닿는 순간에 피해.
	var delay := float(def.get("delay", 0.0))
	if proj != "":
		delay = _fly(proj, origin + Vector3.UP * 1.2, first.global_position + Vector3.UP * 1.0, parent)
	elif str(def.get("kind", "")) == "chain":
		_chain_lines(origin, hits, parent, color)
	if delay > 0.0:
		tree.create_timer(delay).timeout.connect(_land.bind(def, hits, center, dmg, dir, parent))
		if str(def.get("kind", "")) == "proj_aoe" and vfx != "":
			tree.create_timer(delay).timeout.connect(func(): if is_instance_valid(parent): _fx(vfx, center + Vector3.UP * 0.05, parent))
	else:
		_land(def, hits, center, dmg, dir, parent)
	_play_sound(def, origin, tree)
	return hits.size()


static func _land(def: Dictionary, hits: Array, center: Vector3, dmg: int, dir: Vector3, parent: Node) -> void:
	if not is_instance_valid(parent):
		return
	var hit_vfx := str(def.get("hit", ""))
	for e in hits:
		if not is_instance_valid(e) or not e.get("alive"):
			continue
		if hit_vfx != "":
			# 불 붙은 반복(발화)은 적을 따라다니게 적 아래에 붙인다.
			var burn_secs := float((def.get("burn", [0, 0]) as Array)[1])
			var host: Node = e if hit_vfx == "fx_burn" else parent
			_fx(hit_vfx, e.global_position + Vector3.UP * 1.0, host, maxi(1, int(burn_secs / 0.8)) if hit_vfx == "fx_burn" else 1, dir)
		if e.has_method("take_damage"):
			e.take_damage(dmg)
		if def.has("slow"):
			RangedSkills3D._slow(e, float(def.slow[0]), float(def.slow[1]))
		if def.has("stun"):
			stun(e, float(def.stun))
		if def.has("burn"):
			_burn(e, maxi(1, roundi(dmg * float(def.burn[0]))), float(def.burn[1]))
		if def.has("push"):
			_shove(e, e.global_position + dir * float(def.push), 0.3)
		if def.get("pull", false):
			_shove(e, e.global_position.lerp(Vector3(center.x, e.global_position.y, center.z), 0.6), 0.6)


## 경직: 그동안 움직이지도 공격하지도 않는다(EnemyActor3D._physics_process가 stun_until을 본다).
static func stun(e: Node, seconds: float) -> void:
	if not is_instance_valid(e):
		return
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	e.set_meta("stun_until", maxi(until, int(e.get_meta("stun_until", 0))))


static func is_stunned(e: Node) -> bool:
	return e.has_meta("stun_until") and Time.get_ticks_msec() < int(e.get_meta("stun_until"))


## 화상: 1초마다 per_tick 피해, seconds초 동안.
static func _burn(e: Node, per_tick: int, seconds: float) -> void:
	var tree := e.get_tree()
	for i in int(seconds):
		tree.create_timer(1.0 + i).timeout.connect(func():
			if is_instance_valid(e) and e.get("alive") and e.has_method("take_damage"):
				e.take_damage(per_tick))


static func _shove(e: Node3D, to: Vector3, seconds: float) -> void:
	var tw := e.create_tween()
	tw.tween_property(e, "global_position", Vector3(to.x, e.global_position.y, to.z), seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func _chain(near: Array, count: int) -> Array:
	var hits: Array = []
	var current: Node3D = near[0]
	var left: Array = near.duplicate()
	while current != null and hits.size() < count:
		hits.append(current)
		left.erase(current)
		var next: Node3D = null
		var best := 6.0
		for e in left:
			var d := WorldCoords3D.distance_xz(e.global_position, current.global_position)
			if d < best:
				best = d
				next = e
		current = next
	return hits


static func _chain_lines(origin: Vector3, hits: Array, parent: Node, color: Color) -> void:
	var from := origin + Vector3.UP * 1.2
	for e in hits:
		var to: Vector3 = e.global_position + Vector3.UP * 1.0
		RangedSkills3D.shot(from, to, parent, color)
		from = to


## 투사체 그림을 from→to로 날린다. 걸리는 초를 돌려준다.
static func _fly(proj: String, from: Vector3, to: Vector3, parent: Node) -> float:
	var flight := clampf(from.distance_to(to) / RangedSkills3D.ORB_SPEED, 0.12, 0.8)
	var p := _fx(proj, from, parent, 99, to - from)
	if p == null:
		return RangedSkills3D.orb(from, to, parent, Color.WHITE)
	var tw := p.create_tween()
	tw.tween_property(p, "global_position", to, flight)
	tw.tween_callback(p.queue_free)
	return flight


## 이펙트 그림은 카메라를 향해 기울어 서 있어, 기준점 아래(바닥 원·물결 아래쪽)가 땅에 묻혀 잘렸다. 땅에 가려지지 않게 그린다.
static func _fx(id: String, pos: Vector3, parent: Node, loops: int = 1, facing: Vector3 = Vector3.ZERO) -> VfxPlayer3D:
	var p := VFX.play(id, pos, parent, loops, facing)
	if p != null:
		p.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED  # 반투명 단계로 옮겨 땅 다음에 그린다
		p.no_depth_test = true
		p.render_priority = 10
	return p


static func _play_sound(def: Dictionary, origin: Vector3, tree: SceneTree) -> void:
	var audio := tree.root.get_node_or_null("AudioManager")
	if audio != null and audio.has_method("play_id") and str(def.get("element", "")) == "fire":
		audio.play_id("skill_fireball", origin)
