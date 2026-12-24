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
		RuneAura3D.apply(self, used)


## 사망 시 ghosts_3d 그룹에서도 제거한다(부모 die()는 enemies_3d만 제거).
func die() -> void:
	if not alive:
		return
	remove_from_group("ghosts_3d")
	_drop_runes()
	_drop_sword()
	TRAITS.give_back(self)
	super()


## 2026-11-18 룬: 살아 있을 때 낀 룬을 가지고 돌아온다(같은 효과·오오라). 잡히면 룬을 떨군다(마을 보관함으로).
## add_child 전에 불린다.
var rune_ids: Array = []
var used: Array = []


func apply_runes(raw: String, active := "") -> void:
	rune_ids = Array(raw.split(",", false)).filter(func(r): return Runes3D.is_rune(r))
	used = Runes3D.unique(rune_ids) if active.is_empty() else Array(active.split(",", false)).filter(func(r): return Runes3D.is_rune(r))
	rune_fx = Runes3D.effects_for(used.filter(Runes3D.is_live))
	if is_inside_tree():
		RuneAura3D.apply(self, used)


func _drop_runes() -> void:
	_give_runes(rune_ids, "망령이 룬을 떨궜다: %s")


## 아침까지 잡지 못한 망령은 룬에 든 원소의 절반(올림)만 남기고 떠난다. 원소로 나눌 수 없는 룬은 통째로 남긴다.
func leave_half() -> void:
	var letters: Array = []
	var whole: Array = []
	for id in rune_ids:
		var inside := Runes3D.elements_of(id)
		if inside.is_empty():
			whole.append(id)
		letters.append_array(inside)
	letters.shuffle()
	_give_runes(whole + letters.slice(0, ceili(letters.size() / 2.0)), "망령이 떠나며 룬의 절반을 남겼다: %s")


func _give_runes(ids: Array, text: String) -> void:
	rune_ids = []
	var res := get_node_or_null("/root/VillageResources")
	if ids.is_empty() or res == null:
		return
	for r in ids:
		res.add(Runes3D.res_key(r), 1)
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null and hud.has_method("_event"):
		hud._event(text % ", ".join(PackedStringArray(ids.map(func(r): return Runes3D.name_of(r)))), false)


## ── 3D 모습 (2026-12-23 사용자: "망령은 3D로") ──
## 용병은 MercModel3D(죽을 때 든 무기 그대로), 일반 병사는 MilitiaDisplay3D, 던전 몬스터는 던전 전투창과 같은 MonsterModel3D.
## 셋 다 ghost_body_3d 셰이더로 보랏빛을 입힌다. 3D 모델이 없는 외형(이브, 예전 저장의 비앙)만 도트 망령 시트를 쓴다.
const BODY := preload("res://shaders/ghost_body_3d.gdshader")
const LINE := Vector3(0.5, 0.16, 0.95)
const LINE_WIDTH := MercModel3D.OUTLINE * MercModel3D.HEIGHT
const STAGE := "res://scripts/dungeon_battle_stage.gd"

var _merc: MercModel3D = null
var _militia: MilitiaDisplay3D = null
var _body_mats: Array[ShaderMaterial] = []
var _struck := false   # 준비 동작이 닿는 자세까지 왔다


func _has_figure() -> bool:
	return _merc != null or _militia != null


## 던전 몬스터 기록의 전투창 외형. 던전 몬스터가 아니면 빈 문자열.
static func _monster_look(record: DeathRecord) -> String:
	if record == null or record.source_kind != DeathRecord.SourceKind.ENEMY:
		return ""
	var stage: Script = load(STAGE)
	if record.class_or_type == "warden" and record.source_uid.begins_with("dungeon:ne_crypt:"):
		return stage.CRYPT_WARDEN
	return stage.ENEMY_LOOKS.get(record.class_or_type, "")


