extends RefCounted
class_name ImmortalKnight3D

## 발테르(immortal_knight) "불멸의 기사"(2026-12-06 사용자 컨셉, 수치 초안). 맞을수록 강해지는 보호막 반격 탱커.
## 칸(ElementSkills3D.LOOK_SKILLS): 불멸의 갑주(패시브) · 파멸의 반격(발동) · 대지 분쇄 · 기사의 맹세(패시브) · 죽음을 거부하는 자(발동).
## 발동(kind "trigger")은 try_cast가 쓰지 않고 여기서 조건이 맞을 때 쓴다. 쿨타임은 액터의 _skill_cds를 같이 쓴다.
## 사망·망령 귀환은 그대로: 불멸 상태가 끝나면 보통처럼 죽을 수 있다.

const FX := preload("res://scripts/vfx/skill_playback.gd")
const Guard := preload("res://scripts/vfx/skill_guard.gd")
const LEG := preload("res://scripts/vfx/skill_pro_legend.gd")   # 6묶음 새 그림(PRO.legacy면 안 씀)
const LOOK := "immortal_knight"
const SHIELD_RATIO := 0.3        # 불멸의 갑주: 최대 체력의 30%
const SHIELD_REGEN_DELAY := 3.0  # 맞지 않은 지 3초부터
const SHIELD_REGEN := 0.2        # 초당 보호막 최대치의 20%
## 2026-12-06 사용자: 갑주 범위를 크게, 우리 용병·부대 병사도 받되 남은 10%. 반격은 발테르 본인 갑주가 깨질 때만.
const ALLY_RADIUS := 16.0
const ALLY_RATIO := 0.1
const ALLY_UNTIL_META := "vk_ally_until"   # 발테르 범위 안에 있다고 마지막으로 확인된 때 + 여유(벗어나면 사라짐)
const ALLY_AURA_NAME := "KnightAegisAlly"
const OATH_RADIUS := 8.0
const OATH_SHARE := 0.3          # 기사의 맹세: 주변 아군 피해의 30%를 대신 받는다
const SHIELD_META := "vk_shield"
const LAST_HIT_META := "vk_last_hit"
const UNDYING_META := "vk_undying_until"
const AURA_NAME := "KnightAegis"
const UNDYING_AURA_NAME := "KnightUndying"


## 몸 가운데: 카메라가 거의 내려다봐서 월드 위쪽은 화면에서 거의 안 움직인다. 스프라이트는 카메라를 보고 서 있으니 카메라 위쪽으로 올린다.
static func body_center(actor: Node3D, height := 3.5) -> Vector3:
	var cam := actor.get_viewport().get_camera_3d() if actor.is_inside_tree() else null
	return actor.global_position + (cam.global_basis.y if cam != null else Vector3.UP) * height


static func is_knight(actor: Node) -> bool:
	if not is_instance_valid(actor):
		return false
	var m = actor.get("merc_data")
	return m != null and MercSprite3D.look_for(m.id) == LOOK


static func shield_max(actor: Node) -> int:
	var m: MercenaryData = actor.get("merc_data")
	if not ElementSkills3D.has_unlocked(m, "k_aegis"):
		return 0
	return roundi(m.max_hp * SHIELD_RATIO + 0.000001)


static func shield(actor: Node) -> float:
	return float(actor.get_meta(SHIELD_META, float(shield_max(actor))))


## 액터가 매 프레임 부른다: 보호막 재생 + 보호막·불멸 그림 유지.
static func tick(actor: Node3D, delta: float) -> void:
	if not is_knight(actor):
		# 기사가 먼저 전장을 떠나도 마지막으로 보호받던 아군에 윤곽선이 남지 않게 한다.
		if actor.has_meta(ALLY_UNTIL_META) and Time.get_ticks_msec() > int(actor.get_meta(ALLY_UNTIL_META)):
			_keep_outline(actor, false, 0.0)
			actor.remove_meta(ALLY_UNTIL_META)
		return
	var mx := shield_max(actor)
	if mx <= 0:
		return
	var s := shield(actor)
	var since := (Time.get_ticks_msec() - int(actor.get_meta(LAST_HIT_META, 0))) / 1000.0
	if since >= SHIELD_REGEN_DELAY and s < mx:
		s = minf(float(mx), s + mx * SHIELD_REGEN * delta)
	actor.set_meta(SHIELD_META, s)
	_keep_aura(actor, AURA_NAME, "knight_aegis", s >= 1.0, clampf(s / mx, 0.35, 1.0))
	_tick_allies(actor, delta)
	_keep_aura(actor, UNDYING_AURA_NAME, "knight_undying", undying_active(actor), 0.75)   # 안의 발테르가 비치게


