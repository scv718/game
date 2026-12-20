extends EnemyActor3D
class_name GhostActor3D

## TASK-025-2 Ghost Actor. 기존 EnemyActor3D의 전투 FSM(이동/교전/Gate Breach)을 그대로
## 재사용하되 다음만 변경한다.
##   - Ghost visual: 반투명/발광 처리로 일반 Enemy와 구분(TASK-017-3 최소 표현).
##   - 원본 identity: setup_ghost로 원본 DeathRecord id / source_uid를 보유한다.
##   - 사망 기록: _record_death를 오버라이드해 신규 DeathRecord를 만들지 않고(재귀 방지)
##     원본 record를 RESOLVED 처리한다. DAY cleanup/despawn은 queue_free 직접 호출이므로
##     record 상태를 바꾸지 않는다.
## 별도 anti-ghost 시스템은 만들지 않으며, Portal/Wave를 제어하지 않는다.

var source_record_id := ""
var source_uid := ""
## 죽은 아군의 외형(MercSprite3D look). 있으면 그 생김새의 망령 시트(보라 균열)로 나온다(2026-11-17).
var merc_look := ""


## Spawn Mix가 identity/기록 링크를 설정한다. add_child 전에 호출되므로 ghost visual은
## _ready(부모 _ready 완료 후)에서 적용한다.
func setup_ghost(p_id: String, p_name: String, p_direction: String, record_id: String, p_source_uid: String) -> void:
	setup(p_id, p_name, p_direction)
	source_record_id = record_id
	source_uid = p_source_uid
	add_to_group("ghosts_3d")


@onready var _identity_label: Label3D = $Visual/IdentityLabel


func _ready() -> void:
	super()
	_apply_ghost_visual()
	_apply_identity_feedback()
	if not rune_ids.is_empty():
		RuneAura3D.apply(self, Runes3D.resolve(used).active)


## 사망 시 ghosts_3d 그룹에서도 제거한다(부모 die()는 enemies_3d만 제거).
func die() -> void:
	if not alive:
		return
	remove_from_group("ghosts_3d")
	_drop_runes()
	super()


## 2026-11-18 룬: 살아 있을 때 낀 룬을 가지고 돌아온다(같은 효과·오오라). 잡히면 룬을 떨군다(마을 보관함으로).
## add_child 전에 불린다(능력치 배율은 역할 tick이 기준값을 잡기 전에 곱한다).
var rune_ids: Array = []
var used: Array = []


func apply_runes(raw: String, active := "") -> void:
	rune_ids = Array(raw.split(",", false)).filter(func(r): return Runes3D.is_rune(r))
	used = rune_ids if active.is_empty() else Array(active.split(",", false))
	rune_fx = Runes3D.effects_for(used)
	if rune_fx.is_empty():
		return
	armor *= Runes3D.guard_multiplier(rune_fx)
	attack_interval *= Runes3D.interval_multiplier(rune_fx)
	move_speed *= Runes3D.move_multiplier(rune_fx)
	if is_inside_tree():
		RuneAura3D.apply(self, Runes3D.resolve(used).active)


func _drop_runes() -> void:
	if rune_ids.is_empty():
		return
	var res := get_node_or_null("/root/VillageResources")
	if res != null:
		for r in rune_ids:
			res.add(Runes3D.res_key(r), 1)
	var names := PackedStringArray(rune_ids.map(func(r): return Runes3D.name_of(r)))
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null and hud.has_method("_event"):
		hud._event("망령이 룬을 떨궜다: %s" % ", ".join(names), false)
	rune_ids = []


## 일반 Enemy와 즉시 구분되도록 albedo tint + 발광을 적용한다(가독성을 해치지 않는
## 정도). headless dummy renderer에서 투명(shader) 전환으로 인한 renderer 경고를 피하기
## 위해 alpha/transparency 전환은 사용하지 않는다.
func _attach_sprite() -> AnimatedSprite3D:
	if merc_look != "":
		var sprite := MercSprite3D.attach(_visual, _body_mesh, merc_look, true)
		if sprite != null:
			return sprite
	return super()


## 살아 있을 때의 공격 방식(2026-11-17, 사용자: "공격방식은 살아생전과 똑같이").
## 원거리였으면 원거리 역할(거리를 두고 쏜다)·같은 사거리·같은 탄 색(보라 기운을 섞음). 능력치 배율은 건드리지 않는다.
const GHOST_SHOT_TINT := Color(0.75, 0.35, 1.0)


