extends RefCounted

## 8묶음(2026-12-24): 계획에서 빠졌던 액티브의 새 그림. 판정·시간은 각 기술 스크립트 그대로이고, 기존 그림 함수 첫 줄에서 불린다.
## PRO.legacy면 부르지 않는다. 참고와 결정: D:/game-art/skill-vfx-pro-20261223/batch8/README.md
const PRO := preload("res://scripts/vfx/skill_pro.gd")
const VOL := preload("res://scripts/vfx/skill_pro_vol.gd")
const ARMS := preload("res://scripts/vfx/skill_pro_arms.gd")
const UP := Vector3.UP


static func _foot(at: Vector3) -> Vector3:
	return Vector3(at.x, at.y, at.z)


## ── 불씨 전이(f_ember_transfer) ── 참고: Dota2 Ogre Magi Ignite(공식 영상: 불 붙은 덩이가 날아가 몸에 불이 남음), LoL Brand 불씨(설명 글만, 모양은 기억)
## 첫 탄: 불꽃 탄(comet). 닿음: 속성 터짐(불꽃 혀). 옮겨 감: 두 적 사이를 넘는 불덩이 뒤로 불티 꼬리. 새로 붙음: 발밑에서 솟는 불기둥.
static func ember_touch(parent: Node, foot: Vector3, at: Vector3) -> void:
	PRO.impact(parent, foot, at, "fire", 1.6)


static func ember_hop(parent: Node, spark: Node3D, seconds: float) -> void:
	PRO.comet(parent, spark, "fire", seconds)
	arrow_trail(parent, spark, seconds, 2.6, "fire", "ember")   # 검토: 날아가는 불씨 줄기를 굵고 길게


static func ember_catch(parent: Node, foot: Vector3) -> void:
	PRO.ignite(parent, foot)
	# 검토: 옮겨 붙은 적의 불꽃을 크게 — 몸을 감싸 1초 남는 불 관 + 위로 오르는 불티 + 주황 번쩍임(피격 붉은색과 다른 주황·노랑)
	VOL.shell(parent, VOL.tube(0.75, 0.35, 1.2), "fire_body", Transform3D(Basis.IDENTITY.scaled(Vector3(1.5, 4.2, 1.5)), foot), 1.1, 0.0, 0.6, Vector3(0.5, 0.2, 0.5), 0.15, 0.6, 1.4)
	PRO.emitter(parent, "ember", Transform3D(Basis.IDENTITY, foot + UP * 0.6), [0.7, 0.3], 30, 0.9, Vector2(0.14, 0.24), Vector2(2.5, 5.0), -1.0, 20.0, 1.0)
	PRO.flash(parent, foot + UP * 1.4, Color("ffb040"), 3.0, 5.0, 0.15, 0.5)


## ── 서리 자국(i_frost_trace) ── 참고: Dota2 Ancient Apparition Cold Feet(공식 영상: 발밑 푸른 원 표식), Drow Ranger Frost Arrows(공식 영상: 푸른 꼬리 탄과 맞은 자리 서리)
## 탄: 얼음 탄(comet). 꽂힘: 얼음 결정 4개가 솟고 서리 안개가 땅을 따라 퍼진다(기존 얼어붙은 땅판 위로 높이를 더함).
static func frost_bolt(parent: Node, bolt: Node3D, seconds: float) -> void:
	PRO.comet(parent, bolt, "ice", seconds)


