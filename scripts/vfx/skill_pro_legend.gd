extends RefCounted
## 6묶음: 전설 액티브(란 사형선고·황금 탄막·황금의 심판, 발테르 반격·대지 분쇄·불멸, 카르딘 흑철참·처형·만인의 참수)의 새 그림.
## 판정·시점은 각 스킬 코드가 그대로 갖고, 여기는 그 자리에서 그림만 낸다. PRO.legacy면 부르지 않는다.
## 겹: 밝은 심(add) + 속성색 몸통 + 둘레 입자/연기 + 바닥 자국. 흰색은 가장 뜨거운 곳에만.

const PRO := preload("res://scripts/vfx/skill_pro.gd")
const VOL := preload("res://scripts/vfx/skill_pro_vol.gd")
const UP := Vector3.UP


## 표적을 따라다니는 겹(VOL.shell은 세계 좌표에 고정이라 표식처럼 붙어 다니는 것은 따로).
static func _stick(target: Node3D, mesh: Mesh, look: String, local: Transform3D, life: float, spin := 0.0, erode := 0.8) -> void:
	var mi := MeshInstance3D.new()
	mi.name = &"ProLegend_" + look
	mi.mesh = mesh
	mi.material_override = VOL.material(look)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 4.0
	target.add_child(mi)
	mi.add_to_group(&"skill_vfx_3d")
	mi.transform = local
	var put := func(v: float):
		mi.transform = local * Transform3D(Basis(UP, TAU * spin * v * life), Vector3.ZERO)
		mi.set_instance_shader_parameter(&"t", v * life)
		mi.set_instance_shader_parameter(&"age", maxf(0.0, (v - erode) / (1.0 - erode)))
		mi.set_instance_shader_parameter(&"fade", minf(v * life / 0.12, 1.0))
	put.call(0.0)
	var tw := mi.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(put, 0.0, 1.0, life)
	tw.tween_callback(mi.queue_free)


static func _foot(at: Vector3) -> Vector3:
	return Vector3(at.x, 0.05, at.z)


static func _flat(d: Vector3) -> Vector3:
	var f := Vector3(d.x, 0.0, d.z)
	return f.normalized() if f.length() > 0.001 else Vector3.FORWARD


## ── 란 ────────────────────────────────────────────────────────────

## 사형선고: 하늘에서 표적에 꽂히는 금빛 빛줄기(0.35초) + 머리 위에서 도는 금빛 표식 고리와 발밑 고리(표식 시간 내내, 끝에 녹음).
static func sentence_mark(parent: Node, target: Node3D, seconds: float) -> void:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return
	var foot := _foot(target.global_position)
	VOL.shell(parent, VOL.tube(0.3, 0.8, 1.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 10.0, 1.0)), foot), 0.4, 0.0, 1.5, Vector3(0.2, 1.0, 0.2), 0.06, 0.3)
	VOL.shell(parent, VOL.tube(0.5, 0.9, 0.7), "gold_body", Transform3D(Basis.IDENTITY.scaled(Vector3(1.4, 1.2, 1.4)), foot), 0.5, 0.05, 0.6, Vector3(0.3, 1.0, 0.3), 0.12, 0.4)
	PRO.emitter(parent, "gold_spark", Transform3D(Basis.IDENTITY, foot + UP * 0.4), 0.6, 18, 0.45, Vector2(0.06, 0.12), Vector2(3.0, 6.0), 8.0, 70.0, 0.0, 0.05, 1.0)
	PRO.flash(parent, foot + UP * 2.0, Color("ffc860"), 2.0, 4.0, 0.06, 0.3)
	var s := 1.0 / maxf(0.3, target.scale.x)   # 적 크기 배율과 상관없이 같은 크기
	_stick(target, VOL.disk(0.72, 0.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(1.5, 1.0, 1.5) * s), UP * 4.6 * s), seconds, 0.35, 0.9)
	_stick(target, VOL.blades(3, 70.0, 0.35, 0.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(1.9, 1.0, 1.9) * s), UP * 4.6 * s), seconds, -0.6, 0.9)
	_stick(target, VOL.disk(0.8, 0.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(1.6, 1.0, 1.6) * s), UP * 0.08), seconds, 0.2, 0.9)