func apply_living_attack(meta: Dictionary) -> void:
	if bool(meta.get("ranged", false)):
		role = MonsterRoles3D.Role.RANGED
		set_meta("role", role)
		attack_range = float(meta.get("attack_range", attack_range))
		shot_color = Color.html(String(meta.get("shot_color", "ffffff"))).lerp(GHOST_SHOT_TINT, 0.45)
	elif meta.has("attack_range"):
		attack_range = float(meta.attack_range)


## 아군 시트는 서쪽 줄이 따로 있으므로 몬스터 시트처럼 좌우를 뒤집지 않는다.
## 공격 효과도 살아 있을 때와 같은 것(찌르기·베기 등)을 쓴다.
func _on_attack_visual(target: Node) -> void:
	if merc_look == "" or not (is_instance_valid(target) and target is Node3D):
		super(target)
		return
	MercSprite3D.play_attack(_sprite, target.global_position - global_position)
	var profiles := preload("res://scripts/mercenary_vfx_profiles_3d.gd")
	var effect: String = profiles.attack_for(merc_look)
	var hit: Vector3 = (target as Node3D).global_position + Vector3.UP * profiles.impact_height(effect)
	VFX.play(effect, hit, get_parent(), 1, (target as Node3D).global_position - global_position)


func _apply_ghost_visual() -> void:
	var mat := _body_mesh.get_surface_override_material(0)
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		sm.albedo_color = Color(0.55, 0.65, 1.0, 1.0)
		sm.emission_enabled = true
		sm.emission = Color(0.4, 0.6, 1.0)
		sm.emission_energy_multiplier = 1.3


## Ghost death는 신규 DeathRecord를 만들지 않고 원본 record를 RESOLVED 처리한다.
## 이로써 Ghost 재귀(무한 재등장)가 원천 차단된다. 원본 record가 없으면 안전 no-op.
func _record_death() -> void:
	var ledger: Node = get_node_or_null("/root/DeathLedger")
	if ledger != null and source_record_id != "":
		ledger.resolve(source_record_id, _current_death_day())


## TASK-025-3 Ghost Identity Feedback.
## 원본 DeathRecord를 DeathLedger에서 조회해 반환한다(없으면 null). 복사본이므로
## 외부에서 원본 record 상태를 우회 변경할 수 없다. debug/inspection 목적으로만 사용.
func get_source_record() -> DeathRecord:
	var ledger: Node = get_node_or_null("/root/DeathLedger")
	if ledger == null or source_record_id == "":
		return null
	return ledger.get_record(source_record_id)


## TASK-025-3: 원본 identity의 최소 확인 정보(이름/category/origin)를 반환한다.
## origin은 원본 record의 source_uid(고유 개체)와 사망일로 구성해 "이전에 죽었던
## 존재가 돌아왔음"을 debug/inspection으로 연결할 수 있게 한다. 원본 record가 없으면
## 이름/카테고리는 보유 필드로, origin만 비어 있는 정보를 반환한다(안전 no-op 아님).
func get_identity_info() -> Dictionary:
	var info := {
		"name": display_name,
		"category": "",
		"origin": "",
		"source_record_id": source_record_id,
		"source_uid": source_uid,
	}
	var record := get_source_record()
	if record == null:
		return info
	info["name"] = record.display_name if record.display_name != "" else display_name
	info["category"] = record.get_category()
	info["origin"] = "Day %d %s / uid=%s" % [
		record.death_day,
		record.get_death_phase_name(),
		record.source_uid,
	]
	return info


## TASK-025-3: 전투 중 원본 identity가 의미 있는 경우(이름 확인 가능) 컴팩트 nameplate
## Label3D를 갱신한다. 과도한 lore UI를 만들지 않고 이름 한 줄만 표시하며, 원본
## identity가 확인 불가하면 숨긴다. Ghost는 NIGHT 전투에만 존재하므로 nameplate도
## 전투 중에만 노출된다.
func _apply_identity_feedback() -> void:
	var label := _identity_label
	if label == null:
		return
	var info := get_identity_info()
	if info.get("name", "") == "":
		label.visible = false
		return
	label.text = info["name"]
	label.visible = true