static func frost_plant(parent: Node, center: Vector3, radius: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_usec() % 100000)
	for k in 4:
		var a := TAU * k / 4.0 + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0.0, sin(a))
		ElementSkills3D._crystal(parent, center + out * radius * 0.45, Basis(out.cross(UP).normalized(), -deg_to_rad(rng.randf_range(20.0, 38.0))), rng.randf_range(0.6, 0.85), rng.randf_range(1.5, 2.1), 0.03 * k, 1.5, "ice")   # 검토: 자국이 남는 동안(1.8초) 결정이 서 있다
	PRO.emitter(parent, "frost_mist", Transform3D(Basis.IDENTITY, center + UP * 0.3), [radius * 0.9, radius * 0.6], 14, 1.2, Vector2(1.4, 2.2), Vector2(0.3, 0.8), 0.0, 40.0, 0.0, 0.0, 1.0, Vector2(1.5, 3.0))
	PRO.emitter(parent, "ice_chip", Transform3D(Basis.IDENTITY, center + UP * 0.5), 0.4, 20, 0.6, Vector2(0.1, 0.18), Vector2(3.0, 6.0), 9.0, 50.0, 0.0, 0.0, 1.0)
	PRO.flash(parent, center + UP * 1.0, Color("bfe6ff"), 2.0, radius + 2.0, 0.05, 0.3)
	# 검토: 땅에 남는 서리 — 흰 서리 갈라짐 무늬가 1.8초 남고 끝에 녹는다 + 옅은 서리 원판
	PRO.ground(parent, "crack", center + UP * 0.05, Basis(Vector3.RIGHT * radius * 1.3, UP, Vector3.BACK * radius * 1.3), 2.0, 0.15, 1.6, 0.0, Color(0.75, 0.9, 1.0, 0.9), Color("9fd8ff"), Color("f2fbff"))
	VOL.shell(parent, VOL.disk(0.0, 0.0), "frost", Transform3D(Basis.IDENTITY.scaled(Vector3(radius * 1.2, 1.0, radius * 1.2)), center + UP * 0.04), 1.9, 0.0, 0.0, Vector3(0.4, 1.0, 0.4), 0.15, 0.8)


## ── 녹시아 시침질(s_tack) ── 참고: Dota2 Io Tether(공식 영상: 두 몸을 잇는 밝은 흰·청 광선 + 양 끝 빛), LoL Morgana Soul Shackles(설명 글만, 모양은 기억)
## 바늘이 꿰는 순간: 보라 바늘 탄(comet 번개색) + 맞은 몸에 보라 실 매듭(가는 고리 관) + 불티. 묶여 있는 동안의 실은 기존 그림.
static func stitch_hit(parent: Node, foot: Vector3, at: Vector3) -> void:
	VOL.shell(parent, VOL.tube(0.55, 0.55, 1.0), "spark_body", Transform3D(Basis.IDENTITY.scaled(Vector3(0.9, 2.2, 0.9)), foot + UP * 0.1), 0.5, 0.0, 1.6, Vector3(1.6, 0.3, 1.6), 0.12, 0.45, 1.5)
	VOL.shell(parent, VOL.disk(0.8, 0.0), "spark", Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, 1.0, 1.2)), foot + UP * 0.08), 0.5, 0.0, 0.5, Vector3(0.3, 1.0, 0.3), 0.1, 0.5)
	PRO.emitter(parent, "spark", Transform3D(Basis.IDENTITY, at), 0.3, 18, 0.4, Vector2(0.08, 0.14), Vector2(3.0, 6.0), 4.0, 70.0, 0.0, 0.0, 1.0)
	PRO.flash(parent, at, Color("b48cff"), 2.2, 3.5, 0.04, 0.25)


## ── 녹시아 조여드는 매듭(s_knot) ── 참고: Dota2 Dark Willow Cursed Crown(공식 영상: 머리 위 표식 → 터질 때 검보라 돔·고리), LoL Zed Death Mark(설명 글: 쌓인 피해가 늦게 터짐)
## 걸 때: 보라 실 고리가 몸을 감고 위로 감아 올라간다. 터질 때: 안으로 빨려 들어갔다가 바깥으로 터지는 보라·금 폭발(쌓인 양이 많을수록 크게).
static func knot_bind(parent: Node, foot: Vector3) -> void:
	for k in 3:
		VOL.shell(parent, VOL.tube(0.62 - 0.1 * k, 0.5 - 0.1 * k, 1.0), "spark_body", Transform3D(Basis.IDENTITY.scaled(Vector3(1.4, 0.7, 1.4)), foot + UP * (0.3 + 0.7 * k)), 0.7, 0.08 * k, 2.2, Vector3(1.8, 1.0, 1.8), 0.3, 0.5, 1.2)
	PRO.flash(parent, foot + UP * 1.4, Color("9b6bff"), 1.8, 3.0, 0.1, 0.3)


