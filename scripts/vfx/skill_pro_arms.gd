extends RefCounted
## 7묶음(2026-12-24): 약했던 무기 기술의 새 방식 층. SwordArts3D.perform()이 예전 칼 궤적을 그린 뒤 PRO.legacy가 아니면 부른다.
## 피해·범위·시점은 그대로(모두 표의 delay = 닿는 순간 hit에 맞춘다). 칼 궤적(실제 무기 끝 경로)은 그대로 두고, 닿는 순간의 층만 더한다.
## 고른 까닭과 참고: D:/game-art/skill-vfx-pro-20261223/batch7/README.md

const PRO := preload("res://scripts/vfx/skill_pro.gd")
const VOL := preload("res://scripts/vfx/skill_pro_vol.gd")
const Y := Vector3.UP


static func play(art: String, def: Dictionary, parent: Node, origin: Vector3, dir: Vector3, tp: Vector3, reach: float, hit: float) -> void:
	if PRO.legacy or not is_instance_valid(parent):
		return
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	if d == Vector3.ZERO:
		return
	match art:
		"heavy_cut":
			heavy_cut(parent, tp, d, hit)
		"hold_line":
			shock_front(parent, origin, d, float(def.get("reach", reach)), float(def.get("angle", 95.0)), hit, "steel")
		"axe_rend":
			shock_front(parent, origin, d, reach, float(def.get("angle", 84.0)), hit, "iron")
		"axe_sunder":
			sunder(parent, tp, d, hit)
		"hamstring", "dagger_low":
			low_cut(parent, tp, d, hit)
		# 8묶음: 나머지 무기 기술 — 0.1초 남짓 작은 강철 초승달뿐이라 약했다(시트 batch8/sheet_weapons_before.jpg)
		"quick_cut":
			arc_cut(parent, tp, d, 2.6, -40.0, Color(0.85, 0.93, 1.0), hit - 0.04, "steel")
			arc_cut(parent, tp, d, 2.4, 40.0, Color(0.6, 0.8, 1.0), hit + 0.08, "steel")
		"lunge":
			thrust(parent, origin, d, maxf(3.5, origin.distance_to(tp) + 1.5), tp, Color(0.85, 0.93, 1.0), hit - 0.03, "steel", 1.0)
		"pierce":
			thrust(parent, origin, d, clampf(origin.distance_to(tp) + 3.5, 4.0, reach + 2.5), tp, Color(1.0, 0.72, 0.8), hit - 0.03, "steel", 1.3)
		"pommel":
			blunt(parent, tp, d, 1.0, hit)
		"shield_bash":
			blunt(parent, tp, d, 1.4, hit)
		"sweep":
			fan_cut(parent, origin, d, float(def.get("reach", reach)), float(def.get("angle", 110.0)), Color(0.8, 0.9, 1.0), hit, "steel")
		"shield_push":
			PRO._arc_front(parent, "steel", origin, d, float(def.get("reach", reach)), float(def.get("angle", 85.0)), 0.3, hit - 0.05, 1.4)
			PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(Y.cross(d), d + Y * 0.3), origin + d * 1.6 + Y * 0.3), Vector3(1.4, 0.0, 0.4), 10, 0.8, Vector2(1.4, 2.4), Vector2(3.0, 5.5), 0.0, 35.0, 0.0, hit, 1.0)
			PRO.emitter(parent, "steel_spark", Transform3D(PRO._dir_basis(Y.cross(d), d), origin + d * 1.0 + Y * 1.0), 0.4, 20, 0.35, Vector2(0.06, 0.12), Vector2(6.0, 10.0), 6.0, 45.0, 0.0, hit, 1.0)
		"round_cut":
			round_cut(parent, origin, float(def.get("radius", 4.5)), hit)
		"finisher":
			x_cut(parent, tp, d, hit + 0.2)
		"axe_hook":
			arc_cut(parent, tp, d, 2.6, 60.0, Color(1.0, 0.45, 0.25), hit - 0.04, "iron")
		"dagger_twin":
			thrust(parent, origin, d, maxf(2.2, origin.distance_to(tp) + 0.8), tp, Color(0.85, 0.93, 1.0), hit - 0.03, "steel", 0.7)
			thrust(parent, origin + Y.cross(d) * 0.3, d, maxf(2.2, origin.distance_to(tp) + 0.8), tp, Color(0.6, 0.8, 1.0), hit + float(def.get("echo", 0.12)) - 0.03, "steel", 0.7)
		"dagger_interrupt":
			thrust(parent, origin, d, maxf(2.4, origin.distance_to(tp) + 0.8), tp, Color(0.95, 0.95, 1.0), hit - 0.03, "steel", 0.8)
			stab_glint(parent, origin + Y * 1.1, tp + d * 0.6, hit - 0.02)   # 8묶음 검토: 짧고 날카로운 찌르기 빛
			# 끊김 표시: 맞은 머리 높이에서 사방으로 튀는 흰 별 + 짧은 고리
			VOL.shell(parent, VOL.disk(0.82, 0.0), "steel", Transform3D(PRO._dir_basis(Y.cross(d), Y).scaled(Vector3(1.2, 1.0, 1.2)), tp + Y * 2.0), 0.3, hit, 0.0, Vector3(0.2, 1.0, 0.2), 0.1, 0.4)
			PRO.emitter(parent, "steel_spark", Transform3D(Basis.IDENTITY, tp + Y * 2.0), 0.2, 16, 0.35, Vector2(0.08, 0.14), Vector2(5.0, 8.0), 2.0, 180.0, 0.0, hit, 1.0)


