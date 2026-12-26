extends RefCounted
const KITS := preload("res://scripts/vfx/skill_pro_kits.gd")   # 8묶음 새 그림(PRO.legacy면 안 씀)

## 전투가 확정한 표적·피해 시점을 받아 연출만 재생한다. 표적 선택과 피해 적용은 호출자가 담당한다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Projectile := preload("res://scripts/vfx/skill_projectile.gd")
const Lightning := preload("res://scripts/vfx/skill_lightning.gd")
const Blade := preload("res://scripts/vfx/skill_blade.gd")
const Currents := preload("res://scripts/vfx/skill_currents.gd")
const Fire := preload("res://scripts/vfx/skill_fire.gd")
const SWEEP := preload("res://scripts/vfx/skill_sweep.gd")
const CRUSH := preload("res://scripts/vfx/skill_crush.gd")
const PIERCE := preload("res://scripts/vfx/skill_pierce.gd")
const FIREBALL := preload("res://scripts/vfx/skill_fireball.gd")
const CUTS := preload("res://scripts/vfx/skill_cuts.gd")
const SHOT := preload("res://scripts/vfx/skill_shot.gd")
const THRUST := preload("res://scripts/vfx/skill_thrust.gd")
const CLOSE := preload("res://scripts/vfx/skill_close.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
static var _lances := {}
static var _focus := {}


## 손과 지팡이가 뼈를 따라간 뒤 같은 프레임에 불씨를 붙인다. 취소하면 즉시 사라진다.
class Focus extends MeshInstance3D:
	var model: Node3D

	func _ready() -> void:
		RenderingServer.frame_pre_draw.connect(_sample)
		_sample()

	func _exit_tree() -> void:
		if RenderingServer.frame_pre_draw.is_connected(_sample):
			RenderingServer.frame_pre_draw.disconnect(_sample)

	func _process(_delta: float) -> void:
		if not is_instance_valid(model) or model.time_to_release() <= 0.0 or (model.has_method("has_focus_target") and not model.has_focus_target()):
			hide()
			queue_free()

	func _sample() -> void:
		if not is_instance_valid(model) or not model.is_inside_tree():
			return
		var t := clampf(1.0 - model.time_to_release() / 0.16, 0.0, 1.0)
		var cb := Geo.view(model)
		var point: Vector3 = model.focus_position() if model.has_method("focus_position") else Contact.tip(model)
		global_transform = Transform3D(cb, point + cb.z * 0.21)
		set_instance_shader_parameter(&"phase", t)
		set_instance_shader_parameter(&"opacity", smoothstep(0.0, 0.56, t))


static func focus(model: Node3D, element: String) -> void:
	if model.has_node("WeaponFocus") or model.get("weapon_hand") == null:
		return
	if not Contact.COLORS.has(element):
		element = "sun"
	if not _focus.has(element):
		var p: Array = Contact.COLORS[element]
		var g := Geo.new()
		g.glow(O, X * 1.37, Y * 1.37, Color(p[1], 0.68))
		g.glow(O, X * 0.51, Y * 0.51, p[3])
		for i in 6:
			var a := i * TAU / 6.0 + 0.24
			var v := X * cos(a) + Y * sin(a)
			g.motion(-0.04 + (i % 3) * 0.05, 0.95, -v * 1.17)
			g.shard(v * 1.82, v * 1.05, v.cross(Z) * 0.073, p[1], p[3])
		_focus[element] = g.bake()
	var light := Focus.new()
	light.name = "WeaponFocus"
	light.model = model
	light.mesh = _focus[element]
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light.top_level = true
	model.add_child(light)
	light.add_to_group(&"skill_vfx_3d")


static func release(def: Dictionary, parent: Node, origin: Vector3, caster: Node3D, hits: Array,
		center: Vector3, dir: Vector3, delay: float) -> void:
	if def.has("art"):
		return
	var first: Node3D = hits[0]
	var element := str(def.get("element", ""))
	var kind := str(def.get("kind", ""))
	var source := Contact.source(caster, origin + Y * 1.2, dir)
	var archery: bool = def.get("arrows", false) == true or def.get("ground3d") == "volley"
	if archery:
		if not SHOT.is_aimed(def) and not SHOT.is_snipe(def):
			_charge(parent, source, caster, dir, "sun", 0.47)
		if def.get("arrows", false):
			_arrows(def, parent, source, hits, delay, caster)
		return
	if not Contact.COLORS.has(element):
		return
	if caster != null and (kind != "chain" or ElementSkills3D.PRO.legacy) and not SHOT.is_stone(def) and not SHOT.is_water(def) and not SHOT.is_bolt(def) and not SHOT.is_blade(def) and not SHOT.is_lance(def) and not SHOT.is_spray(def) and not SHOT.is_gust(def):  # 라이트닝 체인은 skill_chain.gd가 지팡이 끝까지 그린다
		_charge(parent, source, caster, dir, element, 0.64 if def.get("tier") == "high" else 0.43)
	if def.has("proj"):
		# 폭발은 시전 시점에 확정된 지점, 단일탄은 움직이는 표적을 따른다.
		var target: Node3D = hits.back() if kind == "line" else first
		var follow := target if kind == "single" else null
		var end := Contact.body(target)
		if kind == "proj_aoe":
			end = center + Geo.view(parent).y * 2.35
		var lift := 0.0 if kind == "line" else 0.38
		var flight := Projectile.fly(parent, source, end, delay, element, 1.22 if kind == "proj_aoe" else 1.0, follow, lift, 3.0, caster)
		if not ElementSkills3D.PRO.legacy and kind in ["single", "proj_aoe"]:  # 2026-12-24 5묶음: 밝은 심·속성색 몸통·꼬리(경로와 시점은 그대로)
			if kind == "proj_aoe" and element == "fire":   # 2026-12-25 화염구 전용 불덩이
				FIREBALL.fly(parent, flight, delay)
			elif SHOT.is_water(def):   # 2026-12-26 물탄 전용 물덩이
				SHOT.water(parent, flight, delay)
			elif SHOT.is_stone(def):   # 2026-12-25 돌 탄환 전용 돌덩이
				SHOT.stone(parent, flight, delay)
			elif SHOT.is_bolt(def):   # 2026-12-26 전격탄 전용 전기 구슬
				SHOT.bolt(parent, flight, delay)
			elif SHOT.is_blade(def):   # 2026-12-26 바람 칼날 전용 초승달
				SHOT.blade(parent, flight, delay)
			else:
				ElementSkills3D.PRO.comet(parent, flight, element, delay, kind == "proj_aoe")
	elif kind == "chain":
		Lightning.chain(parent, source, hits, caster)
	elif element == "lightning" and kind in ["single", "self_aoe"]:
		for i in hits.size():
			Lightning.arc(parent, source, Contact.impact(hits[i]), i, 0.0, 1.0 if kind == "single" else 0.62)
		if kind == "single" and not ElementSkills3D.PRO.legacy:  # 2026-12-24 5묶음 전기 충격: 체인과 같은 흐르는 줄기·몸에 감기는 전기
			ElementSkills3D.PRO.chain_hit(parent, Contact.impact(first), first.global_position, false, 0.0, source)
	elif SHOT.is_lance(def):   # 2026-12-26 화염창 전용 불의 창
		SHOT.lance(parent, source, Contact.impact(first))
	elif str(def.get("hit", "")) in ["fire_lance_rare", "frost_lance_rare"]:
		lance(parent, source, Contact.impact(first), element, caster)
		if not ElementSkills3D.PRO.legacy:  # 2026-12-24 5묶음: 꿰뚫는 속성색 창 두 겹
			ElementSkills3D.PRO.spear(parent, source, Contact.impact(first), element)


## 손이 올라올 때까지 짧게 모이는 빛. 발사 뒤에는 손을 따라 잔광이 끌려가지 않는다.
static func _charge(parent: Node, source: Vector3, caster: Node3D, dir: Vector3, element: String, size: float) -> void:
	var flash := Contact.burst(parent, source, element, size)
	if caster != null and caster.get("_model3d") != null and not caster.get("_model3d").released_now():
		flash.create_tween().tween_method(_follow_hand.bind(flash, weakref(caster), dir), 0.0, 1.0, 0.065)


static func _follow_hand(_t: float, flash: MeshInstance3D, actor_ref: WeakRef, dir: Vector3) -> void:
	flash.global_position = Contact.source(actor_ref.get_ref(), flash.global_position, dir)


static func _arrows(def: Dictionary, parent: Node, source: Vector3, hits: Array, delay: float, caster: Node3D) -> void:
	var snipe: bool = def.get("hit") == "critical_burst"
	var pierce: bool = def.get("kind") == "line"
	var leg := def.has("slow") or def.has("stun")
	var height := 1.15 if leg else 2.85
	var style := "snipe" if snipe else ("pierce" if pierce else "arrow")
	# 관통은 한 발의 직선, 갈래·부채 사격은 맞는 적마다 다른 궤도.
	var targets := [hits.back()] if pierce else hits
	for i in targets.size():
		var enemy: Node3D = targets[i]
		var arc := 0.0 if pierce or snipe else 0.56 + 0.38 * (i % 3)
		var end := Contact.body(enemy, height)
		var arrow = Projectile.fly(parent, source, end, delay, style, 1.14 if snipe else 1.0, enemy, arc, height, caster)
		if SHOT.is_aimed(def):   # 2026-12-25 조준 사격 전용 꼬리
			SHOT.aimed(parent, arrow, delay)
		elif SHOT.is_snipe(def):   # 2026-12-26 저격 전용 조준 표시와 탄도
			SHOT.snipe(parent, arrow, enemy, delay)
		elif not ElementSkills3D.PRO.legacy and arrow is Node3D:
			KITS.arrow_trail(parent, arrow, delay, 1.4 if pierce else 1.0)   # 8묶음: 금빛 꼬리


static func land(def: Dictionary, parent: Node, target: Node3D, dir: Vector3, ink: String) -> void:
	if def.get("art") in ["sweep", "round_cut"] and not ElementSkills3D.PRO.legacy:   # 2026-12-25 가로 베기·회전 베기 전용 명중 그림
		if ink == "blunt":
			CRUSH.land(parent, target, dir)
		else:
			SWEEP.land(parent, target, dir)
		return
	if def.get("art") in ["quick_cut", "heavy_cut"] and not ElementSkills3D.PRO.legacy:   # 2026-12-25 빠른 베기·내려 베기
		CUTS.land(parent, target, dir, def.art == "heavy_cut")
		return
	if def.get("art") in ["lunge", "pierce", "dagger_twin"] and not ElementSkills3D.PRO.legacy:   # 2026-12-26 찌르기 셋
		THRUST.land(parent, target, dir, def.art, ink)
		return
	if def.get("art") in ["pommel", "axe_hook", "dagger_low", "shield_bash", "shield_push", "dagger_interrupt"] and not ElementSkills3D.PRO.legacy:   # 2026-12-26 자루 치기·도끼 걸기·힘줄 끊기·방패 강타·방패 밀어내기·틈새 급습
		CLOSE.land(parent, target, dir, def.art)
		return
	if def.get("art") == "finisher" and not ElementSkills3D.PRO.legacy:   # 2026-12-26 결정타
		CUTS.finish_land(parent, target, dir)
		return
	if def.get("art") == "hold_line" and not ElementSkills3D.PRO.legacy:   # 2026-12-26 전열 끊기
		CRUSH.line_land(parent, target, dir)
		return
	if def.get("vfx") == "fx_rock_impact" and not def.has("ground3d") and not ElementSkills3D.PRO.legacy:   # 2026-12-26 낙석
		SWEEP.react(parent, target, dir * 0.5)
		return
	if SHOT.is_aimed(def):
		SHOT.aimed_land(parent, target, dir)
		return
	if SHOT.is_snipe(def):
		SHOT.snipe_land(parent, target, dir)
		return
	if SHOT.is_spray(def):
		SHOT.spray_land(parent, target, dir)
		return
	if SHOT.is_gust(def):
		SHOT.gust_land(parent, target, dir)
		return
	if SHOT.is_stone(def):
		SHOT.stone_land(parent, target, dir)
		return
	if SHOT.is_water(def):
		SHOT.water_land(parent, target, dir)
		return
	if SHOT.is_bolt(def):
		SHOT.bolt_land(parent, target, dir)
		return
	if SHOT.is_blade(def):
		SHOT.blade_land(parent, target, dir)
		return
	if SHOT.is_lance(def):
		SHOT.lance_land(parent, target, dir)
		return
	if def.get("arrows", false) and def.get("kind") == "line" and not ElementSkills3D.PRO.legacy:   # 2026-12-25 관통 화살
		PIERCE.land(parent, target, dir)
		return
	if def.has("art"):
		Blade.strike(parent, target, str(def.art), ink, dir, def.get("_bash_contact", Callable()))
		if def.has("expose_armor") and target.has_method("apply_armor_exposure") and float(target.get("armor")) < 1.0:
			Blade.armor_break(parent, target, float(def.expose_armor))
		return
	var kind := str(def.get("kind", ""))
	if def.get("arrows", false) or def.get("ground3d") == "volley":
		var leg := def.has("slow") or def.has("stun")
		var point := Contact.impact(target, 1.15 if leg else 2.85)
		var snipe: bool = def.get("hit") == "critical_burst"   # 여기까지 오는 저격은 옛 방식뿐이다
		if not ElementSkills3D.PRO.legacy:   # 8묶음: 작은 불티 하나 → 금빛 불티·고리·번쩍임(다리·발묶음은 발밑까지)
			KITS.arrow_hit(parent, point, target.global_position, dir, 1.0 if kind == "single" else 0.8, "low" if leg else "single")
		else:
			Contact.burst(parent, point, "sun", 1.25 if snipe else (0.8 if kind == "single" else 0.55))
		if snipe:
			Blade.cut(parent, point, "sun", 1.23, 0.98)
		if def.has("stun"):
			Projectile.pin(target)
		return
	var element := str(def.get("element", ""))
	if not Contact.COLORS.has(element) or kind in ["chain", "proj_aoe"]:
		return
	if kind == "single":
		if def.get("hit") == "water_geyser":
			if ElementSkills3D.PRO.legacy:  # 4묶음 검토: 새 방식에서는 예전 물보라를 같이 그리지 않는다
				Currents.geyser(parent, target.global_position)
			else:  # 2026-12-24 4묶음: 솟구치는 물기둥 입자·물방울·젖은 자국
				ElementSkills3D.PRO.geyser(parent, target.global_position)
		if ElementSkills3D.PRO.legacy:  # 5묶음 v3: 예전 별 모양 터짐이 새 터짐을 덮어 전후가 같아 보였다
			Contact.burst(parent, Contact.impact(target), element, 1.08)
		if not ElementSkills3D.PRO.legacy and def.get("hit") != "water_geyser":  # 2026-12-24 5묶음: 속성색 터짐
			ElementSkills3D.PRO.impact(parent, target.global_position, Contact.impact(target), element)
			if def.has("burn"):
				ElementSkills3D.PRO.ignite(parent, target.global_position)
	elif def.get("ground3d") == "slam":
		# 부채꼴 안에 적이 겹쳐 있어도 각자 맞은 지점의 돌가루가 보이게 한다.
		Contact.burst(parent, Contact.impact(target, 1.7, 1.45), element, 0.88)
	elif kind in ["cone", "line"] or def.has("hit"):
		Contact.burst(parent, Contact.impact(target, 2.2), element, 0.62)
	if def.has("burn"):
		Fire.flames(target, target.global_position + Geo.view(target).y * 1.05, 1.05, float(def.burn[1]))


static func lance(parent: Node, from: Vector3, to: Vector3, element: String, caster: Node3D = null) -> void:
	var length := from.distance_to(to)
	if length < 0.05:
		return
	if not _lances.has(element):
		var p: Array = Contact.COLORS[element]
		var g := Geo.new()
		g.glow(X * 0.66, X * 0.58, Y * 1.17, Color(p[1], 0.54))
		g.shard(O, X, Y * 0.46, p[1], p[3], 0.78)
		for s in [-1.0, 1.0]:
			var side: Vector3 = Y * s
			g.shard(X * 0.07 + side * 0.29, X * 0.94, side * 0.11, Color(p[1], 0.4), p[2])
			g.shard(X * 0.68 + side * 0.69, X, side * 0.15, p[1], p[3])
		_lances[element] = g.bake()
	var axes := Geo.along(to - from, Geo.view(parent))
	var beam := Geo.play(parent, _lances[element], &"SkillLance", from, axes.scaled_local(Vector3(length, 1, 1)), 0.28, 0.0, 0.16)
	if caster != null and caster.get("_model3d") != null and not caster.get("_model3d").released_now():
		beam.create_tween().tween_method(_aim_lance.bind(beam, weakref(caster), to), 0.0, 1.0, 0.09)


static func _aim_lance(_t: float, beam: MeshInstance3D, actor_ref: WeakRef, to: Vector3) -> void:
	var from := Contact.source(actor_ref.get_ref(), beam.global_position, (to - beam.global_position).normalized())
	var axes := Geo.along(to - from, Geo.view(beam))
	beam.global_transform = Transform3D(axes.scaled_local(Vector3(maxf(0.01, from.distance_to(to)), 1, 1)), from)