static func knot_burst(parent: Node, foot: Vector3, radius: float, ratio: float) -> void:
	var s := lerpf(0.9, 1.35, ratio)
	# 빨려 듦(0.15초): 안으로 모이는 보라 불티
	PRO.emitter(parent, "spark", Transform3D(Basis.IDENTITY, foot + UP * 1.2), [radius * 0.9 * s, radius * 0.6 * s], 30, 0.18, Vector2(0.1, 0.16), Vector2(0.0, 0.0), 0.0, 10.0, 0.0, 0.0, 1.0, Vector2(-9.0, -6.0))
	# 터짐: 심 기둥 + 몸통 관 + 바닥 고리 파문 + 바깥으로 튀는 불티
	VOL.shell(parent, VOL.tube(0.4, 0.0, 1.0), "spark", Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 6.5, 1.6) * s), foot), 0.4, 0.15, 0.6, Vector3(0.4, 0.15, 0.4), 0.06, 0.3, 2.5)
	VOL.shell(parent, VOL.tube(0.7, 0.4, 1.0), "spark_body", Transform3D(Basis.IDENTITY.scaled(Vector3(2.4, 3.2, 2.4) * s), foot), 0.55, 0.15, -0.8, Vector3(0.3, 0.3, 0.3), 0.12, 0.45, 1.6)
	VOL.shell(parent, VOL.disk(0.82, 0.0), "spark", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * radius * s), foot + UP * 0.1), 0.45, 0.15, 0.3, Vector3(0.15, 1.0, 0.15), 0.14, 0.4)
	PRO.emitter(parent, "spark", Transform3D(Basis.IDENTITY, foot + UP * 1.2), 0.5, 50, 0.5, Vector2(0.1, 0.2), Vector2(8.0, 14.0), 6.0, 80.0, 0.0, 0.15, 1.0)
	PRO.emitter(parent, "gold_spark", Transform3D(Basis.IDENTITY, foot + UP * 1.0), 0.4, 24, 0.5, Vector2(0.08, 0.14), Vector2(6.0, 10.0), 8.0, 60.0, 0.0, 0.15, 1.0)
	PRO.ground(parent, "scorch", foot + UP * 0.04, Basis.IDENTITY.scaled(Vector3.ONE * radius * 1.4 * s), 1.6, 0.06, 0.0, 0.15, Color(0.08, 0.02, 0.12, 0.8), Color(0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0))
	PRO.flash(parent, foot + UP * 1.5, Color("a070ff"), 4.0 * s, radius + 3.0, 0.06, 0.35, 0.15)


## ── 녹시아 월식 봉합(s_eclipse_suture) ── 참고: Dota2 Luna Eclipse(공식 영상: 어두운 청보라 장막 + 하늘에서 떨어지는 빛줄기), Dark Willow Cursed Crown(터짐 돔)
## 초승달을 새길 때: 두 입구에 보라 빛 기둥이 잠깐 선다. 봉합(양쪽 적이 만남): 하늘에서 큰 달빛 줄기가 내리꽂히고, 바닥에 초승달 균열, 묶인 적마다 보라 고리.
static func eclipse_gate(parent: Node, at: Vector3) -> void:
	VOL.shell(parent, VOL.tube(0.35, 0.2, 1.0), "spark_body", Transform3D(Basis.IDENTITY.scaled(Vector3(0.8, 3.0, 0.8)), at), 0.6, 0.0, 0.8, Vector3(0.4, 0.2, 0.4), 0.15, 0.5, 1.2)
	PRO.emitter(parent, "spark", Transform3D(Basis.IDENTITY, at + UP * 0.6), 0.4, 12, 0.6, Vector2(0.08, 0.12), Vector2(1.5, 3.0), -1.0, 25.0, 0.0, 0.0, 1.0)


static func eclipse_seal(parent: Node, center: Vector3, radius: float, bound: Array) -> void:
	# 하늘에서 떨어지는 달빛 줄기(위가 좁고 아래로 내려오며 커짐) + 바닥 심
	VOL.shell(parent, VOL.tube(0.5, 0.25, 1.0), "spark", Transform3D(Basis.IDENTITY.scaled(Vector3(1.4, 12.0, 1.4)), center), 0.5, 0.0, 0.4, Vector3(0.3, 1.0, 0.3), 0.08, 0.35, 3.0, -8.0)
	VOL.shell(parent, VOL.tube(0.8, 0.5, 1.0), "spark_body", Transform3D(Basis.IDENTITY.scaled(Vector3(radius * 0.8, 3.5, radius * 0.8)), center), 0.7, 0.08, -0.6, Vector3(0.3, 0.2, 0.3), 0.14, 0.5, 1.4)
	VOL.shell(parent, VOL.disk(0.85, 0.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * radius * 1.1), center + UP * 0.1), 0.5, 0.08, 0.3, Vector3(0.15, 1.0, 0.15), 0.16, 0.4)
	PRO.emitter(parent, "spark", Transform3D(Basis.IDENTITY, center + UP * 1.0), 0.6, 60, 0.6, Vector2(0.1, 0.2), Vector2(7.0, 13.0), 7.0, 75.0, 0.0, 0.08, 1.0)
	PRO.emitter(parent, "gold_spark", Transform3D(Basis.IDENTITY, center + UP * 1.0), 0.5, 30, 0.6, Vector2(0.08, 0.14), Vector2(5.0, 9.0), 8.0, 60.0, 0.0, 0.08, 1.0)
	PRO.ground(parent, "crack", center + UP * 0.05, Basis.IDENTITY.scaled(Vector3.ONE * radius * 1.3), 1.8, 0.1, 0.8, 0.05, Color(0.05, 0.02, 0.1, 0.9), Color("9b6bff"), Color("f0e6ff"))
	PRO.flash(parent, center + UP * 2.0, Color("a07aff"), 5.0, radius + 4.0, 0.08, 0.4)
	for foe in bound:
		if is_instance_valid(foe):
			stitch_hit(parent, (foe as Node3D).global_position, (foe as Node3D).global_position + UP * 1.2)