## 내려 베기: 닿는 자리에 세로로 선 칼빛 한 줄 → 칼이 지나간 방향으로 땅이 길게 갈라지며 밑이 잠깐 달아오름, 흙·돌이 양옆으로 튐.
## (참고: Diablo IV Hammer of the Ancients 지진선, Lost Ark 버서커 내려찍기 직선 균열)
static func heavy_cut(parent: Node, tp: Vector3, d: Vector3, hit: float) -> void:
	var across := Y.cross(d)
	var foot := Vector3(tp.x, tp.y, tp.z)
	VOL.shell(parent, VOL.wall(0.02), "steel", Transform3D(Basis(d, Y, -across).scaled(Vector3(3.4, 3.6, 1.0)), foot - d * 0.4), 0.22, hit - 0.04, 0.0, Vector3(1.0, 0.2, 1.0), 0.06, 0.3)
	PRO.ground(parent, "crack", foot + d * 1.2 + Y * 0.04, Basis(across * 1.1, Y, d * 3.6), 1.3, 0.08, hit + 0.35, hit,
			Color(0.05, 0.04, 0.03, 0.95), Color("ffb060"), Color("fff2d0"))
	PRO.emitter(parent, "rock", Transform3D(PRO._dir_basis(across, Y + d * 0.2), foot + d * 0.8 + Y * 0.2), Vector3(0.3, 0.0, 1.4), 18, 0.7, Vector2(0.3, 0.6), Vector2(5.0, 9.0), 22.0, 35.0, 0.0, hit, 1.0)
	PRO.emitter(parent, "steel_spark", Transform3D(Basis.IDENTITY, foot + Y * 0.6), 0.3, 22, 0.35, Vector2(0.08, 0.16), Vector2(7.0, 12.0), 10.0, 70.0, 0.0, hit, 1.0)
	PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(across, d + Y * 0.3), foot + d * 1.0 + Y * 0.3), Vector3(0.4, 0.0, 1.4), 6, 0.8, Vector2(1.6, 2.4), Vector2(1.5, 3.0), 0.0, 40.0, 0.0, hit + 0.02, 1.0)
	PRO.flash(parent, foot + Y * 1.2, Color("ffe2b0"), 2.2, 4.0, 0.04, 0.25, hit)
	for i in 4:   # a2: 금이 적 무리 밑에 가려 안 보였다 → 칼 방향으로 돌 이빨이 차례로 솟는 지진선
		var at := foot + d * (0.7 + 0.8 * i) + across * (0.25 if i % 2 == 0 else -0.25)
		ElementSkills3D._crystal(parent, at, Basis(across, -deg_to_rad(18.0)) * Basis(Y, i * 1.7), 0.9 - 0.08 * i, 1.8 - 0.2 * i, hit + 0.035 * i, 0.3, "rock")