## 사형선고 한 발이 표식에 맞음: 작은 금빛 터짐(기본 탄보다 굵게, 큰 기술보다 작게).
static func mark_hit(parent: Node, foot: Vector3, at: Vector3) -> void:
	VOL.shell(parent, VOL.tube(0.25, 0.7, 1.2), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 3.4, 1.0)), _foot(foot)), 0.4, 0.0, 1.2, Vector3(0.4, 0.2, 0.4), 0.08, 0.35)
	PRO.emitter(parent, "gold_spark", Transform3D(Basis.IDENTITY, at), 0.3, 10, 0.35, Vector2(0.05, 0.1), Vector2(4.0, 7.0), 10.0, 90.0, 0.0, 0.0, 1.0)


## 황금 탄막 한 발: 머리 위 높이에서 직선 끝까지 꿰뚫는 금빛 탄도(가는 밝은 심 + 금빛 몸통), 지나간 자리 불티. 0.3초.
## 최종 검토: 마법진만 보이고 맞는 순간이 안 보였다 → 탄도 굵게, 맞는 적마다 큰 금빛 터짐(pierce_hit).
static func pierce(parent: Node, from: Vector3, dir: Vector3, length: float) -> void:
	var d := _flat(dir)
	var side := d.cross(UP).normalized()
	var b := Basis(side, d, side.cross(d))   # 관의 Y(높이) = 진행 방향
	VOL.shell(parent, VOL.tube(0.3, 0.04, 1.0), "gold", Transform3D(b.scaled_local(Vector3(1.8, length, 1.8)), from), 0.4, 0.0, 3.0, Vector3(1.0, 0.05, 1.0), 0.07, 0.35, 3.0)
	VOL.shell(parent, VOL.tube(0.7, 0.12, 0.9), "gold_body", Transform3D(b.scaled_local(Vector3(2.0, length * 0.95, 2.0)), from), 0.45, 0.0, -2.0, Vector3(1.0, 0.05, 1.0), 0.08, 0.35, 2.0)
	PRO.ground(parent, "scorch", _foot(from) + d * length * 0.5 + UP * 0.03, Basis(side * 2.2, UP, d * length), 1.4, 0.08, 0.4, 0.0,
			Color(0.08, 0.05, 0.02, 0.75), Color("e8a030"), Color("fff0b0"))
	PRO.emitter(parent, "gold_spark", Transform3D(PRO._dir_basis(side, UP), from + d * length * 0.5), Vector3(0.3, 0.1, length * 0.45), 36, 0.45, Vector2(0.08, 0.16), Vector2(1.5, 4.0), 6.0, 60.0, 0.0, 0.03, 1.0)


## 황금 탄이 적에게 맞음(탄막·일제 사격): 위로 좁아지는 금빛 심 + 폭발 불덩이 + 큰 불티 + 짧은 빛. 마법진보다 밝게.
static func pierce_hit(parent: Node, at: Vector3) -> void:
	VOL.shell(parent, VOL.tube(0.35, 0.0, 1.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, 3.2, 1.2)), _foot(at)), 0.32, 0.0, 1.5, Vector3(0.5, 0.1, 0.5), 0.06, 0.35, 2.0)
	PRO.emitter(parent, "gold_spark", Transform3D(Basis.IDENTITY, at), 0.3, 26, 0.45, Vector2(0.1, 0.2), Vector2(6.0, 11.0), 10.0, 85.0, 0.0, 0.0, 1.0)
	PRO.emitter(parent, "burst", Transform3D(Basis.IDENTITY, at), 0.2, 3, 0.35, Vector2(1.6, 2.4), Vector2(0.5, 1.0), 0.0, 60.0, 0.0, 0.0, 1.0)
	PRO.flash(parent, at, Color("ffd060"), 3.5, 4.0, 0.04, 0.25)