## ── 활 기술(bow_*) ── 참고: Dota2 Mirana Arrow·Windrunner Powershot(공식 영상: 길고 가는 빛줄기), Drow Frost Arrows(꼬리 탄)
## 날아가는 화살 뒤로 가늘고 긴 금빛 꼬리(관 한 줄) + 작은 불티. 둥근 머리 구는 없다(화살 메시는 그대로 보인다).
static func arrow_trail(parent: Node, arrow: Node3D, flight: float, s := 1.0, look := "gold", sparks_kind := "gold_spark") -> void:
	if not is_instance_valid(arrow) or flight <= 0.0:
		return
	var tail := MeshInstance3D.new()
	tail.mesh = VOL.tube(0.22, 0.0, 0.8)
	tail.material_override = VOL.material(look)
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail.top_level = true
	parent.add_child(tail)
	tail.add_to_group(&"skill_vfx_3d")
	tail.global_position = arrow.global_position
	var sparks := PRO.emitter(parent, sparks_kind, Transform3D(Basis.IDENTITY, arrow.global_position), 0.08, 12, 0.25, Vector2(0.08, 0.14) * s, Vector2(0.2, 0.8), 0.0, 180.0, flight)
	var last := [arrow.global_position]
	# 화살·불티는 약하게 잡는다: 화살이 먼저 지워지면(사선 고정은 꽂힐 때 지움) 직접 잡은 lambda가 틱마다 오류를 찍어 0.1~0.2초 멈췄다(HITCH.md)
	var arrow_ref: WeakRef = weakref(arrow)
	var sparks_ref: WeakRef = weakref(sparks)
	var step := func(v: float):
		var a := arrow_ref.get_ref() as Node3D
		if a == null or not is_instance_valid(tail):
			return
		var p: Vector3 = a.global_position
		var dd: Vector3 = p - last[0]
		if dd.length() > 0.01:
			var back := -dd.normalized()
			var side := back.cross(Vector3.UP if absf(back.y) < 0.95 else Vector3.RIGHT).normalized()
			tail.global_transform = Transform3D(Basis(side, back, side.cross(back)).scaled_local(Vector3(0.55 * s, 5.0, 0.55 * s)), p)
		last[0] = p
		var sp := sparks_ref.get_ref() as Node3D
		if sp != null:
			sp.global_position = p
		tail.set_instance_shader_parameter(&"t", v * flight * 3.0)
		tail.set_instance_shader_parameter(&"fade", 1.0)
	var tw := tail.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(step, 0.0, 1.0, flight)
	tw.tween_callback(tail.queue_free)


