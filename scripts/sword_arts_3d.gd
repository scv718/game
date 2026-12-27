extends RefCounted
class_name SwordArts3D

## 2026-12-16 검사 기술 동작(사용자: "이펙트 수준 말고 기술로", 방식은 "코드 움직임").
## 시전자 이동과 판정은 그대로 두고, 3D 무기는 실제 칼날의 경로를 남긴다. 도트 용병은 시트 잔상을 유지한다.
## 피해·경직·넉백은 ElementSkills3D.cast()/_land()가 표의 delay(= 이 동작이 닿는 순간)에 처리한다. 여기는 보이는 것만.
## 표 키: "art" = 동작 이름, "delay" = 닿는 순간(초), "art_sfx" = 휘두르는 소리.

const Blade := preload("res://scripts/vfx/skill_blade.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const ARMS := preload("res://scripts/vfx/skill_pro_arms.gd")
const SWEEP := preload("res://scripts/vfx/skill_sweep.gd")
const CRUSH := preload("res://scripts/vfx/skill_crush.gd")
const CUTS := preload("res://scripts/vfx/skill_cuts.gd")
const THRUST := preload("res://scripts/vfx/skill_thrust.gd")
const CLOSE := preload("res://scripts/vfx/skill_close.gd")
const ROUND := preload("res://scripts/vfx/skill_round_cut.gd")
const CORE := Color(1.0, 0.97, 0.88)
const EDGE := Color(1.0, 0.7, 0.3)
const GHOST := Color(0.75, 0.88, 1.0, 0.55)
const SLASH_Y := 2.0   # 몸통 높이(타격 그림 2.5와 맞춤)

static var _mat: StandardMaterial3D


## 시전자 둘레 정해진 동작을 한다. 시전자가 없거나(테스트) 성벽 위면 제자리 궤적만 그린다.
static func perform(def: Dictionary, caster: Node3D, origin: Vector3, dir: Vector3, first: Node3D, reach: float, parent: Node) -> void:
	if not is_instance_valid(parent):
		return
	var hit := float(def.get("delay", 0.15))
	var ink := Contact.steel_for(caster)
	if str(def.get("art", "")) != "finisher" or ARMS.PRO.legacy:   # 결정타는 붉은 선이 칼길을 그린다. 무기 끝 띠가 겹치면 머리 위 누런 줄로 보인다
		Blade.trace(caster, hit + 0.27)
	var movable: bool = is_instance_valid(caster) and caster.get("on_wall") != true and caster.get("_visual") != null
	if movable:
		caster.set("art_lock", hit + 0.18)
		_face(caster, dir)
		if caster.get("_sprite") != null:
			_speed_back(caster, hit + 0.5)
	var tp: Vector3 = first.global_position if is_instance_valid(first) else origin + dir * 2.0
	var side := Vector3(-dir.z, 0.0, dir.x)
	var art_sfx := str(def.get("art_sfx", "skill_blade_wave"))
	if str(def.get("art", "")) != "hold_line" or ARMS.PRO.legacy:
		_sound(art_sfx, origin, parent)
	match str(def.get("art", "")):
		"quick_cut":   # 반 걸음 들어가며 왼쪽·오른쪽 두 번 벤다
			if movable:
				_dash(caster, origin + dir * 0.7, 0.08, parent, 2)
				_swing(caster, dir, hit, 2.2)
				_swing(caster, dir, 0.23, 2.2)
			if ARMS.PRO.legacy:
				_swoosh(origin + dir * 0.7, dir, 3.2, -70.0, 60.0, 0.11, parent, false, 0.0, 3.1, 1.0, ink)
				_swoosh(origin + dir * 0.7, dir, 3.0, 60.0, -60.0, 0.11, parent, false, 0.12, 3.0, 1.0, ink)
				_flash(tp, 2.5, parent, hit)
			else:   # 2026-12-25 빠른 베기 전용 그림
				CUTS.quick(parent, caster, origin, dir, first, hit)
		"lunge":   # 살짝 물러섰다가 표적 앞까지 꿰뚫듯 돌진
			if movable:
				_dash(caster, origin - dir * 0.3, 0.05, parent, 0)
				_dash(caster, tp - dir * 1.2, 0.09, parent, 4, 0.05)
				_pose(caster, dir, WINDUP_FRAME, 0.0)
				_swing(caster, dir, hit, 2.0)
			if ARMS.PRO.legacy:
				_streak(origin, dir, maxf(3.5, origin.distance_to(tp) + 1.5), 1.1, parent, 0.07)
				_flash(tp, 3.0, parent, hit)
			else:   # 2026-12-26 정면 찌르기 전용 그림
				THRUST.lunge(parent, caster, origin, dir, first, hit)
		"pommel":   # 짧게 들어가 자루로 찍는다(짧고 묵직하게)
			if movable:
				_dash(caster, origin + dir * 0.5, 0.06, parent, 1)
				_swing(caster, dir, hit, 2.4)
			if ARMS.PRO.legacy:
				_ring(tp, 0.4, 1.6, parent, hit, 0.18)
				_flash(tp, 2.5, parent, hit)
			else:   # 2026-12-26 자루 치기 전용 그림
				CLOSE.pommel(parent, origin, dir, first, hit)
			ElementSkills3D._shake(parent, 0.08, 0.12, hit)
		"shield_bash":   # 방패를 앞세워 들이받는다
			if movable:
				_dash(caster, tp - dir * 1.0, 0.14, parent, 4)
				_pose(caster, dir, WINDUP_FRAME, 0.0)
				_swing(caster, dir, hit, 2.0)
			if ARMS.PRO.legacy:
				_ring(tp, 0.5, 2.2, parent, hit, 0.22)
				_flash(tp, 3.5, parent, hit)
			else:   # 2026-12-26 방패 강타 전용 그림
				CLOSE.bash(parent, origin, dir, first, hit)
			ElementSkills3D._shake(parent, 0.14, 0.2, hit)
		"hamstring":   # 표적 옆을 낮게 스치며 다리를 벤다
			if movable:
				_dash(caster, tp + dir * 1.4 + side * 0.9, 0.14, parent, 5)
				_swing(caster, dir, hit, 2.0)
			_swoosh(tp, dir, 2.4, -80.0, 70.0, 0.12, parent, false, 0.05, 0.9, 1.0, ink)
			_flash(tp, 2.0, parent, hit)
		"sweep":   # 크게 비틀었다가 부채꼴 전체를 한 번에 가른다
			var r := float(def.get("reach", reach))
			var half := float(def.get("angle", 110.0)) * 0.5
			if movable:
				_dash(caster, origin + dir * 0.4, 0.1, parent, 0, 0.06)
				_pose(caster, dir, WINDUP_FRAME, 0.0)
				_swing(caster, dir, hit, 1.8)
			if ARMS.PRO.legacy:
				_swoosh(origin, dir, r, -half - 15.0, half + 15.0, 0.14, parent, false, 0.06, 3.1, 1.3, ink)
				_flash(tp, 3.0, parent, hit)
			elif CRUSH.wields(caster):   # 2026-12-25 철퇴·망치는 베지 않고 때린다
				CRUSH.play(parent, origin, dir, r, half * 2.0, hit)
				ElementSkills3D._shake(parent, 0.22, 0.2, hit)
			else:   # 2026-12-25 가로 베기 전용 그림
				SWEEP.play(parent, caster, origin, dir, r, half * 2.0, hit)
				ElementSkills3D._shake(parent, 0.1, 0.12, hit)
		"pierce":   # 표적들을 꿰뚫고 지나간다
			var far := clampf(origin.distance_to(tp) + 2.5, 3.0, reach + 1.5)
			if movable:
				_dash(caster, origin + dir * far, 0.13, parent, 6, 0.04)
				_pose(caster, dir, THRUST_FRAME, 0.0, 0.03)   # 칼을 뻗은 채로 지나간다
				_pose(caster, dir, THRUST_FRAME + 1, 1.0, hit + 0.05)
			if ARMS.PRO.legacy:
				_streak(origin, dir, far + 1.0, 1.2, parent, 0.05)
				_flash(origin + dir * far * 0.6, 3.0, parent, hit)
			else:   # 2026-12-26 관통 찌르기 전용 그림
				THRUST.pierce(parent, caster, origin, dir, far, hit)
		"shield_push":   # 방패로 밀어 앞쪽 부채꼴을 한꺼번에 밀어낸다
			if movable:
				_dash(caster, origin + dir * 0.9, 0.1, parent, 2)
				_pose(caster, dir, WINDUP_FRAME, 0.0)
				_swing(caster, dir, hit, 2.0)
			if ARMS.PRO.legacy:
				Blade.wave(parent, origin, dir, float(def.get("reach", reach)), float(def.get("angle", 85.0)), 0.08, ink, true)
			else:   # 2026-12-26 방패 밀어내기 전용 그림
				CLOSE.push(parent, origin, dir, float(def.get("reach", reach)), float(def.get("angle", 85.0)), float(def.get("push", 0.0)), hit)
			ElementSkills3D._shake(parent, 0.1, 0.15, hit)
		"heavy_cut":   # 뛰어올라 앞으로 내려 벤다. 땅이 갈라진다
			if movable:
				_leap(caster, 2.6, hit, parent)
				_dash(caster, origin + dir * 1.0, hit, parent, 0)
				_pose(caster, dir, WINDUP_FRAME, 0.0)   # 공중에서 칼을 치켜든 채 떨어지며 벤다
				_swing(caster, dir, hit, 1.6)
			if ARMS.PRO.legacy:
				_swoosh(tp, dir, 3.2, -130.0, 40.0, 0.1, parent, true, hit - 0.1, 3.1, 1.3, ink)
				_land_crack(tp, 2.2, parent, hit)
				_flash(tp, 4.5, parent, hit)
			else:   # 2026-12-25 내려 베기 전용 그림
				CUTS.heavy(parent, caster, origin, dir, float(def.get("reach", reach)), float(def.get("angle", 55.0)), hit)
			ElementSkills3D._shake(parent, 0.22, 0.3, hit)
		"round_cut":   # 제자리에서 두 바퀴 돌며 둘레를 모두 벤다
			var r := float(def.get("radius", 4.5))
			if movable:
				_spin(caster, 2.0, hit, parent)
			if ARMS.PRO.legacy:
				_swoosh(origin, dir, r, 0.0, 720.0, hit, parent, false, 0.0, 2.6, 1.2, ink)
				_ring(origin, r * 0.4, r, parent, hit, 0.3)
			else:   # 2026-12-25 회전 베기 전용 그림
				ROUND.play(parent, caster, origin, dir, r, hit)
			ElementSkills3D._shake(parent, 0.1 if ARMS.PRO.legacy else 0.18, 0.2, hit)
		"hold_line":   # 뛰어올라 땅을 내리찍어 앞줄에 충격파를 보낸다
			if movable:
				_leap(caster, 2.2, hit, parent)
				_pose(caster, dir, WINDUP_FRAME, 0.0)
				_swing(caster, dir, hit, 1.6)
			if ARMS.PRO.legacy:
				Blade.wave(parent, origin, dir, float(def.get("reach", reach)), float(def.get("angle", 95.0)), hit, ink, false)
				_land_crack(origin + dir * 1.2, 2.0, parent, hit)
			else:   # 2026-12-26 전열 끊기 전용 그림
				CRUSH.line(parent, caster, origin, dir, float(def.get("reach", reach)), float(def.get("angle", 95.0)), hit, CRUSH.impact_sound.bind(parent, origin, art_sfx))
			ElementSkills3D._shake(parent, 0.2, 0.3, hit)
		"finisher":   # 기를 모았다가 표적 뒤로 꿰뚫어 지나가며 X자로 벤다
			if movable:
				_dash(caster, tp + dir * 1.6, 0.06, parent, 6, 0.14)
				_pose(caster, dir, WINDUP_FRAME, 0.0)   # 기 모으기
				_pose(caster, dir, THRUST_FRAME, 0.0, 0.14)   # 꿰뚫고 지나가기
				_swing(caster, -dir, 0.28, 2.4)   # 돌아서서 X자 두 번
				_swing(caster, -dir, 0.35, 2.4)
			if ARMS.PRO.legacy:
				ElementSkills3D._glow_card(origin + Vector3.UP * SLASH_Y, EDGE, 1.6, 0.15, parent)
				_streak(origin, dir, origin.distance_to(tp) + 2.0, 0.9, parent, 0.15)
				_swoosh(tp, dir, 2.8, -135.0, 45.0, 0.08, parent, true, 0.2, 3.1, 1.0, ink)
				_swoosh(tp, dir, 2.8, -45.0, 135.0, 0.08, parent, true, 0.27, 3.1, 1.0, ink)
				_flash(tp, 6.0, parent, hit)
			else:   # 2026-12-26 결정타 전용 그림
				CUTS.finisher(parent, caster, origin, dir, first, hit)
			ElementSkills3D._shake(parent, 0.25, 0.3, hit)
		"axe_hook":
			if movable:
				_swing(caster, dir, hit, 1.7)
			if ARMS.PRO.legacy:
				_swoosh(origin, dir, minf(reach + 0.3, 4.4), 104.0, 5.0, 0.17, parent, false, hit - 0.12, 1.9, 1.15, "iron")
				_flash(tp, 2.4, parent, hit)
			else:   # 2026-12-26 도끼 걸기 전용 그림
				CLOSE.hook(parent, caster, origin, dir, first, hit)
		"axe_sunder":
			if movable:
				_pose(caster, dir, WINDUP_FRAME, 0.0)
				_swing(caster, dir, hit, 1.9)
			_swoosh(tp, dir, 2.6, -145.0, 40.0, 0.14, parent, true, hit - 0.12, 2.9, 1.5, "silver")
			_ring(tp, 0.35, 1.75, parent, hit, 0.22)
			_flash(tp, 3.8, parent, hit)
		"axe_rend":
			if movable:
				_pose(caster, dir, WINDUP_FRAME, 0.0)
				_swing(caster, dir, hit, 1.6)
			var half := float(def.angle) * 0.5
			_swoosh(origin, dir, reach, -half, half, 0.16, parent, false, hit - 0.09, 2.36, 1.66, "iron")
			Blade.wave(parent, origin, dir, reach, float(def.angle), hit, "iron", false)
			_land_crack(origin + dir * 1.9, 2.4, parent, hit)
		"dagger_twin":
			if movable:
				caster.set("art_lock", hit + float(def.echo) + 0.13)
				_pose(caster, dir, THRUST_FRAME, 1.8, hit)
				_pose(caster, dir, THRUST_FRAME, 1.9, hit + float(def.echo))
			if ARMS.PRO.legacy:
				_streak(origin, dir, maxf(1.8, origin.distance_to(tp)), 0.49, parent, hit - 0.04)
			else:   # 2026-12-26 쌍날 찌르기 전용 그림
				THRUST.twin(parent, caster, origin, dir, first, hit, float(def.echo))
		"dagger_low":
			if movable:
				_swing(caster, dir, hit, 2.45)
			if ARMS.PRO.legacy:
				_swoosh(tp, dir, 1.75, -90.0, 65.0, 0.12, parent, false, hit - 0.08, 0.96, 0.66, "silver")
			else:   # 2026-12-26 힘줄 끊기 전용 그림
				CLOSE.tendon(parent, caster, origin, dir, first, hit)
		"dagger_interrupt":
			if movable:
				_pose(caster, dir, THRUST_FRAME, 1.8, hit)
				if caster is PhysicsBody3D:
					var retreat := caster.create_tween()
					retreat.tween_interval(hit + 0.025)
					retreat.tween_callback(_dagger_retreat.bind(caster, -dir))
			if ARMS.PRO.legacy:
				_streak(origin + side * 0.36, dir, maxf(2.0, origin.distance_to(tp) + 0.6), 0.55, parent, hit - 0.05)
				_flash(tp, 3.2, parent, hit)
			else:   # 2026-12-26 틈새 급습 전용 그림
				CLOSE.interrupt(parent, caster, origin, dir, first, hit)
	ARMS.play(str(def.get("art", "")), def, parent, origin, dir, tp, reach, hit)   # 7묶음: 새 방식 층(PRO.legacy면 아무것도 안 함)


static func _dagger_retreat(caster: PhysicsBody3D, dir: Vector3) -> void:
	if caster.get("alive") == false:
		return
	var motion := dir * 0.95
	var contact := KinematicCollision3D.new()
	if caster.test_move(caster.global_transform, motion, contact):
		motion = contact.get_travel()
	caster.create_tween().tween_property(caster, "global_position", caster.global_position + motion, 0.125)


## ── 시전자 움직임 ─────────────────────────────────────────

## 공격 모션 연결: 캐릭터마다 시트의 공격 6칸(0~2 칼 빼기, 3~4 뻗기, 5 거두기)을 동작 시점에 맞춰 튼다.
const WINDUP_FRAME := 1
const STRIKE_FRAME := 3
const THRUST_FRAME := 4


## at초 뒤 face 방향 공격 모션을 frame칸부터 speed배로 튼다(speed 0 = 그 칸에 멈춤).
static func _pose(caster: Node3D, face: Vector3, frame: int, speed: float, at: float = 0.0) -> void:
	if caster.get("_sprite") == null:
		return
	var tw := caster.create_tween()   # 시전자 소유: 시전자가 사라지면 같이 멈춘다
	if at > 0.0:
		tw.tween_interval(at)
	tw.tween_callback(func() -> void:
		var spr: AnimatedSprite3D = caster.get("_sprite")
		if spr == null:
			return
		spr.play(StringName("attack_" + MercSprite3D.dir_name(face)))
		spr.set_frame_and_progress(frame, 0.0)
		spr.speed_scale = speed)


## 칼이 hit초에 뻗는 칸(STRIKE_FRAME)에 오도록 준비 칸부터 휘두른다.
static func _swing(caster: Node3D, face: Vector3, hit: float, speed: float) -> void:
	var lead := (STRIKE_FRAME - WINDUP_FRAME) / (MercSprite3D.ATTACK_FPS * speed)
	_pose(caster, face, WINDUP_FRAME, speed, maxf(0.0, hit - lead))


## 기술이 끝나면 평타 모션 속도를 되돌린다.
static func _speed_back(caster: Node3D, at: float) -> void:
	var tw := caster.create_tween()
	tw.tween_interval(at)
	tw.tween_callback(func() -> void:
		var spr: AnimatedSprite3D = caster.get("_sprite")
		if spr != null:
			spr.speed_scale = 1.0)

static func _face(caster: Node3D, dir: Vector3) -> void:
	var visual: Node3D = caster.get("_visual")
	if visual != null and not dir.is_zero_approx():
		visual.rotation.y = atan2(-dir.x, -dir.z)


## to까지 dur초에 미끄러진다(after초 뒤 시작). 길 밖이면 길 위 가장 가까운 점까지만. ghosts개 잔상을 남긴다.
static func _dash(caster: Node3D, to: Vector3, dur: float, parent: Node, ghosts: int, after: float = 0.0) -> void:
	to.y = caster.global_position.y
	var nav_map := caster.get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(nav_map) > 0:
		var on_nav := NavigationServer3D.map_get_closest_point(nav_map, to)
		to = Vector3(on_nav.x, to.y, on_nav.z)
	var tw := caster.create_tween()
	if after > 0.0:
		tw.tween_interval(after)
	tw.tween_property(caster, "global_position", to, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if caster.get("_sprite") == null:
		return
	for i in ghosts:
		var g := caster.create_tween()
		g.tween_interval(after + dur * float(i) / ghosts)
		g.tween_callback(_ghost.bind(caster, parent))


## 그림만 화면 위쪽으로 떴다가 떨어진다(몸 위치·충돌은 그대로). 내려다보는 카메라라 월드 위쪽으로 띄우면 거의 안 보여서 화면 위 방향으로 띄운다.
static func _leap(caster: Node3D, height: float, dur: float, parent: Node) -> void:
	var visual: Node3D = caster.get("_visual")
	var base := visual.position
	var cam := caster.get_viewport().get_camera_3d()
	var up := (caster.global_basis.inverse() * cam.global_basis.y).normalized() if cam != null else Vector3.UP
	var tw := caster.create_tween()
	tw.tween_property(visual, "position", base + up * height, dur * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(visual, "position", base, dur * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_ghost.bind(caster, parent))


## 몸을 turns바퀴 돌린다. 8방향 그림이 차례로 바뀌어 도는 것으로 보인다.
static func _spin(caster: Node3D, turns: float, dur: float, parent: Node) -> void:
	var visual: Node3D = caster.get("_visual")
	var start := visual.rotation.y
	var tw := caster.create_tween()
	tw.tween_property(visual, "rotation:y", start + TAU * turns, dur)
	var spr: AnimatedSprite3D = caster.get("_sprite")
	if spr != null:   # 도는 동안 휘두르는 그림(공격 중간 칸)을 방향마다 보여준다
		tw.parallel().tween_method(func(yaw: float) -> void:
			if is_instance_valid(spr):
				spr.play(StringName("attack_" + MercSprite3D.dir_name(MercSprite3D.facing_from_yaw(yaw))))
				spr.frame = 3, start, start + TAU * turns, dur)
	if spr == null:
		return
	for i in 4:
		var g := caster.create_tween()
		g.tween_interval(dur * (i + 0.5) / 4.0)
		g.tween_callback(_ghost.bind(caster, parent))


## 지금 그림 한 칸을 푸르스름한 잔상으로 남기고 흐리게 지운다.
static func _ghost(caster: Node3D, parent: Node) -> void:
	if not is_instance_valid(caster) or not is_instance_valid(parent):
		return
	var spr: AnimatedSprite3D = caster.get("_sprite")
	if spr == null or spr.sprite_frames == null:
		return
	var g := Sprite3D.new()
	g.texture = spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
	g.centered = false
	g.offset = spr.offset
	g.pixel_size = spr.pixel_size
	g.billboard = spr.billboard
	g.texture_filter = spr.texture_filter
	g.shaded = false
	g.modulate = GHOST
	g.render_priority = 9
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(g)
	g.global_transform = spr.global_transform
	var tw := g.create_tween()
	tw.tween_property(g, "modulate:a", 0.0, 0.22)
	tw.tween_callback(g.queue_free)


## ── 검기 그림(모두 재질 하나를 같이 쓰고 사라짐은 transparency로: 재질을 새로 만들면 매번 멈춘다) ──

static func _material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_mat.vertex_color_use_as_albedo = true
		_mat.render_priority = 10   # PixelView3D 외곽선 패스에 덮이지 않게(_storm_mat과 같은 이유)
	return _mat


static func _mesh(verts: PackedVector3Array, colors: PackedColorArray) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## 고리 띠 조각(a0→a1, 라디안). 색은 바깥 c_out, 안쪽 c_in.
static func _band(verts: PackedVector3Array, colors: PackedColorArray, r_in: float, r_out: float, a0: float, a1: float, c_in0: Color, c_out0: Color, c_in1: Color, c_out1: Color) -> void:
	var p := [Vector3(cos(a0) * r_in, 0, sin(a0) * r_in), Vector3(cos(a0) * r_out, 0, sin(a0) * r_out),
		Vector3(cos(a1) * r_out, 0, sin(a1) * r_out), Vector3(cos(a1) * r_in, 0, sin(a1) * r_in)]
	var c := [c_in0, c_out0, c_out1, c_in1]
	for idx in [0, 1, 2, 0, 2, 3]:
		verts.append(p[idx])
		colors.append(c[idx])


## 휘두르는 검기: 앞날(밝은 흰색)이 from_deg→to_deg로 돌고 뒤로 금색 꼬리가 옅어진다.
## screen: false = 땅과 나란한 가로 베기(각도 0이 dir), true = 화면 평면의 세로·사선 베기(각도 0이 화면 오른쪽, +가 아래).
## 세로 베기를 dir 축으로 세우면 카메라 쪽으로 벨 때 옆선만 보여서 화면 평면에 그린다. width: 날 두께 배율.
static func _swoosh(center: Vector3, dir: Vector3, radius: float, from_deg: float, to_deg: float, dur: float, parent: Node,
		screen: bool = false, after: float = 0.0, y: float = SLASH_Y, width: float = 1.0, ink := "steel") -> void:
	var sweep := deg_to_rad(to_deg - from_deg)
	var trail := minf(absf(sweep), deg_to_rad(110.0)) * -signf(sweep)
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = Vector3(center.x, center.y + y, center.z)
	var fwd := dir if not dir.is_zero_approx() else Vector3.FORWARD
	var cam := parent.get_viewport().get_camera_3d()
	if screen and cam != null:
		var cb := cam.global_basis.orthonormalized()
		root.global_basis = Basis(cb.x, cb.z, -cb.y)   # 로컬 X = 화면 오른쪽, Y = 화면 법선, Z = 화면 아래
	else:
		root.global_basis = Basis(Vector3.UP, -atan2(fwd.z, fwd.x))
	var pivot := Geo.make(root, Blade.crescent(radius, trail, width, ink), &"SwordArc", root.global_position, root.global_basis)
	pivot.rotation.y = -deg_to_rad(from_deg)   # 로컬 +X가 앞(dir), 각도는 앞에서부터
	pivot.visible = after <= 0.0
	var tw := root.create_tween()
	if after > 0.0:
		tw.tween_interval(after)
		tw.tween_callback(pivot.show)
	tw.tween_property(pivot, "rotation:y", -deg_to_rad(to_deg), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(pivot, "transparency", 1.0, 0.28)
	tw.tween_callback(root.queue_free)


## 찌르기 궤적: 앞으로 쭉 뻗는 가는 창날 모양 빛.
static func _streak(origin: Vector3, dir: Vector3, length: float, width: float, parent: Node, dur: float) -> void:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var p := [Vector3(0, 0, 0), Vector3(length * 0.55, 0, width * 0.5), Vector3(length, 0, 0), Vector3(length * 0.55, 0, -width * 0.5)]
	var c := [Color(EDGE, 0.0), Color(EDGE, 0.6), Color(CORE, 1.0), Color(EDGE, 0.6)]
	for idx in [0, 1, 2, 0, 2, 3]:
		verts.append(p[idx])
		colors.append(c[idx])
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = origin + Vector3.UP * SLASH_Y
	# 땅과 화면 사이로 세워 위에서도 띠로 보이게 살짝 기울인다
	root.global_basis = Basis(Vector3.UP, -atan2(dir.z, dir.x)) * Basis(Vector3.RIGHT, deg_to_rad(35.0))
	var mi := _mesh(verts, colors)
	root.add_child(mi)
	mi.scale = Vector3(0.05, 1.0, 1.0)
	var tw := root.create_tween()
	tw.tween_property(mi, "scale:x", 1.0, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(mi, "transparency", 1.0, 0.3)
	tw.tween_callback(root.queue_free)


## 바닥 충격 고리: r0→r1로 퍼지며 사라진다(after초 뒤).
static func _ring(at: Vector3, r0: float, r1: float, parent: Node, after: float, dur: float) -> void:
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var seg := 32
	for i in seg:
		_band(verts, colors, 0.7, 1.0, TAU * i / seg, TAU * (i + 1) / seg, Color(EDGE, 0.0), Color(CORE, 0.9), Color(EDGE, 0.0), Color(CORE, 0.9))
	_spread(verts, colors, at + Vector3.UP * 0.15, Basis(), r0, r1, parent, after, dur)


static func _spread(verts: PackedVector3Array, colors: PackedColorArray, at: Vector3, basis: Basis, r0: float, r1: float, parent: Node, after: float, dur: float) -> void:
	var mi := _mesh(verts, colors)
	mi.visible = after <= 0.0
	parent.add_child(mi)
	mi.global_transform = Transform3D(basis.scaled(Vector3(r0, 1.0, r0)), at)
	var tw := mi.create_tween()
	if after > 0.0:
		tw.tween_interval(after)
		tw.tween_callback(mi.show)
	tw.tween_property(mi, "global_basis", basis.scaled(Vector3(r1, 1.0, r1)), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mi, "transparency", 1.0, dur).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)


## 닿는 순간 번쩍임(after초 뒤).
static func _flash(at: Vector3, size: float, parent: Node, after: float) -> void:
	parent.create_tween().tween_interval(after).finished.connect(func() -> void:
		if is_instance_valid(parent):
			ElementSkills3D._glow_card(at + Vector3.UP * SLASH_Y, EDGE, size, 0.22, parent))


## 내리찍은 자리 바닥 균열 + 충격 고리.
static func _land_crack(at: Vector3, radius: float, parent: Node, after: float) -> void:
	_ring(at, 0.5, radius * 1.4, parent, after, 0.3)
	parent.create_tween().tween_interval(after).finished.connect(func() -> void:
		if is_instance_valid(parent):
			ElementSkills3D._ground_patch(at, radius, parent, ElementSkills3D._crack_tex(), Color.WHITE, 1.0, 0.08, 0.6, 0.6))


static func _sound(id: String, at: Vector3, parent: Node) -> void:
	var audio := parent.get_tree().root.get_node_or_null("AudioManager")
	if audio != null and audio.has_method("play_id"):
		audio.play_id(id, at)