## 전열 끊기·전열 파쇄: 내리찍은 자리에서 부채꼴 끝까지 밀려 나가는 충격 전선(밝은 결) + 그 뒤로 땅이 줄줄이 갈라지고 돌 조각이 솟았다 무너짐.
## steel = 검(푸른 흰 결), iron = 도끼(붉게 달아오른 균열). (참고: LoL Sion Q 부채꼴 균열, Diablo IV Upheaval 앞으로 쏟아지는 흙, Lost Ark 디스트로이어 충격파)
static func shock_front(parent: Node, origin: Vector3, d: Vector3, reach: float, angle: float, hit: float, look: String) -> void:
	var across := Y.cross(d)
	var half := deg_to_rad(angle * 0.5)
	var hot := Color("ff5a20") if look == "iron" else Color("9fd0ff")
	var core := Color("ffd0a0") if look == "iron" else Color("f0f8ff")
	if look != "iron":   # 최종 검토: 전열 파쇄에 옅은 하늘색이 섞여 예전 붉은 날보다 약했다 → 도끼는 붉은 것만
		PRO._arc_front(parent, "steel", origin, d, reach, angle, 0.3, hit, 0.5, 0.2)
	PRO.flash(parent, origin + d * 1.0 + Y * 0.8, core, 2.4, reach + 1.0, 0.05, 0.3, hit)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_usec() % 100000)
	for row in 3:
		var f := (row + 1.0) / 3.4
		var dist := reach * f
		var t := hit + 0.3 * f * 0.9
		var mid := origin + d * dist
		if row == 0:   # a1: 부채꼴 전체에 깐 금이 네온 벌집무늬(평평한 무늬)로 보였다 → 내리찍은 앞에만, 빛은 짧고 어둡게
			PRO.ground(parent, "crack", mid + Y * 0.05, Basis(across * 2.4, Y, d * 2.0), 1.0, 0.04, t + 0.12, t,
					Color(0.04, 0.03, 0.02, 0.9), hot.darkened(0.45), core.darkened(0.2))
		var n := 2 + row
		for i in n:
			var k := (i + 0.5) / n * 2.0 - 1.0 + rng.randf_range(-0.1, 0.1)
			var ray := d.rotated(Y, half * 0.85 * k)
			var lean := Basis(ray.cross(Y).normalized(), -deg_to_rad(rng.randf_range(20, 35))) * Basis(Y, rng.randf() * TAU)
			ElementSkills3D._crystal(parent, origin + ray * dist, lean, rng.randf_range(0.9, 1.3), rng.randf_range(1.6, 2.2), t, 0.3, "rock")
		PRO.emitter(parent, "rock", Transform3D(PRO._dir_basis(across, Y + d * 0.4), mid + Y * 0.2), Vector3(dist * sin(half) * 0.8, 0.0, 0.3), 5 + row * 2, 0.6, Vector2(0.25, 0.5), Vector2(5.0, 8.0), 20.0, 25.0, 0.0, t, 1.0)
		PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(across, d + Y * 0.4), mid + Y * 0.4), Vector3(dist * sin(half) * 0.7, 0.0, 0.3), 2 + row, 0.7, Vector2(1.4, 2.2), Vector2(1.5, 3.0), 0.0, 25.0, 0.0, t, 1.0)
	PRO.emitter(parent, "iron_spark" if look == "iron" else "steel_spark", Transform3D(Basis.IDENTITY, origin + d * 1.0 + Y * 0.4), 0.4, 26, 0.4, Vector2(0.08, 0.16), Vector2(6.0, 11.0), 12.0, 70.0, 0.0, hit, 1.0)


