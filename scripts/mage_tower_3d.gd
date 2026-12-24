extends WatchTower3D
class_name MageTower3D

## 마력탑(2026-12-11 사용자: "성벽의 크로스보우/발리스타 외에 마법사 용병을 배치해 쓰는 마법구 방어 시설").
## - 감시탑과 같은 틀(WatchTower3D): 한 명만, 낮에만 배치·해제, 오른 정예는 그 밤 땅으로 출전하지 않는다,
##   공성 대상(TOWER_HP)·파손 모델·저장(to_snapshot)도 그대로. 노드 이름도 "WatchTower"라 저장·수리 경로를 같이 탄다.
## - 다른 점: 마법사만 오른다(일반병·궁수 불가). 마법사가 없으면 구슬이 꺼져 있고 쏘지 않는다.
## - 밤에 마법사의 기본 공격이 구슬을 거쳐 증폭된다: 사거리 ORB_RANGE, 맞은 자리 둘레 ORB_SPLASH 안 적 모두에게
##   공격력 x ORB_POWER(범위 피해). 속성 스킬은 감시탑과 같이 쿨타임마다 자동.
## 밸런스 값은 모두 임시(2026-12-11, 확정 기획 없음).

const ORB_RANGE := 30.0      # 임시: 감시탑 마법사 24보다 길게
const ORB_SPLASH := 3.5      # 임시
const ORB_POWER := 1.0       # 임시: 범위 안 적마다 공격력 x1
const ORB_COLOR := Color("8fc8ff")
## 구슬 중심(모델 좌표 x MODEL_SCALE). Blender build_mage_tower.py의 ORB_Z 8.3, ORB_Y 0.7(뒤쪽 = Godot -Z).
const ORB_LOCAL := Vector3(0, 8.3 * WatchTower3D.MODEL_SCALE, -0.7 * WatchTower3D.MODEL_SCALE)
const FAMILY := "mage_tower"

var _orb: MeshInstance3D
var _orb_mat: StandardMaterial3D
var _orb_light: OmniLight3D
var _flash := 0.0
var _t := 0.0


func _ready() -> void:
	super()
	(get_node("Interact") as Interactable3D).prompt = "마력탑"
	_build_orb()


func title() -> String:
	return "마력탑"


func _build_orb() -> void:
	_orb = MeshInstance3D.new()
	_orb.name = "Orb"
	var sphere := SphereMesh.new()
	sphere.radius = 0.75
	sphere.height = 1.5
	sphere.radial_segments = 12
	sphere.rings = 6
	_orb.mesh = sphere
	_orb_mat = StandardMaterial3D.new()
	_orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_orb_mat.emission_enabled = true
	_orb.material_override = _orb_mat
	_orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_orb.position = ORB_LOCAL
	add_child(_orb)
	_orb_light = OmniLight3D.new()
	_orb_light.light_color = ORB_COLOR
	_orb_light.omni_range = 9.0
	_orb_light.shadow_enabled = false
	_orb.add_child(_orb_light)
	_update_orb()


## 마법사가 있으면 밝게(밤엔 더), 없으면 꺼진 돌빛. 쏠 때 잠깐 번쩍인다.
func _update_orb() -> void:
	if _orb == null:
		return
	var lit := elite_id != "" and is_active()
	var glow := (0.0 if not lit else (1.6 if _is_day() else 2.6 + 0.5 * sin(_t * 3.0))) + _flash * 4.0
	_orb_mat.albedo_color = ORB_COLOR.darkened(0.15) if lit else Color("5b6470")
	_orb_mat.emission = ORB_COLOR if lit else Color("3a4250")
	_orb_mat.emission_energy_multiplier = maxf(glow, 0.2)
	_orb_light.visible = lit
	_orb_light.light_energy = glow * 0.6
	_orb.visible = not SiegeTarget3D.is_destroyed(get_parent()) and not SiegeTarget3D.is_destroyed(self)
	_orb.position = ORB_LOCAL + Vector3(0, 0.15 * sin(_t * 1.7) if lit else 0.0, 0)


func _process(delta: float) -> void:
	_t += delta
	_flash = maxf(0.0, _flash - delta * 3.0)
	_update_orb()


func orb_position() -> Vector3:
	return _orb.global_position if _orb != null else top_position()


# ── 파손 모델(mage_tower_100/70/30/0) ─────────────────────────

func _setup_damage_visual() -> void:
	if not is_inside_tree() or get_node_or_null("DamagePresentation") != null:
		return
	var presentation := BUILDING_DAMAGE.attach(self, FAMILY)
	presentation.scale = Vector3.ONE * MODEL_SCALE
	presentation._original = _tower_model()
	presentation.set_integrity(float(SiegeTarget3D.current_hp(self)) / maxf(SiegeTarget3D.max_hp(self), 1))


func _tower_model() -> Node3D:
	var holder := get_parent()
	if holder == null:
		return null
	for child in holder.get_children():
		if child is Node3D and child != self and str(child.scene_file_path).contains(FAMILY):
			return child
	return null


# ── 배치: 마법사만 ───────────────────────────────────────────

func soldier_block_reason() -> String:
	return "마법사만 오를 수 있습니다"


func eligible_elites() -> Array:
	return super().filter(func(m): return m.merc_class == MercenaryData.MercClass.MAGE)


func station_block_reason(merc_id: String) -> String:
	var merc: MercenaryData = _roster().get_mercenary(merc_id)
	if merc != null and merc.merc_class != MercenaryData.MercClass.MAGE:
		return "마법사만 오를 수 있습니다"
	return super(merc_id)


func from_snapshot(data: Dictionary) -> void:
	super(data)
	if soldiers > 0 or (get_elite() != null and get_elite().merc_class != MercenaryData.MercClass.MAGE):
		soldiers = 0
		elite_id = ""
		_changed()


# ── 전투: 구슬 범위 공격 ─────────────────────────────────────

## 가장 가까운 적 자리에 구슬을 떨어뜨려 둘레 ORB_SPLASH 안의 적 모두에게 피해. 맞힌 적 수를 돌려준다.
func fire_elite() -> int:
	var elite := get_elite()
	if elite == null or elite.merc_class != MercenaryData.MercClass.MAGE:
		return 0
	var origin := orb_position()
	var targets := RangedSkills3D.enemies_in_range(get_tree(), origin, ORB_RANGE)
	if targets.is_empty():
		return 0
	var aim: Node3D = targets[0]
	var center := aim.global_position
	var hit := RangedSkills3D.enemies_in_range(get_tree(), center, ORB_SPLASH)
	var prep := get_tree().get_first_node_in_group("night_prep")   # 비전 가루로 충전한 밤(night_prep_3d.gd)
	var dmg := roundi(elite.attack_damage * ORB_POWER * (prep.CHARGE_POWER if prep != null and prep.is_charged(self) else 1.0))
	var action := Runes3D.Combat.action(self, false)
	for e in hit:
		if e.has_method("take_damage"):
			Runes3D.Combat.direct(action, e, dmg)
	var parent := _world_parent()
	var flight := RangedSkills3D.orb(origin, center + Vector3.UP, parent, ORB_COLOR)
	if is_instance_valid(parent) and parent.is_inside_tree():
		# 터지는 빛은 구슬이 닿을 때. 트윈을 월드에 매달아 월드와 함께 사라지게 한다.
		parent.create_tween().tween_callback(func(): VfxPlayer3D.play("arcane_bolt_rare", center + Vector3.UP, parent)).set_delay(flight)
	SoundBank.play(self, "merc_magic_cast", origin)
	_flash = 1.0
	_play_attack(_elite_sprite, aim)
	return hit.size()