## 이 기록들이 망령으로 나올 때 읽을 모델 파일(GhostSpawnMix가 낮에 미리 읽는다).
static func model_paths(records: Array) -> Array:
	var looks := {}
	var monsters := {}
	for record: DeathRecord in records:
		looks[str(record.metadata.get("sprite_look", ""))] = true
		looks[MercSwords3D.borrowed_by_id(record.source_uid)] = true
		monsters[_monster_look(record)] = true
	return look_paths(looks, monsters)


## 이 외형의 용병·부대원(looks)과 몬스터(monsters)가 나올 때 읽을 모델 파일.
static func look_paths(looks: Dictionary, monsters: Dictionary) -> Array:
	var paths: Array = load(STAGE).model_paths(looks.keys()).filter(func(path): return not path.begins_with(MonsterModel3D.DIR))
	for look in monsters:
		if MonsterModel3D.RIGS.LOOKS.has(look):
			for part in [look] + MonsterModel3D.RIGS.LOOKS[look][3].values():
				if ResourceLoader.exists("%s%s/%s.glb" % [MonsterModel3D.DIR, look, part]):
					paths.append("%s%s/%s.glb" % [MonsterModel3D.DIR, look, part])
	for key in [MilitiaDisplay3D.SPEAR, MilitiaDisplay3D.ARCHER]:
		if looks.has(key):
			for part in ["", "_bow", "_quiver", "_arrow", "_pole", "_shield"]:
				if ResourceLoader.exists(MilitiaDisplay3D.DIR + key + part + ".glb"):
					paths.append(MilitiaDisplay3D.DIR + key + part + ".glb")
	return paths


func _attach_monster_model() -> MonsterModel3D:
	var model := MonsterModel3D.attach(_visual, _body_mesh, _monster_look(get_source_record()))
	if model != null:
		_haunt(model)
	return model


func _attach_sprite() -> AnimatedSprite3D:
	if merc_look == "":
		return super()
	_merc = MercModel3D.attach(_visual, _body_mesh, merc_look, MercSwords3D.borrowed_by_id(source_uid))
	if _merc == null:
		_militia = MilitiaDisplay3D.attach(_visual, _body_mesh, merc_look)
	if _has_figure():
		_haunt(_merc if _merc != null else _militia)
		return null
	var sprite := MercSprite3D.attach(_visual, _body_mesh, merc_look, true)
	return sprite if sprite != null else super()


## 몸과 무기의 재질을 망령 재질로 바꾼다.
func _haunt(model: Node3D) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mi.get_surface_override_material_count():
			var src := mi.get_active_material(i)
			var mat := ShaderMaterial.new()
			mat.shader = BODY
			if src is ShaderMaterial:
				mat.set_shader_parameter("tex", src.get_shader_parameter("tex"))
				mat.set_shader_parameter("tint", src.get_shader_parameter("tint"))
				mat.next_pass = src.next_pass
			elif src is StandardMaterial3D:
				mat.set_shader_parameter("tex", src.albedo_texture)
				mat.set_shader_parameter("tint", src.albedo_color)
			if mat.next_pass == null:
				mat.next_pass = MercModel3D._outline_material(LINE_WIDTH / maxf(0.001, mi.global_basis.get_scale().x))
			mat.next_pass.set_shader_parameter("line_col", LINE)
			mi.set_surface_override_material(i, mat)
			_body_mats.append(mat)


func _paint(key: StringName, value: Variant) -> void:
	for mat in _body_mats:
		mat.set_shader_parameter(key, value)


func _set_visual_tint(tint: Color) -> void:
	if _body_mats.is_empty():
		super(tint)
	else:
		_paint(&"shade", tint)


func _apply_hit_visual() -> void:
	super()
	_paint(&"flash", 0.55)


func _tick_hit_flash(delta: float) -> void:
	super(delta)
	if _hit_flash_left <= 0.0:
		_paint(&"flash", 0.0)


## 지금 때리는 상대(용병, 성문, 거점, 시설).
func _foe() -> Node3D:
	var foe: Variant = null
	match state:
		EnemyState.ATTACK: foe = _target
		EnemyState.GATE_ATTACK: foe = _gate_target
		EnemyState.CORE_ATTACK: foe = _core_target
		EnemyState.STRUCTURE_ATTACK: foe = _structure_target
	return foe as Node3D if is_instance_valid(foe) else null


