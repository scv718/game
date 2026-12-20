extends RefCounted
class_name RangedSkills3D

## 원거리 공격·스킬 (2026-11-05).
## - 궁수·마법사는 땅에서도 멀리서 쏜다(사거리 RANGE). 화살·마력탄은 눈에 보이는 투사체로 날아간다.
## - 감시탑에 올린 원거리 정예는 등급별 스킬 1개를 쿨타임마다 자동으로 쓴다(레어 이상).
##   일반 등급은 스킬이 없다. 수치는 프로토타입 값이다.

const FX := preload("res://scripts/vfx/skill_playback.gd")

## 땅에서의 사거리(유닛). 근접 사거리는 3.25, 캐릭터 폭은 약 3.
## 2026-11-19 사용자: "마법사랑 궁수 사거리가 너무 짧다, 창이랑 똑같아 보인다" → 9/8에서 20/17로.
const RANGE := {MercenaryData.MercClass.ARCHER: 30.0, MercenaryData.MercClass.MAGE: 17.0, MercenaryData.MercClass.HEALER: 14.0}
## 감시탑 위에서의 사거리(높이 덕분에 땅보다 더 멀리 본다).
const TOWER_RANGE := 24.0
const TOWER_ARCHER_RANGE := 34.0
## 투사체 속도(유닛/초). 2026-11-19: "화살 날아가는 게 너무 짧아 안 보인다" → 느리고 굵게(전엔 거리/40초, 최대 0.4초).
const SHOT_SPEED := 28.0
const ORB_SPEED := 22.0

## 등급별 스킬. kind: pierce(일직선 관통) / multi(가까운 N명) / rain(가장 붐비는 곳 범위) /
## single(한 명에게 큰 피해) / chain(튀는 번개) / nova(범위 피해 + 둔화) / meteor(큰 범위)
## 2026-12-06 사용자: 레전더리는 고유 스킬 캐릭터(란·셀레나·발테르·카르딘) 몫이라 예전 표를 한 단계씩 내림.
## 예전 유니크(다중 사격·연쇄 번개)는 뺌(연발 다중 사격·번개 속성 공용과 겹침). 레전더리는 에픽 스킬을 쓴다(skill_of).
const SKILLS := {
	MercenaryData.MercClass.ARCHER: {
		"rare": {"name": "관통 사격", "kind": "pierce", "sfx": "skill_arrow_volley", "power": 2.0, "count": 3, "cooldown": 8.0, "vfx": "piercing_thrust"},
		"unique": {"name": "연발 다중 사격", "kind": "multi", "sfx": "skill_arrow_volley", "power": 1.6, "count": 5, "cooldown": 10.0, "vfx": "piercing_thrust"},
		"epic": {"name": "화살비", "kind": "rain", "sfx": "skill_arrow_volley", "power": 2.5, "radius": 5.0, "cooldown": 14.0, "vfx": "arrow_rain"},
	},
	MercenaryData.MercClass.MAGE: {
		"rare": {"name": "화염창", "kind": "single", "power": 3.5, "cooldown": 8.0, "vfx": "fire_lance_rare"},
		"unique": {"name": "서리 감옥", "kind": "nova", "sfx": "skill_ice", "power": 1.6, "radius": 4.5, "slow": 0.5, "slow_time": 3.0, "cooldown": 12.0, "vfx": "frost_prison_unique"},
		"epic": {"name": "유성우", "kind": "meteor", "power": 3.0, "radius": 6.0, "cooldown": 16.0, "vfx": "meteor_shower_legendary"},
	},
}


## 직업·등급의 예전 스킬. 레전더리 줄은 없어서 에픽 것을 쓴다(고정 등급 없는 캐릭터가 레전더리로 나올 때).
static func skill_of(merc_class: int, grade: String) -> Dictionary:
	var by: Dictionary = SKILLS.get(merc_class, {})
	return by.get(grade, by.get("epic", {}) if grade == "legendary" else {})
const SHOT_COLORS := {MercenaryData.MercClass.ARCHER: Color("e8d9a8"), MercenaryData.MercClass.MAGE: Color("8fc8ff"), MercenaryData.MercClass.HEALER: Color("9ff0a8")}


static func range_for(merc_class: int) -> float:
	return float(RANGE.get(merc_class, 0.0))


static func skill_for(merc: MercenaryData) -> Dictionary:
	if merc == null or not merc.is_shooter():
		return {}
	return skill_of(merc.merc_class, str(merc.get_meta("grade", "common")))