## 황금의 심판 폭발탄: 최종 검토 — 위가 벌어진 관(컵)·둥근 테를 빼고, 폭발 불덩이 + 위로 좁아지는 심 + 사방으로 튀는 금빛 불티·파편. 마법진보다 세게.
static func judgment_blast(parent: Node, at: Vector3, radius: float) -> void:
	var foot := _foot(at)
	var r := clampf(radius, 1.5, 4.0)
	VOL.shell(parent, VOL.tube(0.4, 0.0, 1.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(2.4, 7.0, 2.4)), foot), 0.45, 0.0, 1.0, Vector3(0.4, 0.1, 0.4), 0.08, 0.35, 2.4)
	PRO.emitter(parent, "burst", Transform3D(Basis.IDENTITY, foot + UP * 1.0), r * 0.3, 8, 0.55, Vector2(2.4, 3.6), Vector2(1.5, 3.0), 0.0, 70.0, 0.0, 0.0, 1.0)
	PRO.emitter(parent, "gold_spark", Transform3D(Basis.IDENTITY, foot + UP * 0.8), 0.5, 60, 0.6, Vector2(0.1, 0.2), Vector2(8.0, 14.0), 14.0, 85.0, 0.0, 0.0, 1.0)
	PRO.chunks(parent, foot + UP * 0.3, 7, Vector2(0.6, 1.0), Vector2(4.5, 7.0), 0.0, 0.65)
	PRO.ground(parent, "scorch", foot + UP * 0.03, Basis.IDENTITY.scaled(Vector3(r * 2.0, 1.0, r * 2.0)), 1.6, 0.06, 0.45, 0.0,
			Color(0.08, 0.05, 0.02, 0.8), Color("e8a030"), Color("fff0b0"))
	PRO.emitter(parent, "smoke", Transform3D(Basis.IDENTITY, foot + UP * 0.6), r * 0.4, 10, 1.0, Vector2(1.8, 2.8), Vector2(1.5, 3.0), 0.0, 70.0, 0.0, 0.08, 1.0, Vector2(1.5, 3.0))
	PRO.flash(parent, foot + UP * 1.5, Color("ffc04a"), 5.0, r * 3.5, 0.08, 0.4)


## ── 발테르 ──────────────────────────────────────────────────────