## 적의 판단은 몇 틱에 한 번이라(CALM_SLICE) 남은 시간에서 건너뛴 만큼을 뺀다.
func _wait_left() -> float:
	return maxf(0.0, _attack_cd - _slice_debt)


## 판단을 건너뛰는 틱에도 동작은 매 틱 잇는다. 준비 동작은 다음 공격 시각에 닿는 자세가 되게 미리 시작한다.
func _physics_process(delta: float) -> void:
	super(delta)
	if alive:
		TRAITS.tick(self, delta)
	if _merc == null or not alive:
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	_merc.update(speed, delta)
	var foe := _foe() if speed <= MercModel3D.MOVE_THRESHOLD else null
	if foe == null:
		_struck = false
	elif not _struck:
		_struck = _merc.ready_to_strike(foe, _wait_left(), attack_interval)


func _process(delta: float) -> void:
	if _militia != null and alive:
		_militia.advance(Vector2(velocity.x, velocity.z).length(), delta, _wait_left(), attack_interval, _foe(), attack_range)
		if _militia.arrow != null:   # 쏜 뒤에는 감춘다. 날아가는 화살은 RangedSkills3D.shot이 그린다
			_militia.arrow.visible = not _militia._recovering


func _drop_sword() -> void:
	var fallen := MercSwords3D.find(source_uid)
	var keeper := MercSwords3D.find(MercSwords3D.owner_of(fallen)) if fallen != null else null
	if keeper == null or keeper == fallen or not keeper.alive:
		return
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null and hud.has_method("_event"):
		hud._event("망령이 %s을 떨궜다. 용병 창의 장비에서 되찾을 수 있습니다" % MercSwords3D.name_of(keeper.id), false)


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


## 거인 사냥꾼과 자만한 망령은 고른 상대를 멀리까지 쫓는다.
func _chases() -> bool:
	return super() or traits.has("giant_slayer") or traits.has("arrogant")


## 도트 망령: 아군 시트는 서쪽 줄이 따로 있으므로 몬스터 시트처럼 좌우를 뒤집지 않는다.
## 공격 효과도 살아 있을 때와 같은 것(찌르기·베기 등)을 쓴다.
func _on_attack_visual(target: Node) -> void:
	TRAITS.snatch(self)
	if merc_look == "" or not (is_instance_valid(target) and target is Node3D):
		super(target)
		return
	if _merc != null:
		if not _struck:   # 만나자마자 때리는 첫 공격: 준비 동작 없이 닿는 자세부터 보인다
			_merc.cancel_windup()
			_merc.play_attack(attack_interval, true)
		_struck = false
	elif _militia != null:
		_militia.strike(target as Node3D, attack_interval)
	else:
		MercSprite3D.play_attack(_sprite, target.global_position - global_position)
	var profiles := preload("res://scripts/mercenary_vfx_profiles_3d.gd")
	var effect: String = profiles.attack_for(merc_look)
	var hit: Vector3 = (target as Node3D).global_position + Vector3.UP * profiles.impact_height(effect)
	VFX.play(effect, hit, get_parent(), 1, (target as Node3D).global_position - global_position)


## 일반 Enemy와 즉시 구분되도록 albedo tint + 발광을 적용한다(가독성을 해치지 않는
## 정도). headless dummy renderer에서 투명(shader) 전환으로 인한 renderer 경고를 피하기
## 위해 alpha/transparency 전환은 사용하지 않는다.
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
	# 3D 몸의 머리 위로 올리고 게임 거리에서 읽히는 크기로 키운다.
	var tall := _monster_model.display_height if _monster_model != null else MercModel3D.HEIGHT * 1.25
	if _monster_model != null or merc_look != "":
		label.position.y = tall + 0.8
		label.pixel_size = 0.014
		label.modulate = Color(0.88, 0.8, 1.0)
	label.visible = true
	var worn := traits.keys().filter(func(id): return TRAITS.TRAITS.has(id))
	if not worn.is_empty():
		TRAITS.tag(label, worn)