## 화살이 꽂힐 때(8묶음 검토: 머리 위 금색 고리 제거, 활마다 다르게).
## mode: "single" 가슴에서 화살 방향 앞으로 튀는 불티 + 나무 조각·먼지 / "low" 발밑에서 튐(다리 쏘기·발묶음·발치 꿰기)
##       "pierce" 적을 뚫고 뒤로 지나가는 빛줄 / "snipe" 가장 굵은 빛줄기(시전자→적) + 큰 튐
static func arrow_hit(parent: Node, point: Vector3, foot: Vector3, dir: Vector3, s: float, mode := "single") -> void:
	var d := dir.slide(UP).normalized() if dir.slide(UP).length() > 0.01 else Vector3.FORWARD
	var at := foot + UP * 0.25 if mode == "low" else point
	var side := d.cross(UP).normalized()
	var cone := Transform3D(Basis(side, d, side.cross(d)), at)   # 입자 원뿔의 위(+Y)를 화살 방향으로
	PRO.emitter(parent, "gold_spark", cone, 0.1, int(22 * s), 0.35, Vector2(0.08, 0.15) * s, Vector2(5.0, 10.0) * s, 6.0, 28.0, 0.0, 0.0, 1.0)
	PRO.emitter(parent, "rock", cone, 0.1, int(6 * s), 0.5, Vector2(0.06, 0.12) * s, Vector2(3.0, 6.0) * s, 12.0, 35.0, 0.0, 0.0, 1.0)   # 부러진 화살대·나무 조각
	PRO.emitter(parent, "dust", Transform3D(Basis.IDENTITY, at), 0.2, 3 if mode != "low" else 6, 0.5, Vector2(0.5, 0.9) * s, Vector2(0.5, 1.5), 0.0, 40.0, 0.0, 0.0, 1.0)
	PRO.flash(parent, at, Color("ffd27a"), 1.8 * s, 3.5 * s, 0.03, 0.18)
	if mode == "low":
		PRO.emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, foot + UP * 0.2), [0.5, 0.3], 5, 0.6, Vector2(0.9, 1.4), Vector2(0.4, 1.0), 0.0, 40.0, 0.0, 0.0, 1.0, Vector2(1.2, 2.2))
	elif mode == "pierce":   # 적을 뚫고 4m 뒤로 지나가는 빛줄
		_beam(parent, point - d * 0.3, point + d * 4.5, 0.5 * s, 0.22)
	elif mode == "snipe":   # 큰 튐 한 겹 더(빛줄기는 발사 때 beam_late)
		PRO.emitter(parent, "gold_spark", cone, 0.2, 30, 0.45, Vector2(0.12, 0.22), Vector2(8.0, 14.0), 6.0, 20.0, 0.0, 0.0, 1.0)


## 저격 빛줄기: 화살이 닿는 순간(delay 뒤) 발사점→표적을 잇는다.
static func beam_late(parent: Node, a: Vector3, b: Vector3, w: float, life: float, delay: float) -> void:
	if delay <= 0.0:
		_beam(parent, a, b + (b - a).normalized() * 1.5, w, life)
		return
	parent.get_tree().create_timer(delay, false, true).timeout.connect(func():
		if is_instance_valid(parent) and parent.is_inside_tree():
			_beam(parent, a, b + (b - a).normalized() * 1.5, w, life))


