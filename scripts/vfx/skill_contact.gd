extends RefCounted

## 투사체・검기・피격이 함께 쓰는 색과 부착점. 공격 판정용 월드 좌표는 건드리지 않는다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
# 외곽, 포화색, 안쪽 광원, 가장 밝은 날
const COLORS := {
	"fire": [Color("a22422"), Color("ff5623"), Color("ffb726"), Color("fff6c5")],
	"lightning": [Color("5124a6"), Color("9750fc"), Color("dd9aff"), Color("fffaff")],
	"water": [Color("1552b3"), Color("148de9"), Color("4ee6ff"), Color("edffff")],
	"ice": [Color("3f60c5"), Color("669aff"), Color("a4ecff"), Color("ffffff")],
	"earth": [Color("633838"), Color("b96b37"), Color("ffba54"), Color("fff4c8")],
	"wind": [Color("1c7073"), Color("3bc2a4"), Color("a0f6c1"), Color("f6ffed")],
	"steel": [Color("374779"), Color("6097ce"), Color("92e3ff"), Color("fffef1")],
	"rose": [Color("8d2752"), Color("e74a75"), Color("ffb18c"), Color("fff5e7")],
	"sun": [Color("904028"), Color("ec8237"), Color("ffcd5a"), Color("fff9d8")],
	"iron": [Color("301729"), Color("aa193d"), Color("ff4d44"), Color("fff2c7")],
	"silver": [Color("46405e"), Color("888cd6"), Color("c5e7ff"), Color("fffdf6")],
	"heal": [Color("2b8471"), Color("50d18a"), Color("c0ff88"), Color("f8ffdf")],
}
static var _bursts := {}


static func body(actor: Node3D, height := 3.0) -> Vector3:
	var cb := Geo.view(actor)
	# 빌보드의 중앙은 월드 Y가 아닌 카메라의 위쪽이다. 큰 적은 시트 높이도 함께 반영한다.
	var sprite := actor.get("_sprite") as AnimatedSprite3D
	if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation(sprite.animation):
		var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		if texture:
			height *= clampf(texture.get_height() * sprite.pixel_size / 8.0, 0.85, 1.75)
	return actor.global_position + cb.y * height + cb.z * 0.22


## 서문처럼 앞줄이 겹칠 때 갑옷 뒤에 묻히는 순간 섬광만 꺼낸다.
## 정사영의 시선축만 따라 움직여 화면 좌표는 고정한다. 투사체와 바닥 판정은 body를 그대로 쓴다.
static func impact(target: Node3D, height := 3.0, clearance := 0.0) -> Vector3:
	var point := body(target, height)
	var viewport := target.get_viewport()
	var camera := viewport.get_camera_3d()
	if not camera or camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		return point
	var cb := camera.global_basis.orthonormalized()
	var lift := clearance
	for unit in target.get_tree().get_nodes_in_group(&"mercenaries_3d"):
		if not unit is Node3D or unit.get_viewport() != viewport:
			continue
		var delta := point - (unit as Node3D).global_position
		if delta.length_squared() > 100.0:
			continue
		# 현재 용병의 키 8.6, 반폭 2.2, 기울어진 머리와 상체까지의 깊이.
		var local := cb.transposed() * delta
		if absf(local.x) > 2.2 or local.y < 0.4 or local.y > 8.5 or local.z < -4.5:
			continue
		var model := unit.get("_model3d") as Node3D
		if model and model.is_visible_in_tree():
			lift = maxf(lift, 2.05 + 0.11 * local.y - local.z)
	return point + cb.z * minf(lift, 4.65)


static func tip(model: Node3D) -> Vector3:
	if model.has_method("tip_position"):
		return model.call("tip_position")
	var hand: Node3D = model.get("weapon_hand")
	if hand == null or hand.get_child_count() == 0:
		return model.global_position + model.global_basis.y.normalized() * 3.6
	# Tripo 무기는 장축 길이 1, 중심 0으로 정규화되어 손잡이 오프셋을 가진다.
	var axis: Vector3 = hand.get_meta("axis_up", Y)
	var weapon := hand.get_child(0) as Node3D
	return hand.global_transform * (weapon.position + axis * 0.5)