## 범위 안 아군(용병·부대 병사): 최대 체력 10% 보호막을 같은 규칙으로 재생하고 작은 갑주를 보여 준다.
static func _tick_allies(knight: Node3D, delta: float) -> void:
	var now := Time.get_ticks_msec()
	for m in knight.get_tree().get_nodes_in_group("mercenaries_3d"):
		if m == knight or m.get("alive") == false or m.get("merc_data") == null or is_knight(m):
			continue
		var inside := WorldCoords3D.distance_xz(m.global_position, knight.global_position) <= ALLY_RADIUS
		if inside:
			m.set_meta(ALLY_UNTIL_META, now + 500)
		var mx := ally_shield_max(m)
		var s := float(m.get_meta(SHIELD_META, float(mx)))
		var since := (now - int(m.get_meta(LAST_HIT_META, 0))) / 1000.0
		if since >= SHIELD_REGEN_DELAY and s < mx:
			s = minf(float(mx), s + mx * SHIELD_REGEN * delta)
		m.set_meta(SHIELD_META, s)
		_keep_outline(m, mx > 0 and s >= 1.0, clampf(s / maxf(1.0, mx), 0.25, 0.55))


## 2026-12-06 사용자: 보호막 받은 아군은 큰 그림 대신 같은 색(은빛)으로 캐릭터를 따라 은은한 선만(오오라).
## 캐릭터 스프라이트 아래에 같은 칸을 쓰는 Sprite3D를 두고 sprite_aura_outline 셰이더로 바깥 선만 그린다. 살짝 숨 쉬듯 진하기가 오간다.
const OUTLINE_SHADER := preload("res://shaders/sprite_aura_outline.gdshader")
const OUTLINE_COLOR := Color(0.86, 0.88, 0.95)


static func _keep_outline(m: Node3D, on: bool, strength: float) -> void:
	var model := m.get("_model3d") as MercModel3D
	if model:
		model.set_aegis(strength if on else 0.0)
		return
	var sprite: AnimatedSprite3D = m.find_child("MercSprite", true, false)
	if sprite == null:
		return
	var line: Sprite3D = sprite.get_node_or_null(ALLY_AURA_NAME)
	if not on:
		if line != null:
			line.visible = false
		return
	if line == null:
		line = Sprite3D.new()
		line.name = ALLY_AURA_NAME
		var mat := ShaderMaterial.new()
		mat.shader = OUTLINE_SHADER
		mat.render_priority = 10   # 화면 외곽선 패스(PixelView3D) 뒤에 그려야 보인다(VFX와 같은 이유)
		line.material_override = mat
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sprite.add_child(line)
	var frame := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame) as AtlasTexture
	if frame == null:
		return
	line.visible = true
	line.texture = frame
	line.centered = sprite.centered
	line.offset = sprite.offset
	line.pixel_size = sprite.pixel_size
	line.flip_h = sprite.flip_h
	var pulse := 0.8 + 0.2 * sin(Time.get_ticks_msec() / 400.0)
	var mat: ShaderMaterial = line.material_override
	mat.set_shader_parameter("sheet", frame.atlas)
	mat.set_shader_parameter("color", Color(OUTLINE_COLOR, strength * pulse))


## 아군 보호막 최대치(범위를 벗어난 지 0.5초 지나면 0 = 사라짐).
static func ally_shield_max(m: Node) -> int:
	if Time.get_ticks_msec() > int(m.get_meta(ALLY_UNTIL_META, 0)):
		return 0
	return maxi(1, roundi(int(m.merc_data.max_hp) * ALLY_RATIO))


