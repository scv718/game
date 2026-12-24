extends RefCounted

## 룬 효과 그림(첫 버전 14종). 새 룬 10종과 반응은 rune_react_vfx_3d.gd. 밤 전투와 던전 전투창이 함께 쓴다(던전은 무대가 rune_fired를 받아 부른다).
## 색보다 모양과 움직임으로 가른다: 불 = 붙은 불꽃, 들불 = 옮겨 뛰는 불씨 호, 백열 = 하얗게 부푼 폭발, 용암 = 바닥 웅덩이,
## 물 = 떨어지는 물방울, 물보라 = 밀어내는 부채 물결, 서리 = 돋는 얼음, 바람 = 어긋난 두 번째 검광, 칼바람 = 뒤로 뻗는 긴 칼날,
## 진흙 = 발을 덮는 흙덩이, 모래바람 = 머리를 도는 모래 띠, 대지 = 몸을 도는 돌조각, 반석 = 발밑에서 솟은 돌, 안개 = 몸을 감싼 김.
## 남아 있는 상태는 RuneMarks3D(rune_marks_3d.gd)가 상태값을 읽어 그린다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const Fire := preload("res://scripts/vfx/skill_fire.gd")
const Currents := preload("res://scripts/vfx/skill_currents.gd")
const Blade := preload("res://scripts/vfx/skill_blade.gd")
const Marks := preload("res://scripts/rune_marks_3d.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const SAND := [Color("7a5320"), Color("d29a45"), Color("f3cf86"), Color("fff4d0")]
static var _meshes := {}


## 상태가 걸린 전투 유닛에 표시를 붙인다. 던전 유닛(Dictionary)은 무대가 follow로 붙인다.
static func mark(unit: Variant) -> void:
	if unit is Node3D and unit.is_inside_tree() and not unit.has_method("get_elite"):
		follow(unit, unit.get_meta("rune_state", {}), _height(unit))


static func follow(actor: Node3D, state: Dictionary, height: float) -> void:
	var marks := actor.get_node_or_null("RuneMarks") as Marks
	if marks == null:
		marks = Marks.new()
		marks.name = "RuneMarks"
		actor.add_child(marks)
	marks.state = state
	marks.height = height


static func _height(unit: Node3D) -> float:
	var monster: Variant = unit.get("_monster_model")
	return clampf(monster.display_height, 3.0, 14.0) if is_instance_valid(monster) else MercModel3D.HEIGHT * WorldCoords3D.ACTOR_SCALE


## 화면에서는 같은 자리지만 카메라 쪽으로 나와 몸에 가리지 않는 지점.
static func front(unit: Node3D) -> Vector3:
	return unit.global_position + Geo.view(unit).z * _height(unit) * 0.6


## 몸에 붙은 불: 발치에서 몸을 타고 오르는 불꽃과 튀는 불티.
static func flames(unit: Node3D, seconds: float, blue := false) -> void:
	var size := _height(unit) / 6.0
	Fire.flames(unit, front(unit), 1.9 * size, seconds)
	if blue:   # 불 + 불 반응: 같은 불꽃을 파랗게, 조금 크게
		if not _meshes.has("blue"):
			var arrays: Array = Fire._meshes.burn.surface_get_arrays(0)
			var tint: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for i in tint.size():
				tint[i] = Color(tint[i].b * 0.8, tint[i].g, maxf(tint[i].r, 0.9), tint[i].a)
			arrays[Mesh.ARRAY_COLOR] = tint
			_meshes.blue = ArrayMesh.new()
			_meshes.blue.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
			_meshes.blue.surface_set_material(0, Fire._meshes.burn.surface_get_material(0))
		for child in unit.get_children():
			if child is MeshInstance3D and child.mesh == Fire._meshes.burn:
				child.mesh = _meshes.blue
				child.scale *= 1.15
		return
	if not _meshes.has("sparks"):
		var p: Array = Contact.COLORS.fire
		var g := Geo.new()
		for i in 12:
			var at := X * (1.7 * sin(i * 2.4)) + Y * (0.6 + 0.3 * i)
			g.motion(0.06 * i - 0.05, 0.35, Y * 2.2 + X * sin(i * 1.7) * 0.6)
			g.shard(at, at + Y * 0.5, X * 0.13, p[1], p[3])
		_meshes.sparks = g.bake()
	Geo.play(unit, _meshes.sparks, &"RuneSparks", front(unit), Geo.view(unit).scaled(Vector3.ONE * size), seconds, 0.0, 0.85)


## 눈이 가려 빗나갔다.
static func miss(unit: Variant) -> void:
	if unit is Node3D and unit.is_inside_tree():
		_sweep(unit, 2.0, _height(unit) * 0.7)


static func hit(id: String, source: Node3D, hits: Array, skill: bool) -> void:
	var first: Node3D = hits[0]
	if not is_instance_valid(source) or not source.is_inside_tree() or not is_instance_valid(first) or not first.is_inside_tree():
		return
	var parent := first.get_parent()
	var dir := (first.global_position - source.global_position).slide(Y).normalized()
	match id:
		"f":
			flames(first, 1.0)
		"w":
			for foe: Node3D in hits:
				Contact.burst(parent, Contact.impact(foe), "water", 0.9)
		"a":
			Blade.cut(parent, Contact.impact(first), "wind", -0.9, 1.0, 0.13)
			Blade.cut(parent, Contact.impact(first), "wind", 0.55, 0.7, 0.2)
		"ff":
			for foe: Node3D in hits:
				var at := Contact.impact(foe)
				Contact.burst(parent, at, "sun", 2.2)
				Contact.burst(parent, at, "fire", 1.7, 0.08)
				_ring(parent, foe.global_position, 4.2, Contact.COLORS.sun)
		"ww":
			for foe: Node3D in hits:
				Contact.burst(parent, Contact.impact(foe), "ice", 1.5)
		"aa":
			_gale(parent, first.global_position + Y * 1.6, dir, 8.0)
			for foe: Node3D in hits:
				Blade.cut(parent, Contact.impact(foe), "wind", 0.1, 0.75, 0.07)
		"af":
			for foe: Node3D in hits:
				flames(foe, 1.0)
				if foe != first:
					_leap(parent, front(first), front(foe))
		"aw":
			for foe: Node3D in (hits if skill else [first]):
				Currents.fan(parent, foe.global_position - dir * 1.5, dir, 6.5, 80.0, true, 0.34)
				Contact.burst(parent, Contact.impact(foe), "water", 1.1)
		"ew":
			for foe: Node3D in hits:
				Contact.burst(parent, front(foe) + Y * 0.8, "earth", 1.3)
		"ae":
			_sweep(first, 5.5 if skill else 4.0, 1.2)
			for foe: Node3D in hits:
				_sweep(foe, 1.7, _height(foe) * 0.72)
		_:
			Runes3D.Combat.Reactions.Vfx.play(id, source, first.global_position, float(Runes3D.Config.RUNES.get(id, {}).get("radius", 3.0)), hits)


## 용암 웅덩이: 검게 굳은 테두리 안에서 붉은 속이 비치고 기포가 터진다. 3초 뒤 식는다.
static func lava(parent: Node, center: Vector3, radius: float) -> void:
	if not _meshes.has("lava"):
		var g := Geo.new()
		var hot := [Color("ff4a14"), Color("ff9a2a"), Color("ffe08a")]
		for i in 40:
			var a := TAU * i / 40.0
			var b := TAU * (i + 1) / 40.0
			var rim_a := (0.93 + 0.07 * sin(a * 5.0 + 1.0)) * (X * cos(a) + Z * sin(a))
			var rim_b := (0.93 + 0.07 * sin(b * 5.0 + 1.0)) * (X * cos(b) + Z * sin(b))
			g.quad(O, rim_a * 0.55, rim_b * 0.55, O, hot[1], hot[0], hot[0], hot[1])
			g.quad(rim_a * 0.55, rim_a * 0.86, rim_b * 0.86, rim_b * 0.55, hot[0], Color("b3240c"), Color("b3240c"), hot[0])
			g.quad(rim_a * 0.86, rim_a, rim_b, rim_b * 0.86, Color("4a1210"), Color("2a0c0e"), Color("2a0c0e"), Color("4a1210"))
		for i in 7:   # 밝은 금
			var a := i * 2.4
			var from := (X * cos(a) + Z * sin(a)) * 0.12 + Y * 0.01
			var to := (X * cos(a + 0.5) + Z * sin(a + 0.5)) * 0.78 + Y * 0.01
			g.shard(from, to, (to - from).cross(Y).normalized() * 0.055, hot[1], hot[2])
		for i in 14:   # 튀는 기포
			var a := i * 2.4
			var at := (X * cos(a) + Z * sin(a)) * (0.15 + 0.045 * i)
			g.motion(fposmod(i * 0.37, 0.75), 0.2, Y * 0.62, 0.3)
			g.glow(at, X * 0.09, Y * 0.11, hot[2])
			g.shard(at, at + Y * 0.3, X * 0.04, hot[0], hot[2])
		_meshes.lava = g.bake()
	var pool := Geo.play(parent, _meshes.lava, &"RuneLava", Vector3(center.x, center.y + 0.16, center.z), Geo.flat(Geo.view(parent).x).scaled(Vector3.ONE * radius), 3.3, 0.0, 0.86)
	var grown := pool.scale
	pool.scale = grown * Vector3(0.2, 1.0, 0.2)
	pool.create_tween().tween_property(pool, "scale", grown, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# 덩치 큰 적이 웅덩이를 덮어도 보이게, 튀어 오르는 쇳물 방울은 카메라 쪽에 그린다.
	if not _meshes.has("spit"):
		var g := Geo.new()
		for i in 24:
			var side := sin(i * 2.4)
			var at := X * side * 0.9 + Y * (0.1 * cos(i * 1.7) - 0.05)
			g.motion(fposmod(i * 0.29, 0.8), 0.16, Y * (0.95 + 0.4 * cos(i)) + X * side * 0.25, 0.9)
			g.glow(at, X * 0.17, Y * 0.17, Color("ff4a14"))
			g.shard(at - Y * 0.1, at + Y * 0.12, X * 0.09, Color("ff7a1e"), Color("fff0b0"), 0.5)
		_meshes.spit = g.bake()
	var cb := Geo.view(parent)
	Geo.play(parent, _meshes.spit, &"RuneLavaSpit", center + cb.z * 5.0, cb.scaled(Vector3.ONE * radius), 3.1, 0.0, 0.9)


## 바닥에 퍼지는 고리.
static func _ring(parent: Node, at: Vector3, radius: float, p: Array) -> void:
	if not _meshes.has("ring"):
		var g := Geo.new()
		g.arc(0.92, 0.2, 0.0, TAU, p[1], p[3], 0.0, -1.0, 0.04, false)
		_meshes.ring = g.bake()
	var ring := Geo.play(parent, _meshes.ring, &"RuneRing", at + Y * 0.2, Basis.IDENTITY.scaled(Vector3(0.3, 1.0, 0.3)), 0.42, 0.04, 0.35)
	ring.create_tween().tween_property(ring, "scale", Vector3(radius, 1.0, radius), 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## 뒤로 길게 뻗는 바람 칼날.
static func _gale(parent: Node, from: Vector3, dir: Vector3, reach: float) -> void:
	if not _meshes.has("gale"):
		var p: Array = Contact.COLORS.wind
		var g := Geo.new()
		for i in 3:
			var side := Z * (i - 1) * 0.055
			g.motion(-0.04 + 0.05 * i, 0.8, X * 0.5)
			g.shard(side - X * 0.1, side + X * (0.62 - 0.12 * absi(i - 1)), Z * (0.05 if i == 1 else 0.022) + Y * 0.03, p[1], p[3], 0.72)
		for i in 9:
			g.motion(0.05 * i, 0.55, X * 0.35 + Y * 0.03)
			g.shard(X * 0.09 * i + Z * 0.09 * sin(i * 2.4), X * (0.09 * i + 0.12) + Z * 0.09 * sin(i * 2.4), Y * 0.012, p[1], p[2])
		_meshes.gale = g.bake()
	Geo.play(parent, _meshes.gale, &"RuneGale", from, Geo.flat(dir).scaled(Vector3.ONE * reach), 0.36, 0.0, 0.8)


## 곁의 적에게 포물선으로 옮겨 뛰는 불씨.
static func _leap(parent: Node, from: Vector3, to: Vector3) -> void:
	if not _meshes.has("leap"):
		var p: Array = Contact.COLORS.fire
		var g := Geo.new()
		for i in 15:
			var t := i / 14.0
			var at := X * t + Y * (0.2 + 0.5 * sin(PI * t))
			g.motion(0.55 * t - 0.03, 0.42, Y * 0.06)
			g.glow(at, X * 0.09, Y * 0.1, Color(p[1], 0.8))
			g.shard(at - X * 0.05, at + X * 0.06 + Y * 0.05, Y * 0.045, p[1], p[3])
		_meshes.leap = g.bake()
	var gap := to - from
	Geo.play(parent, _meshes.leap, &"RuneLeap", from + Y * 0.8, Geo.flat(gap).scaled(Vector3.ONE * maxf(1.0, gap.length())), 0.42, 0.0, 0.9)


## 휩쓰는 모래.
static func _sweep(unit: Node3D, radius: float, height: float) -> void:
	if not _meshes.has("sweep"):
		var g := Geo.new()
		for i in 4:
			var a := i * TAU / 4.0
			g.arc(1.0 - 0.13 * i, 0.16, a, 2.5, Color(SAND[1], 0.75), SAND[3], 0.1, -1.0, 0.05 * i)
		for i in 26:
			var a := 2.4 * i
			var d := X * cos(a) + Z * sin(a)
			g.motion(0.016 * i, 0.55, d.cross(Y) * 0.55 + Y * 0.16, 0.12)
			g.shard(d * (0.45 + 0.02 * i), d * (0.45 + 0.02 * i) + d.cross(Y) * 0.13, Y * 0.03, SAND[1], SAND[2])
		_meshes.sweep = g.bake()
	var storm := Geo.play(unit.get_parent(), _meshes.sweep, &"RuneSand", unit.global_position + Y * height, Basis.IDENTITY.scaled(Vector3(radius, 3.0, radius)), 0.7, 0.0, 0.5)
	storm.create_tween().tween_property(storm, "rotation:y", -TAU * 0.8, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