static func source(caster: Node3D, fallback: Vector3, direction: Vector3) -> Vector3:
	if not is_instance_valid(caster) or not caster.is_inside_tree():
		return fallback
	var model := caster.get("_model3d") as Node3D
	if model and model.is_visible_in_tree():
		var hand := model.get("weapon_hand") as Node3D
		if hand and hand.visible:
			var point := tip(model)
			if point.is_finite() and point.distance_to(caster.global_position) < 18.0:
				# 대기→공격 전환 첫 프레임에는 검끝·쇠뇌가 발 아래일 수 있다. 이때만 손잡이에 빛을 모은다.
				if not model.released_now() and (point - caster.global_position).dot(Geo.view(caster).y) < 1.4:
					return hand.global_position + direction * 0.24
				return point
	return body(caster, 3.45) + direction * 1.3


static func steel_for(caster: Node3D) -> String:
	if not is_instance_valid(caster):
		return "steel"
	match str(caster.get("_vfx_look")):
		"kardin_blade": return "iron"
		"immortal_knight", "shield_bulwark": return "silver"
		"rose_sash_duelist": return "rose"
		"m1_bastard", "m2_veteran", "crimson_berserker": return "sun"
	return "steel"


## 동시에 터져도 전투 난수 흐름을 소비하지 않는다. 각 파편의 시작, 비행 및 낙하는 정점 데이터다.
static func burst(parent: Node, pos: Vector3, kind: String, size := 1.0, delay := 0.0, angle := 0.0) -> MeshInstance3D:
	if not COLORS.has(kind):
		kind = "steel"
	if not _bursts.has(kind):
		_bursts[kind] = _burst_mesh(kind)
	var axes := Geo.view(parent) * Basis(Z, angle)
	return Geo.play(parent, _bursts[kind], &"SkillImpact", pos, axes.scaled(Vector3.ONE * size),
			0.34 + minf(size * 0.09, 0.2), delay, 0.92)


static func _burst_mesh(kind: String) -> ArrayMesh:
	var p: Array = COLORS[kind]
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 197 + kind.hash()
	var mineral := kind in ["earth", "ice"]
	var fire := kind == "fire"
	var water := kind == "water"
	g.motion(-0.03, 0.68)
	g.glow(O, X * 2.8, Y * 2.6, Color(p[1], 0.55))
	g.motion(-0.03, 0.45)
	g.glow(O, X * 1.25, Y, Color(p[2], 0.92))
	# 날의 방향을 읽을 수 있는 짧은 십자 섬광.
	for i in 4:
		var a := PI * (0.08 + i * 0.5)
		var dir := X * cos(a) + Y * sin(a)
		var side := dir.cross(Z)
		var extent := 1.9 if i % 2 == 0 else 1.25
		g.motion(-0.04, 0.36 + 0.07 * (i % 2), dir * 0.23)
		g.shard(dir * extent, -dir * 0.34, side * 0.19, p[2], p[3], 0.76)
	for i in 17:
		var a := TAU * (i + rng.randf_range(-0.42, 0.42)) / 17
		var dir := X * cos(a) + Y * sin(a)
		var side := dir.cross(Z)
		var distance := rng.randf_range(1.25, 3.65)
		var speed := dir * distance + Z * rng.randf_range(-0.12, 0.35)
		var fall := 0.64
		if mineral or water:
			speed.y = absf(speed.y) * 0.85 + 0.65
			fall = 2.6 if water else 3.25
		elif fire:
			speed.y = speed.y * 0.72 + 1.4
			fall = -0.35
		var width := rng.randf_range(0.05, 0.12)
		var length := rng.randf_range(0.28, 1.05)
		var tint: Color = p[1] if i % 3 == 0 else p[2]
		g.motion(rng.randf_range(-0.04, 0.09), rng.randf_range(0.5, 0.91), speed, fall)
		var origin := dir * 0.26
		if mineral:
			g.shard(origin, origin + dir * length, side * width * 1.85, p[0], tint)
		elif water and i % 2 == 0:
			g.glow(origin, X * width * 2.25, Y * width * 2.5, p[3])
		else:
			g.shard(origin, origin + dir * length, side * width, tint, p[3])
		if i % 3 == 1:
			g.glow(origin + dir * length, X * 0.36, Y * 0.36, Color(p[2], 0.54))
	return g.bake()