static func _keep_aura(actor: Node3D, node_name: String, fx_id: String, on: bool, alpha: float) -> void:
	var aura := actor.get_node_or_null(node_name)
	if actor.get("_model3d") != null:
		Guard.aura(actor, node_name, node_name == UNDYING_AURA_NAME, on, alpha)
		return
	if on and aura == null:
		aura = ElementSkills3D._fx(fx_id, body_center(actor), actor, 99999)
		if aura == null:
			return
		aura.name = node_name
	if aura != null:
		aura.global_position = body_center(actor)   # 카메라가 확대로 기울면 따라 맞춘다
		aura.visible = on
		aura.modulate.a = alpha


## take_damage 안에서(전술 보호막 다음) 부른다. 남은 피해를 돌려준다.
## 발테르: 갑주가 먼저 받고, 깨지면 반격. 치명상이면 불멸. 다른 용병: 맹세로 일부를 발테르가 대신 받는다.
static func on_damage(actor: Node, amount: int) -> int:
	if not is_knight(actor):
		amount = _ally_absorb(actor, amount)
		return _redirect(actor, amount) if amount > 0 else 0
	actor.set_meta(LAST_HIT_META, Time.get_ticks_msec())
	var s := shield(actor)
	if s > 0.0:
		var taken := minf(s, float(amount))
		s -= taken
		amount -= roundi(taken)
		actor.set_meta(SHIELD_META, s)
		if s < 1.0:
			actor.set_meta(SHIELD_META, 0.0)
			_counter(actor)
	if amount <= 0:
		return 0
	return _undying_floor(actor, amount)


## 아군 갑주(10%)가 먼저 받는다. 남은 피해.
static func _ally_absorb(m: Node, amount: int) -> int:
	if ally_shield_max(m) <= 0:
		return amount
	m.set_meta(LAST_HIT_META, Time.get_ticks_msec())
	var s := float(m.get_meta(SHIELD_META, 0.0))
	if s <= 0.0:
		return amount
	var taken := minf(s, float(amount))
	m.set_meta(SHIELD_META, s - taken)
	return amount - roundi(taken)


## 파멸의 반격: 갑주가 깨지는 순간 주변 모든 적에게 대검 참격.
static func _counter(actor: Node3D) -> void:
	var m: MercenaryData = actor.merc_data
	var cds: Dictionary = actor._skill_cds
	if not ElementSkills3D.has_unlocked(m, "k_counter") or float(cds.get("k_counter", 0.0)) > 0.0:
		return
	var def: Dictionary = ElementSkills3D.SKILLS["k_counter"]
	cds["k_counter"] = float(def.cooldown)
	ElementSkills3D._play_sound(def, actor.global_position, actor.get_tree())
	actor.last_skill = str(def.name)
	actor.attack_performed.emit(actor)   # 대검 휘두르는 그림
	var dmg := maxi(1, roundi(actor._get_attack_damage() * float(def.power) * ElementSkills3D.passive_mod(m, "power")))
	_sweep(actor, float(def.radius), dmg, false)


## 주변 적 모두 피해 + 그림. 맞힌 수.
static func _sweep(actor: Node3D, radius: float, dmg: int, undying: bool) -> int:
	var action := Runes3D.Combat.action(actor, not undying)
	FX.Blade.trace(actor, 0.41)
	if ElementSkills3D.PRO.legacy:
		Guard.shock(actor.get_parent(), actor.global_position, Vector3.RIGHT, radius, 360.0, undying)
	else:
		LEG.sweep(actor.get_parent(), actor.global_position, radius, undying)
	var n := 0
	for e in EnemyGrid3D.near(actor.get_tree(), actor.global_position, radius):
		if ElementSkills3D._ground_contact(e) and e.get("alive") and e.has_method("take_damage"):
			FX.Blade.cut(actor.get_parent(), FX.Contact.impact(e), "sun" if undying else "silver", 0.19, 0.75 if undying else 1.0)
			Runes3D.Combat.direct(action, e, dmg)
			n += 1
	return n