## 갑주 깨기: 최종 검토 — 흰 유리병처럼 보였다 → 주황 쇠빛으로 내려찍는 날 + 갈라지는 땅 + 튀는 큰 돌 파편과 쇠 불티.
## (참고: Diablo IV Rend·Lost Ark "부위 파괴" 쇳조각, Dota2 Slardar Corrosive Haze 방어 깎임 표시 — 수치 글자는 없음)
static func sunder(parent: Node, tp: Vector3, d: Vector3, hit: float) -> void:
	var across := Y.cross(d)
	var foot := Vector3(tp.x, tp.y, tp.z)
	VOL.shell(parent, VOL.wall(0.02), "iron", Transform3D(Basis(d, Y, -across).scaled_local(Vector3(1.6, 3.8, 1.0)), foot), 0.32, hit - 0.04, 0.0, Vector3(1.0, 0.2, 1.0), 0.05, 0.3)
	VOL.shell(parent, VOL.wall(0.02), "iron_glow", Transform3D(Basis(d, Y, -across).scaled_local(Vector3(0.8, 3.6, 1.0)), foot + across * 0.02), 0.24, hit - 0.04, 0.0, Vector3(1.0, 0.2, 1.0), 0.05, 0.3)
	PRO.ground(parent, "crack", foot + Y * 0.04, Basis.IDENTITY.scaled(Vector3(2.4, 1.0, 2.4)), 1.0, 0.05, hit + 0.25, hit,
			Color(0.05, 0.03, 0.02, 0.9), Color("ff7a2a"), Color("ffd8a0"))
	PRO.chunks(parent, foot + Y * 0.3, 7, Vector2(0.7, 1.1), Vector2(4.5, 7.0), hit, 0.65)   # 2차: 0.3~0.5는 안 보였다
	PRO.emitter(parent, "iron_spark", Transform3D(Basis.IDENTITY, foot + Y * 1.2), 0.4, 34, 0.45, Vector2(0.1, 0.2), Vector2(6.0, 11.0), 16.0, 80.0, 0.0, hit, 1.0)
	PRO.emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, foot + Y * 0.3), 0.5, 5, 0.7, Vector2(1.2, 1.8), Vector2(1.5, 2.5), 0.0, 50.0, 0.0, hit, 1.0)
	PRO.flash(parent, foot + Y * 1.2, Color("ff9a4a"), 2.6, 4.0, 0.04, 0.25, hit)


## 다리 베기·힘줄 끊기: 최종 검토 — 흰 유리 띠에 점무늬 → 무늬 없는 가늘고 날카로운 베기 궤적(밝은 심 한 줄 + 옅은 날빛) + 흙먼지 + 발밑 자국.
## (참고: Hades 단검 낮은 베기, LoL 탈론·파이크 감속 베기 — 발밑 자국)
static func low_cut(parent: Node, tp: Vector3, d: Vector3, hit: float) -> void:
	var across := Y.cross(d)
	var b := Basis(across, Y, d).rotated(Y, deg_to_rad(-170.0))
	_slash(parent, VOL.blades(1, 150.0, 0.05, 0.12), Transform3D(b.scaled(Vector3(3.2, 1.0, 3.2)), tp + Y * 0.4 - d * 0.3), Color(1.0, 1.0, 1.0), 0.2, hit - 0.04)
	_slash(parent, VOL.blades(1, 145.0, 0.12, 0.12), Transform3D(b.scaled(Vector3(3.3, 1.0, 3.3)), tp + Y * 0.38 - d * 0.3), Color(0.55, 0.75, 1.0), 0.26, hit - 0.04)
	PRO.ground(parent, "scorch", tp + Y * 0.03, Basis(across * 2.4, Y, d * 0.35), 1.2, 0.05, 0.0, hit,
			Color(0.04, 0.03, 0.03, 0.7), Color(0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0))
	PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(across, across + Y * 0.2), tp + Y * 0.2), Vector3(0.9, 0.0, 0.3), 6, 0.7, Vector2(1.2, 1.8), Vector2(1.5, 2.5), 0.0, 30.0, 0.0, hit, 1.0)
	PRO.emitter(parent, "steel_spark", Transform3D(PRO._dir_basis(across, across), tp + Y * 0.4), 0.2, 12, 0.3, Vector2(0.06, 0.12), Vector2(5.0, 9.0), 8.0, 40.0, 0.0, hit, 1.0)


## 무늬 없는 단색 빛 띠(가산 혼합). 짧게 늘어나며 나타났다 life초에 사라진다.
## 같은 조합의 재질이 하나도 없으면 엔진이 셰이더를 버려, 베기가 다 사라진 뒤 쓸 때마다 12~16ms씩 다시 컴파일했다(HITCH.md). 하나를 계속 잡아 둔다.
static var _keep: StandardMaterial3D