## 반격·불멸 참격: 최종 검토 — 두꺼운 고리 도넛 → 방패에서 앞으로 터지는 충격파(가장 가까운 적 쪽).
## 판정(둘레 전체 radius)은 그대로이고, 둘레는 낮은 흙먼지만 퍼져 범위를 알려 준다.
static func sweep(parent: Node, at: Vector3, radius: float, undying: bool) -> void:
	var foot := _foot(at)
	var hot := "gold" if undying else "steel"
	var spark := "gold_spark" if undying else "steel_spark"
	var d := Vector3.RIGHT
	var best := INF
	if parent.is_inside_tree():
		for e in EnemyGrid3D.near(parent.get_tree(), at, radius + 2.0):
			if is_instance_valid(e):
				var dd: float = (e.global_position - at).length_squared()
				if dd < best and dd > 0.01:
					best = dd
					d = _flat(e.global_position - at)
	var shield := foot + d * 0.8 + UP * 1.2
	PRO.flash(parent, shield, Color("ffe08a") if undying else Color("dce8ff"), 4.0, radius + 2.0, 0.05, 0.3)
	PRO._arc_front(parent, "steel", foot + d * 0.4, d, radius * 1.1, 130.0, 0.42, 0.0, 1.0, 0.1)
	PRO._arc_front(parent, "steel", foot + d * 0.4, d, radius * 0.8, 100.0, 0.36, 0.05, 1.6, 0.1)
	# 최종 수정 2: 앞날만으로는 0.2초에 사라져 약했다 → 방패 앞에서 겹겹이 밀려 나가는 두꺼운 충격 초승달 세 장
	var yaw := atan2(d.x, d.z)
	# 8묶음 보강: "전설치고 약하다, 더 크고 0.5초 이상" → 초승달 다섯 장이 0.07초 간격으로 앞으로 밀려 나가며 커진다(약 0.65초).
	var b := Basis(UP, yaw - PI / 2.0 + deg_to_rad(65.0))
	for k in 5:
		var at_k := foot + d * (0.3 + k * maxf(radius, 2.0) * 0.38) + UP * (0.9 + 0.15 * k)
		VOL.shell(parent, VOL.blades(1, 130.0, 0.5, 0.35), hot, Transform3D(b.scaled(Vector3.ONE * (2.2 + 0.75 * k)), at_k - d * (1.0 + 0.4 * k)), 0.34, 0.07 * k, 0.0, Vector3(0.6, 1.0, 0.6), 0.12, 0.4)
		PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(UP.cross(d), d + UP * 0.4), foot + d * (0.6 + k * maxf(radius, 2.0) * 0.38) + UP * 0.3), Vector3(0.8 + 0.3 * k, 0.0, 0.4), 4, 0.7, Vector2(1.4, 2.4), Vector2(2.0, 4.0), 0.0, 35.0, 0.0, 0.07 * k, 1.0)
	PRO.ground(parent, "crack", foot + d * maxf(radius, 2.0) * 0.8 + UP * 0.05, Basis(UP.cross(d) * 2.2, UP, d * maxf(radius, 2.0) * 1.8), 1.2, 0.3, 0.5, 0.0, Color(0.05, 0.05, 0.06, 0.85), Color("8fb4ff") if not undying else Color("ffcf6a"), Color("e6efff"))
	VOL.shell(parent, VOL.tube(0.5, 0.0, 1.0), hot, Transform3D(PRO._dir_basis(UP.cross(d), d).scaled_local(Vector3(1.4, 2.6, 1.4)), shield - d * 0.3), 0.2, 0.0, 0.0, Vector3(0.6, 0.2, 0.6), 0.05, 0.3)   # 방패 앞으로 뻗는 충격 뿔
	PRO.emitter(parent, spark, Transform3D(PRO._dir_basis(UP.cross(d), d + UP * 0.2), shield), 0.4, 44, 0.4, Vector2(0.1, 0.18), Vector2(8.0, 13.0), 8.0, 45.0, 0.0, 0.0, 1.0)
	PRO.emitter(parent, "quake_dust", Transform3D(PRO._dir_basis(UP.cross(d), d + UP * 0.3), foot + d * 1.5 + UP * 0.3), Vector3(1.2, 0.0, 0.6), 8, 0.8, Vector2(1.6, 2.6), Vector2(3.0, 6.0), 0.0, 35.0, 0.0, 0.02, 1.0)
	PRO.emitter(parent, "quake_dust", Transform3D(Basis.IDENTITY, foot + UP * 0.2), [radius * 0.8, radius * 0.5], 10, 0.7, Vector2(1.2, 1.8), Vector2(0.4, 1.0), 0.0, 40.0, 0.0, 0.03, 1.0, Vector2(2.0, 4.0))


## 죽음을 거부하는 자(발동): 몸에서 하늘로 치솟는 황금 기둥과 발밑 황금 고리, 위로 오르는 금빛 불티. 1.2초.
static func undying(parent: Node, foot: Vector3) -> void:
	var f := _foot(foot)
	VOL.shell(parent, VOL.tube(0.35, 0.55, 1.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 8.0, 1.0)), f), 0.9, 0.0, 0.8, Vector3(0.3, 0.2, 0.3), 0.12, 0.5, 2.0)
	VOL.shell(parent, VOL.tube(0.6, 0.3, 1.0), "gold_body", Transform3D(Basis.IDENTITY.scaled(Vector3(1.4, 4.2, 1.4)), f), 1.1, 0.03, -0.6, Vector3(0.4, 0.2, 0.4), 0.15, 0.55, 1.4)
	VOL.shell(parent, VOL.disk(0.7, 0.0), "gold", Transform3D(Basis.IDENTITY.scaled(Vector3(2.6, 1.0, 2.6)), f + UP * 0.06), 1.0, 0.0, 0.3, Vector3(0.2, 1.0, 0.2), 0.2, 0.5)
	PRO.emitter(parent, "gold_spark", Transform3D(Basis.IDENTITY, f + UP * 0.6), 0.9, 30, 1.1, Vector2(0.06, 0.12), Vector2(3.0, 6.0), -1.5, 20.0, 0.4)
	PRO.flash(parent, f + UP * 2.0, Color("ffcf6a"), 3.0, 6.0, 0.25, 0.5)