## 두 점을 잇는 밝은 빛줄(가운데가 가장 밝고 끝이 가는 관). 굵기 w(m), life초.
static func _beam(parent: Node, a: Vector3, b: Vector3, w: float, life: float) -> void:
	var v := b - a
	if v.length() < 0.1:
		return
	var y := v.normalized()
	var x := y.cross(UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	VOL.shell(parent, VOL.tube(0.5, 0.5, 1.0), "gold", Transform3D(Basis(x, y, x.cross(y)).scaled_local(Vector3(w, v.length(), w)), a), life, 0.0, 0.0, Vector3(0.3, 1.0, 0.3), 0.06, 0.4, 2.0)


## ── 약점 실금(dagger_weakness_fracture) ── 참고: Dota2 Phantom Assassin Coup de Grace(영상은 못 봄 — 기억에 기댄 것: 붉은 튐 + 짧은 번쩍임)
## 찌를 때 붉은 날빛 찌르기 + 붉은 불티, 실금이 깨질 때 붉은 갈라짐 겹과 파편 불티가 사방으로 터진다.
static func fracture_stab(parent: Node, foot: Vector3, at: Vector3, d: Vector3) -> void:
	ARMS.thrust(parent, foot + UP * 1.0 - d * 0.6, d, 2.4, at, Color("ff5536"), 0.0, "steel", 1.2)
	PRO.emitter(parent, "spark", Transform3D(Basis.IDENTITY, at), 0.12, 12, 0.3, Vector2(0.06, 0.12), Vector2(3.0, 6.0), 6.0, 50.0, 0.0, 0.0, 1.0)


static func fracture_break(parent: Node, at: Vector3) -> void:
	VOL.shell(parent, VOL.blades(4, 40.0, 0.35, 0.0), "fire", Transform3D(Basis(Vector3.RIGHT, PI / 2.0).scaled(Vector3.ONE * 1.6), at), 0.35, 0.0, 0.4, Vector3(0.3, 1.0, 0.3), 0.1, 0.4)
	PRO.emitter(parent, "spark", Transform3D(Basis.IDENTITY, at), 0.2, 26, 0.45, Vector2(0.07, 0.14), Vector2(5.0, 9.0), 8.0, 180.0, 0.0, 0.0, 1.0)
	PRO.flash(parent, at, Color("ff6a4a"), 2.2, 4.0, 0.03, 0.25)


## ── 하르나 선두의 일격·박자 맞추기 ── 참고: Dota2 Legion Commander Overwhelming Odds·Press the Attack(공식 영상: 금빛 폭발 + 바닥 금빛 고리)
## 일격: 금빛 찌르기 + 대상 발밑 금빛 원판·갈라짐 + 금빛 불티 기둥. 함께 친 경우(joined) 더 크게.
static func harna_lead(parent: Node, foot: Vector3, foe_foot: Vector3, at: Vector3, joined: bool) -> void:
	var d := (foe_foot - foot).slide(UP).normalized()
	var s := 1.4 if joined else 1.0
	ARMS.thrust(parent, foot + UP * 1.1 - d * 0.5, d, 2.6 * s, at, Color("ffc04a"), 0.0, "steel", 1.3 * s)
	VOL.shell(parent, VOL.disk(0.7, 0.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(2.2, 1.0, 2.2) * s), foe_foot + UP * 0.06), 0.55, 0.0, 0.3, Vector3(0.3, 1.0, 0.3), 0.14, 0.5)
	VOL.shell(parent, VOL.tube(0.9, 0.5, 1.0), "gold_body", Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 3.0, 1.0) * s), foe_foot), 0.45, 0.0, 0.5, Vector3(0.6, 0.2, 0.6), 0.12, 0.45)
	PRO.emitter(parent, "gold_spark", Transform3D(Basis.IDENTITY, foe_foot + UP * 0.4), [0.8 * s, 0.2], int(22 * s), 0.6, Vector2(0.07, 0.13), Vector2(4.0, 8.0), 6.0, 20.0, 0.0, 0.0, 1.0)
	PRO.ground(parent, "crack", foe_foot + UP * 0.05, Basis(Vector3.RIGHT * 2.2 * s, UP, Vector3.BACK * 2.2 * s), 1.0, 0.2, 0.4, 0.0, Color(0.05, 0.05, 0.06, 0.8), Color("ffad32"), Color("fff2c0"))
	PRO.flash(parent, at, Color("ffc04a"), 2.4 * s, 5.0, 0.04, 0.3)


## 박자: 시전자 발밑에서 퍼지는 금빛 고리 두 겹 + 호응하는 동료 발밑 작은 금빛 고리.
static func harna_beat(parent: Node, foot: Vector3, allies: Array) -> void:
	for k in 2:
		VOL.shell(parent, VOL.disk(0.9, 0.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(7.0, 1.0, 7.0)), foot + UP * 0.08), 0.5, 0.12 * k, 0.0, Vector3(0.12, 1.0, 0.12), 0.45, 0.5)
	PRO.emitter(parent, "gold_spark", Transform3D(Basis.IDENTITY, foot + UP * 0.3), [1.0, 0.3], 18, 0.6, Vector2(0.06, 0.12), Vector2(2.0, 4.0), 1.0, 15.0, 0.0, 0.0, 1.0)
	for ally: Node3D in allies:
		if is_instance_valid(ally):
			VOL.shell(parent, VOL.disk(0.75, 0.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(1.4, 1.0, 1.4)), ally.global_position + UP * 0.08), 0.5, 0.18, 0.0, Vector3(0.3, 1.0, 0.3), 0.15, 0.5)


## ── 절대 사수구역(r_zone) 총구 빛 ── 무기고 총이 쏠 때 총구에서 짧은 금빛 번쩍임과 불티 원뿔.
static func muzzle(parent: Node, at: Vector3, dir: Vector3) -> void:
	var side := dir.cross(UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
	PRO.emitter(parent, "gold_spark", Transform3D(Basis(side, dir, side.cross(dir)), at), 0.05, 8, 0.18, Vector2(0.06, 0.12), Vector2(5.0, 9.0), 0.0, 18.0, 0.0, 0.0, 1.0)
	PRO.flash(parent, at, Color("ffd27a"), 2.0, 3.0, 0.02, 0.1)