static func _slash(parent: Node, mesh: Mesh, xf: Transform3D, col: Color, life: float, delay: float) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.albedo_color = Color(col, 0.0)
	if _keep == null:
		_keep = m   # 실제로 붙어 셰이더가 만들어진 재질이어야 한다(붙지 않은 복사본은 셰이더를 만들지 않아 소용없었다)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_transform = xf
	mi.add_to_group(&"skill_vfx_3d")
	var tw := mi.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_interval(maxf(delay, 0.0))
	tw.tween_property(m, "albedo_color:a", 1.0, 0.03)
	tw.tween_property(m, "albedo_color:a", 0.0, life).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)



## ── 8묶음 공용 층 ── 참고: Dota2 Sven Great Cleave(휘두름 궤적), Juggernaut Omni Slash(주황 번쩍 베기) 공식 영상, Hades 칼 베기(기억)
## 닿는 자리의 큰 초승달 베기: 밝은 심 + 옅은 날빛 두 장(무늬 없는 가산 띠) + 불티 + 땅 긁힘. 0.3~0.4초 남는다.
static func arc_cut(parent: Node, tp: Vector3, d: Vector3, size: float, tilt: float, col: Color, delay: float, metal: String) -> void:
	var across := Y.cross(d)
	var b := Basis(across, Y, d).rotated(Y, deg_to_rad(-170.0)).rotated(d, deg_to_rad(tilt))
	_slash(parent, VOL.blades(1, 160.0, 0.06, 0.1), Transform3D(b.scaled(Vector3.ONE * size), tp + Y * 1.1 - d * 0.4), Color(1.0, 1.0, 1.0), 0.22, delay)
	_slash(parent, VOL.blades(1, 150.0, 0.2, 0.1), Transform3D(b.scaled(Vector3.ONE * size * 1.05), tp + Y * 1.08 - d * 0.4), col, 0.34, delay)
	PRO.emitter(parent, metal + "_spark", Transform3D(PRO._dir_basis(across, across + d * 0.5), tp + Y * 1.1), 0.3, 18, 0.35, Vector2(0.07, 0.13), Vector2(5.0, 9.0), 8.0, 50.0, 0.0, delay + 0.03, 1.0)
	PRO.flash(parent, tp + Y * 1.2, col, 1.8, 3.0, 0.03, 0.2, delay + 0.03)


## 찌르기: 몸에서 표적 너머로 뻗는 가는 빛줄기(밝은 심 + 옅은 날빛) + 꿰뚫린 자리 불티 원뿔 + 발밑 흙먼지 차기.
static func thrust(parent: Node, origin: Vector3, d: Vector3, length: float, tp: Vector3, col: Color, delay: float, metal: String, s: float) -> void:
	var across := Y.cross(d)
	var yv := (across * 0.75 + Y * 0.66).normalized()   # 띠를 비스듬히 눕혀 위에서 봐도 두께가 보이게
	var lay := Basis(d, yv, d.cross(yv))   # 벽의 X = 진행 방향
	var mid := origin + d * length * 0.5 + Y * 1.1
	_slash(parent, VOL.wall(0.0), Transform3D(lay.scaled_local(Vector3(length, 0.12 * s, 1.0)), mid - lay.y * 0.06 * s), Color(1.0, 1.0, 1.0), 0.2, delay)
	_slash(parent, VOL.wall(0.0), Transform3D(lay.scaled_local(Vector3(length * 1.05, 0.38 * s, 1.0)), mid - lay.y * 0.19 * s), col, 0.32, delay)
	PRO.emitter(parent, metal + "_spark", Transform3D(PRO._dir_basis(across, d), tp + Y * 1.1), 0.2, int(22 * s), 0.35, Vector2(0.07, 0.13), Vector2(6.0, 11.0), 6.0, 30.0, 0.0, delay + 0.04, 1.0)
	PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(across, -d + Y * 0.3), origin + Y * 0.2), Vector3(0.5, 0.0, 0.2), 5, 0.6, Vector2(1.0, 1.6), Vector2(1.5, 3.0), 0.0, 30.0, 0.0, delay, 1.0)
	PRO.flash(parent, tp + Y * 1.2, col, 2.0 * s, 3.0, 0.03, 0.2, delay + 0.04)