## 대지 분쇄(앞쪽 부채꼴): 최종 검토 — 땅이 갈라지고 돌이 솟는 강한 한 방. 은빛 충격 앞날이 밀려 나가고,
## 부채꼴을 따라 큰 돌 가시가 줄줄이 솟으며 밑동이 달아오르고(지면 충격과 같은 재료, 크기는 범위에 맞춤), 큰 돌 덩이가 튄다.
static func smash(parent: Node, origin: Vector3, dir: Vector3, reach: float, angle: float) -> void:
	var d := _flat(dir)
	var o := _foot(origin)
	PRO.flash(parent, o + d * 1.5 + UP * 0.8, Color("ffd9a0"), 4.0, reach + 2.0, 0.06, 0.35)
	PRO._arc_front(parent, "steel", o, d, reach, angle, 0.3, 0.0, 1.2)
	PRO.earth_slam(parent, o, d, reach, angle)
	PRO.chunks(parent, o + d * 1.4 + UP * 0.3, 8, Vector2(0.8, 1.2), Vector2(5.0, 8.0), 0.0, 0.7)


## ── 카르딘 ──────────────────────────────────────────────────────

## 흑철참: 검은 초승달 검기(붉게 달군 날끝)가 직선을 따라 날아가며 잔상을 남기고, 땅에 붉은 베인 자국. flight초 동안.
## 최종 검토: 중급보다 작았다 → 붉은 베기 약 2배, 뒤에 오래 남는 검은 잔상, 붉은 파편, 땅에 남는 베인 자국.
static func wave(parent: Node, from: Vector3, dir: Vector3, length: float, width: float, flight: float) -> void:
	var d := _flat(dir)
	var steps := 7
	var w := clampf(width * 3.6, 4.4, 8.0)   # 표시 크기만 2배(판정 폭 width는 그대로)
	var yaw := atan2(d.x, d.z)
	var arc := 130.0
	var b := Basis(UP, yaw - PI / 2.0 + deg_to_rad(arc * 0.5))
	for k in steps + 1:
		var u := float(k) / steps
		var at := from + d * length * u
		var t := flight * u
		VOL.shell(parent, VOL.blades(1, arc, 0.5, 0.0), "iron", Transform3D(b.scaled(Vector3(w, 1.0, w)), at - d * w), 0.5, t, 0.0, Vector3(0.8, 1.0, 0.8), 0.05, 0.25)   # 검은 잔상(오래 남음)
		VOL.shell(parent, VOL.blades(1, arc * 0.95, 0.36, 0.0), "iron_glow", Transform3D(b.scaled(Vector3(w * 1.03, 1.0, w * 1.03)), at - d * w + UP * 0.05), 0.24, t, 0.0, Vector3(0.7, 1.0, 0.7), 0.05, 0.3)
		PRO.emitter(parent, "iron_spark", Transform3D(PRO._dir_basis(UP.cross(d), d + UP * 0.4), at + UP * 0.2), Vector3(w * 0.4, 0.1, 0.3), 8, 0.45, Vector2(0.12, 0.24), Vector2(5.0, 9.0), 14.0, 50.0, 0.0, t, 1.0)
	var foot := _foot(from)
	PRO.ground(parent, "crack", foot + d * length * 0.5 + UP * 0.02, Basis(UP.cross(d) * w * 0.35, UP, d * length), 2.0, flight, 0.6, 0.0,
			Color(0.05, 0.02, 0.02, 0.9), Color("ff3010"), Color("ffb080"))
	PRO.emitter(parent, "smoke", Transform3D(Basis.IDENTITY, foot + d * length * 0.5 + UP * 0.4), Vector3(w * 0.3, 0.1, length * 0.45), 10, 0.8, Vector2(1.2, 2.0), Vector2(0.5, 1.5), 0.0, 40.0, flight, 0.05)