static func living_enemies(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group("enemies_3d").filter(func(e): return is_instance_valid(e) and e.get("alive") != false)


static func enemies_in_range(tree: SceneTree, origin: Vector3, reach: float) -> Array:
	var out := EnemyGrid3D.near(tree, origin, reach)   # 2026-11-24 성능: 적 전체 대신 격자로
	out.sort_custom(func(a, b): return WorldCoords3D.distance_xz(a.global_position, origin) < WorldCoords3D.distance_xz(b.global_position, origin))
	return out


## 기본 원거리 공격의 도착 시점. 표현 방식과 무관하게 원래 속도와 최소·최대 시간을 공유한다.
static func flight_time(from: Vector3, to: Vector3, magic: bool) -> float:
	if magic:
		return clampf(from.distance_to(to) / ORB_SPEED, 0.15, 1.0)
	return clampf(from.distance_to(to) / SHOT_SPEED, 0.12, 0.8)


## 화살(가늘고 긴 빛 막대)이 날아간다. 날아가는 시간(초)을 돌려준다(맞는 순간에 피해를 주려면 이만큼 기다린다).
static func shot(from: Vector3, to: Vector3, parent: Node, color: Color) -> float:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return 0.0
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.24, 0.24, 1.9)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	mesh.global_position = from
	if from.distance_to(to) > 0.01:
		mesh.look_at_from_position(from, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var flight := flight_time(from, to, false)
	var tween := mesh.create_tween()
	tween.tween_property(mesh, "global_position", to, flight)
	tween.tween_callback(mesh.queue_free)
	return flight


## 마력 구슬(마법사 기본 공격): 빛나는 구슬이 천천히 날아가며 작게 맥동한다. 날아가는 시간(초)을 돌려준다.
static func orb(from: Vector3, to: Vector3, parent: Node, color: Color) -> float:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return 0.0
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.6
	sphere.height = 1.2
	sphere.radial_segments = 10
	sphere.rings = 6
	mesh.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.lightened(0.3)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	mesh.global_position = from
	var flight := flight_time(from, to, true)
	var tween := mesh.create_tween()
	tween.tween_property(mesh, "global_position", to, flight).set_trans(Tween.TRANS_SINE)
	var pulse := mesh.create_tween().set_loops(int(ceil(flight / 0.2)))
	pulse.tween_property(mesh, "scale", Vector3.ONE * 1.25, 0.1)
	pulse.tween_property(mesh, "scale", Vector3.ONE, 0.1)
	tween.tween_callback(mesh.queue_free)
	return flight


## 스킬을 쓴다. 맞은 적 수를 돌려준다(쓸 대상이 없으면 0, 쿨타임을 쓰지 않는다).
static func cast(skill: Dictionary, origin: Vector3, base_damage: int, reach: float, parent: Node, caster: Node3D = null) -> int:
	if skill.is_empty() or not is_instance_valid(parent) or not parent.is_inside_tree():
		return 0
	var tree := parent.get_tree()
	var near := enemies_in_range(tree, origin, reach)
	if near.is_empty():
		return 0
	var action: Dictionary = skill.get("rune_action", Runes3D.Combat.action(caster))
	var dmg := maxi(1, roundi(base_damage * float(skill.get("power", 1.0))))
	var vfx := str(skill.get("vfx", "hit_spark"))
	var hits: Array = []
	match str(skill.get("kind", "")):
		"single":
			hits = [near[0]]
		"multi":
			hits = near.slice(0, int(skill.get("count", 3)))
		"pierce":
			# 가장 가까운 적 방향으로 일직선(폭 1.2) 위의 적을 count명까지 꿰뚫는다.
			var dir := Vector2(near[0].global_position.x - origin.x, near[0].global_position.z - origin.z).normalized()
			for e in near:
				var rel := Vector2(e.global_position.x - origin.x, e.global_position.z - origin.z)
				if rel.dot(dir) > 0.0 and absf(rel.cross(dir)) <= 1.2:
					hits.append(e)
				if hits.size() >= int(skill.get("count", 3)):
					break
		"chain":
			var current: Node3D = near[0]
			var left: Array = near.duplicate()
			while current != null and hits.size() < int(skill.get("count", 4)):
				hits.append(current)
				left.erase(current)
				var next: Node3D = null
				var best := 5.0
				for e in left:
					var d := WorldCoords3D.distance_xz(e.global_position, current.global_position)
					if d < best:
						best = d
						next = e
				current = next
		"rain", "nova", "meteor":
			var center := _densest(near, float(skill.get("radius", 4.0)))
			hits = EnemyGrid3D.near(tree, center, float(skill.get("radius", 4.0)))
			var radius := float(skill.get("radius", 4.0))
			match skill.kind:
				"rain":
					FX.Projectile.rain(parent, center, radius, 0.18)
				"nova":
					ElementSkills3D._frost_prison(center, radius, float(skill.get("slow_time", 3.0)), parent)
				"meteor":
					FX.Fire.fall(parent, center, radius, 0.15, true)
					ElementSkills3D._meteor_ground(center, radius, parent)
	# 등급별 예전 스킬은 원래의 즉시 피해를 유지한다. 공용 이펙트가 정한 시간은 그림에만 쓴다.
	var source := FX.Contact.source(caster, origin + Vector3.UP * 1.2, origin.direction_to(near[0].global_position))
	if not hits.is_empty():
		match skill.kind:
			"chain":
				FX.Lightning.chain(parent, source, hits)
			"single":
				FX.lance(parent, source, FX.Contact.body(hits[0]), "fire", caster)
			"multi", "pierce":
				var pierce: bool = skill.kind == "pierce"
				for enemy in ([hits.back()] if pierce else hits):
					var time := flight_time(origin, enemy.global_position + Vector3.UP, false)
					FX.Projectile.fly(parent, source, FX.Contact.body(enemy), time, "pierce" if pierce else "arrow", 1.0, enemy, 0.0, 3.0, caster)
	# 2026-11-24: 화염 계열 마법(화염창·유성우)은 파이어볼 소리.
	# 2026-12-10: 그 밖은 표의 "sfx" 키(궁수 관통·다중·화살비, 서리 감옥).
	var sfx := "skill_fireball" if vfx.begins_with("fire") or vfx.begins_with("meteor") else str(skill.get("sfx", ""))
	if not hits.is_empty() and sfx != "":
		var audio := tree.root.get_node_or_null("AudioManager")
		if audio != null and audio.has_method("play_id"):
			audio.play_id(sfx, origin)
	for e in hits:
		if not is_instance_valid(e):
			continue
		if skill.kind in ["single", "multi", "pierce", "rain"]:
			FX.Contact.burst(parent, FX.Contact.body(e), "fire" if skill.kind == "single" else "sun", 0.66)
		if skill.has("slow"):
			_slow(e, float(skill["slow"]), float(skill.get("slow_time", 3.0)))
		if e.has_method("take_damage"):
			Runes3D.Combat.direct(action, e, dmg)
	return hits.size()


## 적이 가장 많이 모인 곳(반경 안 적 수가 가장 많은 적의 위치).
static func _densest(enemies: Array, radius: float) -> Vector3:
	var best: Vector3 = enemies[0].global_position
	var best_n := 0
	for e in enemies:
		var n := 0
		for o in enemies:
			if WorldCoords3D.distance_xz(e.global_position, o.global_position) <= radius:
				n += 1
		if n > best_n:
			best_n = n
			best = e.global_position
	return best


## 적 이동 속도를 잠시 낮춘다(원래 속도는 meta에 두고 시간이 지나면 되돌린다. 겹쳐 걸려도 한 번만 느려진다).
static func _slow(enemy: Node, factor: float, seconds: float) -> void:
	if not "move_speed" in enemy:
		return
	if enemy.has_meta("base_move_speed"):
		if float(enemy.get_meta("slow_factor")) < factor:
			return
		enemy.set_meta("slow_factor", factor)
		enemy.move_speed = float(enemy.get_meta("base_move_speed")) * factor
	else:
		enemy.set_meta("base_move_speed", enemy.move_speed)
		enemy.set_meta("slow_factor", factor)
		enemy.move_speed = float(enemy.move_speed) * factor
	enemy.set_meta("slow_token", int(enemy.get_meta("slow_token", 0)) + 1)
	var token: int = enemy.get_meta("slow_token")
	var id := enemy.get_instance_id()  # 노드를 람다에 잡으면 둔화 중 죽은 적마다 "Lambda capture was freed" 에러가 난다
	enemy.get_tree().create_timer(seconds, false).timeout.connect(func():
		var en := instance_from_id(id)
		if is_instance_valid(en) and en.get_meta("slow_token", -1) == token and en.has_meta("base_move_speed"):
			en.move_speed = float(en.get_meta("base_move_speed"))
			en.remove_meta("base_move_speed"))