## 묵직한 둔기 타격(자루 치기·방패 강타): 맞은 자리 흰 충격 고리 + 사방 불티 + 발밑 흙먼지 고리와 작은 금. s = 세기.
static func blunt(parent: Node, tp: Vector3, d: Vector3, s: float, hit: float) -> void:
	var foot := Vector3(tp.x, tp.y, tp.z)
	VOL.shell(parent, VOL.disk(0.75, 0.0), "steel", Transform3D(PRO._dir_basis(Y.cross(d), -d).scaled(Vector3(1.3, 1.0, 1.3) * s), tp + Y * 1.2 - d * 0.3), 0.32, hit, 0.0, Vector3(0.2, 1.0, 0.2), 0.12, 0.4)
	PRO.emitter(parent, "steel_spark", Transform3D(Basis.IDENTITY, tp + Y * 1.2), 0.2, int(18 * s), 0.4, Vector2(0.08, 0.15), Vector2(4.0, 8.0), 6.0, 180.0, 0.0, hit, 1.0)
	PRO.emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, foot + Y * 0.2), [0.9 * s, 0.5 * s], int(8 * s), 0.7, Vector2(1.2, 1.9) * s, Vector2(0.4, 1.0), 0.0, 40.0, 0.0, hit, 1.0, Vector2(2.0, 3.5))
	PRO.ground(parent, "crack", foot + Y * 0.04, Basis.IDENTITY.scaled(Vector3.ONE * 1.4 * s), 1.0, 0.05, 0.25, hit, Color(0.05, 0.04, 0.03, 0.8), Color("8fb4ff"), Color("e6efff"))
	PRO.flash(parent, tp + Y * 1.2, Color("dce8ff"), 2.4 * s, 3.5, 0.04, 0.25, hit)


## 가로 베기: 부채꼴 끝까지 펼쳐지는 큰 날빛 부채(심 + 날빛) + 부채 끝을 따라 흙먼지 + 불티.
static func fan_cut(parent: Node, origin: Vector3, d: Vector3, reach: float, angle: float, col: Color, hit: float, metal: String) -> void:
	var across := Y.cross(d)
	var b := Basis(across, Y, d).rotated(Y, deg_to_rad(-180.0 + (180.0 - angle - 20.0) * 0.5))
	_slash(parent, VOL.blades(1, angle + 20.0, 0.05, 0.1), Transform3D(b.scaled(Vector3.ONE * reach * 0.9), origin + Y * 1.0), Color(1.0, 1.0, 1.0), 0.24, hit - 0.04)
	_slash(parent, VOL.blades(1, angle + 15.0, 0.22, 0.1), Transform3D(b.scaled(Vector3.ONE * reach * 0.93), origin + Y * 0.98), col, 0.36, hit - 0.04)
	var half := deg_to_rad(angle * 0.5)
	for k in 3:
		var a := lerpf(-half, half, k / 2.0)
		var at := origin + d.rotated(Y, a) * reach * 0.8
		PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(across, d.rotated(Y, a) + Y * 0.3), at + Y * 0.2), 0.4, 4, 0.6, Vector2(1.0, 1.6), Vector2(1.5, 3.0), 0.0, 30.0, 0.0, hit, 1.0)
		PRO.emitter(parent, metal + "_spark", Transform3D(PRO._dir_basis(across, d.rotated(Y, a)), at + Y * 1.0), 0.2, 8, 0.3, Vector2(0.06, 0.12), Vector2(5.0, 8.0), 6.0, 40.0, 0.0, hit, 1.0)