## 검기·참수 한 번에 맞음: 맞은 몸을 비스듬히 가르는 붉은 베기 줄(관 컵 대신) + 큰 붉은 파편.
static func cut_hit(parent: Node, foot: Vector3, at: Vector3, big := false) -> void:
	var s := 1.5 if big else 1.0
	var bs := Basis(UP, randf() * PI) * Basis(Vector3.BACK, deg_to_rad(randf_range(35.0, 55.0)))
	VOL.shell(parent, VOL.wall(0.0), "iron", Transform3D(bs.scaled_local(Vector3(3.6 * s, 0.4 * s, 1.0)), at - bs.y * 0.2 * s), 0.4, 0.0, 0.0, Vector3(0.3, 1.0, 1.0), 0.05, 0.3)
	VOL.shell(parent, VOL.wall(0.0), "iron_glow", Transform3D(bs.scaled_local(Vector3(3.4 * s, 0.18 * s, 1.0)), at - bs.y * 0.09 * s), 0.26, 0.0, 0.0, Vector3(0.3, 1.0, 1.0), 0.05, 0.3)
	PRO.emitter(parent, "iron_spark", Transform3D(Basis.IDENTITY, at), 0.3, int(20 * s), 0.45, Vector2(0.12, 0.24), Vector2(5.0, 10.0), 12.0, 90.0, 0.0, 0.0, 1.0)


## 처형: 표적 위에 거대한 검은 날 두 줄이 X로 내리꽂히고(붉은 날끝), 발밑이 갈라지며 붉은 기둥이 솟는다.
## 최종 검토: 붉은 베기 약 2배, 검은 잔상 오래, 붉은 파편, 땅에 X 베인 자국.
static func execute(parent: Node, foot: Vector3, at: Vector3, kill: bool) -> void:
	var f := _foot(foot)
	for k in 2:
		var yaw := PI * 0.25 + PI * 0.5 * k
		var tilt := Basis(UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)   # 땅에 눕힌 칼날 띠
		VOL.shell(parent, VOL.wall(0.0), "iron", Transform3D(tilt.scaled_local(Vector3(2.8, 13.0, 1.0)), f + UP * 0.6 - tilt.y * 6.5), 0.9, 0.04 * k, 0.0, Vector3(1.0, 0.3, 1.0), 0.06, 0.3)
		VOL.shell(parent, VOL.wall(0.0), "iron_glow", Transform3D(tilt.scaled_local(Vector3(1.5, 13.0, 1.0)), f + UP * 0.65 - tilt.y * 6.5), 0.5, 0.04 * k, 0.0, Vector3(1.0, 0.3, 1.0), 0.06, 0.4)
		var along := Vector3(sin(yaw), 0.0, cos(yaw))
		PRO.ground(parent, "scorch", f + UP * 0.03, Basis(UP.cross(along) * 1.4, UP, along * 11.0), 2.2, 0.1, 0.6, 0.06 + 0.04 * k,
				Color(0.05, 0.02, 0.02, 0.9), Color("ff3010"), Color("ffb080"))
	VOL.shell(parent, VOL.tube(0.4, 0.0, 1.0), "iron_glow", Transform3D(Basis.IDENTITY.scaled(Vector3(2.4, 9.0, 2.4)), f), 0.55, 0.08, 1.0, Vector3(0.4, 0.1, 0.4), 0.1, 0.35, 2.0)
	PRO.ground(parent, "crack", f + UP * 0.02, Basis.IDENTITY.scaled(Vector3(7.0, 1.0, 7.0)), 1.8, 0.06, 0.5, 0.08,
			Color(0.05, 0.03, 0.03, 0.9), Color("ff4020"), Color("ffc090"))
	PRO.emitter(parent, "iron_spark", Transform3D(Basis.IDENTITY, at), 0.5, 50 if kill else 36, 0.55, Vector2(0.14, 0.28), Vector2(7.0, 13.0), 14.0, 90.0, 0.0, 0.08, 1.0)
	PRO.emitter(parent, "smoke", Transform3D(Basis.IDENTITY, f + UP * 0.5), 1.2, 10, 1.0, Vector2(1.8, 2.8), Vector2(0.8, 2.0), 0.0, 60.0, 0.0, 0.12, 1.0, Vector2(1.5, 3.0))
	PRO.flash(parent, f + UP * 1.5, Color("ff5a3a"), 4.5, 8.0, 0.08, 0.4, 0.08)