## 죽음을 거부하는 자: 치명상이면 UNDYING초 동안 체력이 1 아래로 내려가지 않는다(밤에 한 번쯤, 쿨타임).
static func _undying_floor(actor: Node, amount: int) -> int:
	var hp: int = actor.current_hp
	if undying_active(actor):
		return mini(amount, maxi(0, hp - 1))
	if hp - amount > 0:
		return amount
	var m: MercenaryData = actor.merc_data
	var cds: Dictionary = actor._skill_cds
	if not ElementSkills3D.has_unlocked(m, "k_undying") or float(cds.get("k_undying", 0.0)) > 0.0:
		return amount
	var def: Dictionary = ElementSkills3D.SKILLS["k_undying"]
	cds["k_undying"] = float(def.cooldown)
	ElementSkills3D._play_sound(def, (actor as Node3D).global_position, actor.get_tree())
	actor.last_skill = str(def.name)
	actor.set_meta(UNDYING_META, Time.get_ticks_msec() + int(float(def.seconds) * 1000.0))
	if ElementSkills3D.PRO.legacy:
		FX.Contact.burst(actor.get_parent(), body_center(actor), "sun", 1.77, 0.0, 1.32)
	else:
		LEG.undying(actor.get_parent(), (actor as Node3D).global_position)
	return maxi(0, hp - 1)


static func undying_active(actor: Node) -> bool:
	return Time.get_ticks_msec() < int(actor.get_meta(UNDYING_META, 0))


## 불멸 중 평타: 주변 광역 참격(액터 근접 평타 대신).
static func undying_sweep(actor: Node3D, dmg: int) -> void:
	var def: Dictionary = ElementSkills3D.SKILLS["k_undying"]
	_sweep(actor, float(def.radius), maxi(1, roundi(dmg * float(def.power))), true)


## 기사의 맹세: 맹세가 열린 발테르가 가까이 있으면 이 아군 피해의 일부를 대신 받는다.
static func _redirect(target: Node, amount: int) -> int:
	if not (target is Node3D) or not target.is_inside_tree() or target.get("merc_data") == null:
		return amount
	for k in target.get_tree().get_nodes_in_group("mercenaries_3d"):
		if k == target or not is_knight(k) or k.get("alive") == false:
			continue
		if WorldCoords3D.distance_xz(k.global_position, (target as Node3D).global_position) > OATH_RADIUS:
			continue
		if not ElementSkills3D.has_unlocked(k.merc_data, "k_oath"):
			continue
		var part := roundi(amount * OATH_SHARE)
		if part <= 0:
			return amount
		Runes3D.Combat.derived(k, part)
		FX.lance(target.get_parent(), body_center(target as Node3D), body_center(k), "silver")
		return amount - part
	return amount


## 대지 분쇄: 앞쪽 부채꼴(넘어뜨림 = 경직) + 그림은 발테르 앞 땅에.
static func smash(def: Dictionary, merc: MercenaryData, origin: Vector3, dmg: int, reach: float, parent: Node, caster: Node3D = null) -> int:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return 0
	var near := RangedSkills3D.enemies_in_range(parent.get_tree(), origin, maxf(reach, 3.0)).filter(ElementSkills3D._ground_contact)
	if near.is_empty():
		return 0
	var first: Node3D = near[0]
	var dir := Vector3(first.global_position.x - origin.x, 0.0, first.global_position.z - origin.z).normalized()
	var plain := def.duplicate()
	plain["_melee"] = true
	plain.rune_action = def.get("rune_action", Runes3D.Combat.action(caster))
	plain.kind = "cone"
	plain.erase("vfx")
	var hits := ElementSkills3D.cast(plain, origin, dmg, maxf(reach, 3.0), parent)
	if hits > 0:
		FX.Blade.trace(caster, 0.52)
		if not ElementSkills3D.PRO.legacy:
			LEG.smash(parent, origin, dir, float(def.reach), float(def.angle))
		else:
			Guard.shock(parent, origin, dir, float(def.reach), float(def.angle))
			if is_instance_valid(first) and first.is_inside_tree():
				FX.Contact.burst(parent, FX.Contact.impact(first, 2.2), "silver", 1.35)
	return hits