## 회전 베기: 몸 둘레를 두 바퀴 도는 날빛 고리(돌아가며 사라짐) + 바깥으로 구르는 흙먼지 고리 + 사방 불티.
static func round_cut(parent: Node, origin: Vector3, r: float, hit: float) -> void:
	VOL.shell(parent, VOL.blades(2, 160.0, 0.18, 0.1), "steel", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * r * 0.9), origin + Y * 1.0), 0.5, 0.0, 1.6, Vector3(0.5, 1.0, 0.5), 0.15, 0.45)
	_slash(parent, VOL.blades(2, 170.0, 0.05, 0.1), Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * r * 0.88), origin + Y * 1.02), Color(1.0, 1.0, 1.0), 0.3, hit - 0.05)
	PRO.emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, origin + Y * 0.2), [r * 0.7, r * 0.45], 14, 0.8, Vector2(1.4, 2.2), Vector2(0.4, 1.0), 0.0, 40.0, 0.0, hit, 1.0, Vector2(3.0, 5.0))
	PRO.emitter(parent, "steel_spark", Transform3D(Basis.IDENTITY, origin + Y * 1.0), [r * 0.8, r * 0.7], 30, 0.35, Vector2(0.06, 0.12), Vector2(1.0, 2.0), 6.0, 30.0, 0.3, 0.0, 0.0, Vector2(4.0, 7.0))


## 결정타: 표적에 큰 붉은 X 두 줄(쇠빛 날 + 붉은 빛) + 땅에 X 베인 자국 + 큰 붉은 불티와 번쩍임.
static func x_cut(parent: Node, tp: Vector3, d: Vector3, delay: float) -> void:
	var across := Y.cross(d)
	for k in 2:
		var lean := deg_to_rad(40.0 if k == 0 else -40.0)
		var b := Basis(across, Y, d).rotated(d, lean)
		VOL.shell(parent, VOL.wall(0.0), "iron", Transform3D(b.scaled_local(Vector3(0.5, 4.2, 1.0)), tp + Y * 1.2 - b.y * 2.1), 0.5, delay + 0.07 * k, 0.0, Vector3(1.0, 0.1, 1.0), 0.06, 0.5, 2.0)
		VOL.shell(parent, VOL.wall(0.0), "iron_glow", Transform3D(b.scaled_local(Vector3(0.22, 4.0, 1.0)), tp + Y * 1.2 - b.y * 2.0), 0.35, delay + 0.07 * k, 0.0, Vector3(1.0, 0.1, 1.0), 0.05, 0.4, 3.0)
		PRO.ground(parent, "scorch", tp + Y * 0.03, Basis(across.rotated(Y, lean) * 0.25, Y, d.rotated(Y, lean) * 2.4), 1.4, 0.05, 0.0, delay + 0.07 * k, Color(0.12, 0.02, 0.02, 0.75), Color(0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0))
	PRO.emitter(parent, "iron_spark", Transform3D(Basis.IDENTITY, tp + Y * 1.2), 0.3, 30, 0.45, Vector2(0.1, 0.2), Vector2(5.0, 9.0), 8.0, 180.0, 0.0, delay, 1.0)
	PRO.flash(parent, tp + Y * 1.3, Color("ff5a3a"), 3.5, 4.5, 0.05, 0.3, delay)


## 8묶음 검토: 단검 기본기(틈새 급습·비껴 찌르기)가 나간 줄 보이게 하는 짧고 날카로운 찌르기 빛 하나. 0.16초, 크지 않게.
static func stab_glint(parent: Node, from: Vector3, to: Vector3, delay := 0.0) -> void:
	var d := to - from
	if d.length() < 0.1:
		return
	var y := d.normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	# 몸 앞(0.7m)에서 시작해 시전자 몸에 묻히지 않게, 끝이 가는 밝은 강철 빛
	var start := from + y * 0.7
	VOL.shell(parent, VOL.tube(0.5, 0.06, 1.0), "steel", Transform3D(Basis(x, y, x.cross(y)).scaled_local(Vector3(0.34, (to - start).length(), 0.34)), start), 0.2, delay, 0.0, Vector3(1.0, 0.3, 1.0), 0.05, 0.5)
	PRO.emitter(parent, "steel_spark", Transform3D(Basis(x, y, x.cross(y)), to), 0.05, 8, 0.2, Vector2(0.06, 0.1), Vector2(4.0, 7.0), 0.0, 25.0, 0.0, delay, 1.0)
	PRO.flash(parent, to, Color(0.9, 0.95, 1.0), 2.2, 3.0, 0.03, 0.14, delay)