## 만인의 참수 한 번: 표적을 휘감는 검은 초승달 베기(차례마다 방향이 바뀜) + 붉은 날빛, 마지막 쪽으로 갈수록 조금씩 커진다.
## 최종 검토: 약 2배, 검은 잔상이 조금 더 남고, 땅에 베인 자국, 붉은 파편.
static func behead_hit(parent: Node, foot: Vector3, at: Vector3, n: int) -> void:
	var f := _foot(foot)
	var s := 1.0 + 0.08 * mini(n, 6)
	var b := Basis(UP, n * 2.1) * Basis(Vector3.FORWARD, 0.35 if n % 2 else -0.35)
	VOL.shell(parent, VOL.blades(1, 220.0, 0.5, 0.0), "iron", Transform3D(b.scaled(Vector3(5.0 * s, 1.0, 5.0 * s)), f + UP * 1.8), 0.45, 0.0, 1.8 if n % 2 else -1.8, Vector3(0.6, 1.0, 0.6), 0.06, 0.3)
	VOL.shell(parent, VOL.blades(1, 210.0, 0.34, 0.0), "iron_glow", Transform3D(b.scaled(Vector3(5.1 * s, 1.0, 5.1 * s)), f + UP * 1.85), 0.26, 0.0, 1.8 if n % 2 else -1.8, Vector3(0.6, 1.0, 0.6), 0.06, 0.35)
	var cut := Vector3(cos(n * 2.1), 0.0, -sin(n * 2.1))
	PRO.ground(parent, "scorch", f + UP * 0.03, Basis(cut * 4.0 * s, UP, UP.cross(cut) * 0.6), 1.6, 0.06, 0.4, 0.0,
			Color(0.05, 0.02, 0.02, 0.85), Color("ff3010"), Color("ffb080"))
	cut_hit(parent, foot, at, n >= 5)


## 8묶음: 절대 사수구역(r_zone) — 패시브라 따로 시전은 없고, 무기고 탄이 감속을 걸 때 적 발밑에 금빛 사수구역 표식이 박힌다.
## 금빛 고리 + 발을 내리누르는 금빛 쐐기 셋 + 떨어지는 불티. 같은 적에게는 감속 시간(1.4초) 안에 다시 그리지 않는다.
## 참고: Dota2 Drow Ranger Frost Arrows(맞은 적 발밑 감속 표시, 공식 영상 확인), Ancient Apparition Cold Feet(발밑 원 표식).
static func zone_mark(e: Node3D) -> void:
	if not is_instance_valid(e) or not e.is_inside_tree():
		return
	var now := Time.get_ticks_msec()
	if now < int(e.get_meta(&"zone_mark_until", 0)):
		return
	e.set_meta(&"zone_mark_until", now + 1400)
	var parent := e.get_parent()
	var f := _foot(e.global_position)
	# 검토: 고리 여러 개가 겹쳐 어지럽다 → 바닥 고리 없앰. 맞는 순간: 금빛 불티 폭발 + 번쩍임 + 위에서 꽂히는 쐐기 하나
	var hit := f + UP * 1.3
	PRO.emitter(parent, "gold_spark", Transform3D(Basis.IDENTITY, hit), 0.15, 22, 0.4, Vector2(0.09, 0.16), Vector2(5.0, 9.0), 8.0, 180.0, 0.0, 0.0, 1.0)
	PRO.flash(parent, hit, Color("ffd27a"), 2.6, 4.0, 0.04, 0.25)
	VOL.shell(parent, VOL.tube(0.3, 0.0, 1.0), "gold", Transform3D(Basis(Vector3.RIGHT, PI).scaled(Vector3(0.3, 1.2, 0.3)), f + UP * 1.4), 0.4, 0.0, 0.0, Vector3(1.0, 0.2, 1.0), 0.08, 0.5, 1.0, -0.8)
