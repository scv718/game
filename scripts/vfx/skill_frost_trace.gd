extends Node3D
const KITS := preload("res://scripts/vfx/skill_pro_kits.gd")   # 8묶음 새 그림(PRO.legacy면 안 씀)

## 지팡이의 작은 얼음촉, 접점의 얇은 비늘, 지면 결정과 두세 걸음의 서리 발자국.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const SHEET := preload("res://shaders/skill_frost_trace.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const DEEP := Color("1d518c")
const BLUE := Color("539bed")
const CYAN := Color("70e6ff")
const TIP := Color(1.07, 1.14, 1.15)
static var _meshes := {}
static var _material: ShaderMaterial
static var _chime: AudioStreamWAV
var _sheet: MeshInstance3D
var _rim: MeshInstance3D
var _radius: float
var _sound: AudioStreamPlayer


static func _mesh(kind: StringName) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var g := Geo.new()
	match kind:
		&"bolt":
			g.glow(-0.38 * X, 1.55 * X, 0.95 * Y, Color(BLUE, 0.62))
			g.shard(-2.9 * X, O, 0.20 * Y, Color(CYAN, 0.32), CYAN, 0.78)
			g.shard(-1.36 * X, O, 0.39 * Y, DEEP, BLUE, 0.55)
			g.shard(-1.21 * X, O, 0.27 * Y, CYAN, TIP, 0.66)
			for side in [-1, 1]:
				g.shard(-1.99 * X + Y * 0.45 * side, -0.53 * X, Y * 0.07, BLUE, TIP, 0.32)
		&"rime":
			# 국소 반경 1 안에 사면 결정 아홉 개. 밑동이 경계보다 조금 안쪽에 있다.
			for i in 9:
				var a := (TAU / 9.0) * i + sin(i * 4.2) * 0.12
				var radial := X.rotated(Y, a)
				var side := radial.cross(Y)
				var base := radial * 0.824
				var top := base + radial * 0.096 + Y * (0.29 + 0.12 * sin(i * 2.9))
				var l := base - 0.085 * side
				var r := base + 0.085 * side
				var edge := base + radial * 0.095 + Y * 0.034
				var back := base - radial * 0.1 + Y * 0.05
				g.quad(l, edge, top, top, DEEP, CYAN, TIP, TIP)
				g.quad(edge, r, top, top, BLUE, DEEP, CYAN, CYAN)
				g.quad(r, back, top, top, BLUE, CYAN, TIP, TIP)
				g.quad(back, l, top, top, DEEP, BLUE, TIP, TIP)
		&"chip":
			for i in 7:
				var a := TAU * i / 7.0 + 0.34
				var axis := X * cos(a) + Y * sin(a)
				var side := Vector3(-axis.y, axis.x, 0.0)
				g.motion(0.025 * (i % 3), 0.75 + 0.08 * (i % 3), axis * (0.94 + 0.17 * (i % 4)) + Y * 0.41, 1.02)
				g.shard(-axis * 0.04, axis * (0.52 + 0.092 * (i % 3)), side * 0.093, CYAN, TIP)
			g.motion(0.0, 0.32)
			g.glow(O, X * 1.2, Y * 1.2, Color(CYAN, 0.72))
		&"boot":
			# 푸른 바닥에서도 굽과 앞볼을 구별할 수 있도록 진한 테와 얇은 빙편을 함께 굽는다.
			g.glow(O, X * 1.12, Z * 0.72, Color(CYAN, 0.51))
			g.quad(-0.06 * X - Z * 0.25, -0.06 * X + Z * 0.25, X * 0.37 + Z * 0.30, X * 0.37 - Z * 0.30, DEEP, DEEP, BLUE, BLUE)
			g.quad(-0.01 * X - Z * 0.19, -X * 0.01 + Z * 0.19, X * 0.30 + Z * 0.22, X * 0.30 - Z * 0.22, CYAN, BLUE, TIP, TIP)
			g.quad(X * 0.30 - Z * 0.22, X * 0.30 + Z * 0.22, X * 0.46 + Z * 0.11, X * 0.46 - Z * 0.11, TIP, CYAN, TIP, TIP)
			g.quad(-X * 0.45 - Z * 0.20, -X * 0.45 + Z * 0.20, -X * 0.15 + Z * 0.23, -X * 0.15 - Z * 0.23, DEEP, BLUE, DEEP, DEEP)
			g.quad(-X * 0.39 - Z * 0.15, -X * 0.39 + Z * 0.15, -X * 0.19 + Z * 0.17, -X * 0.19 - Z * 0.17, BLUE, CYAN, TIP, CYAN)
			for side in [-1, 1]:
				var kick: Vector3 = -X * 0.50 + Z * 0.35 * side
				g.motion(0.015, 0.64, kick + Y * 0.59, 0.76)
				g.shard(-0.12 * X, kick * 0.87 + Y * 0.26, Z * 0.12, CYAN, TIP)
				g.motion(0.03, 0.75, kick * 0.7 + Y * 1.05, 1.12)
				g.shard(O, kick * 0.14 + Y * 0.37, X * 0.11, BLUE, TIP)
	_meshes[kind] = g.bake()
	return _meshes[kind]


static func shoot(bolt: Node3D) -> void:
	Geo.make(bolt, _mesh(&"bolt"), &"FrostTip", bolt.global_position, bolt.global_basis)
	if not ElementSkills3D.PRO.legacy and bolt.get_parent() != null and bolt.get_parent().get_parent() != null:
		KITS.frost_bolt(bolt.get_parent().get_parent(), bolt, float(bolt.get("travel")))


static func block(caster: Node, at: Vector3) -> void:
	Geo.play(caster, _mesh(&"chip"), &"FrostDust", at, Geo.view(caster).scaled(Vector3.ONE * 0.43), 0.17)


func plant(radius: float, impact: Vector3) -> void:
	_radius = radius
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHEET
		_material.render_priority = 8
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	plane.material = _material
	var at := global_position + Y * 0.068
	_sheet = Geo.make(self, plane, &"FrozenGround", at, Basis.IDENTITY)
	_rim = Geo.make(self, _mesh(&"rime"), &"EdgeCrystals", at, Basis.IDENTITY)
	Geo.play(self, _mesh(&"chip"), &"FrostChips", impact, Geo.view(self), 0.26)
	if not ElementSkills3D.PRO.legacy:
		var world: Node = self
		for k in 3:
			if world.get_parent() != null:
				world = world.get_parent()   # 결정은 땅판(서리 자국 노드)이 아니라 전장에 붙인다
		KITS.frost_plant(world, global_position, radius)
	_sound = AudioStreamPlayer.new()
	_sound.bus = &"SFX"
	_sound.stream = chime()
	_sound.volume_db = -10.0
	add_child(_sound)
	update_trace(0.0, 0.0)
	_sound.play()


func update_trace(age: float, thaw: float) -> void:
	_sheet.set_instance_shader_parameter(&"frozen_age", age)
	_sheet.set_instance_shader_parameter(&"thaw_progress", thaw)
	var lift := lerpf(0.2, 1.0, smoothstep(0.0, 0.15, age)) * (1.0 - thaw)
	_rim.scale = Vector3(_radius, _radius * maxf(lift, 0.005), _radius)
	_rim.set_instance_shader_parameter(&"opacity", 1.0 - thaw)
	_sound.pitch_scale = maxf(0.01, Engine.time_scale)


func step(foe: EnemyActor3D, previous: Vector3, index: int) -> void:
	var motion := (foe.global_position - previous).slide(Y)
	if motion.is_zero_approx():
		motion = foe.velocity.slide(Y)
	var axes := Geo.flat(motion)
	var side := 1.0 if index % 2 == 0 else -1.0
	var p := foe.global_position + Y * 0.128 + axes.z * side * 0.43 - axes.x * 0.44
	Geo.play(self, _mesh(&"boot"), &"IceFootprint", p, axes, 0.51, 0.0, 0.55)


## 짧게 부서지는 얼음 소리와 맑게 남는 한 음. 패턴은 전투 난수와 분리한다.
static func chime() -> AudioStreamWAV:
	if _chime == null:
		_chime = AudioStreamWAV.new()
		_chime.format = AudioStreamWAV.FORMAT_16_BITS
		_chime.mix_rate = 24000
		var pcm := PackedByteArray()
		pcm.resize(2 * roundi(0.29 * _chime.mix_rate))
		for i in pcm.size() >> 1:
			var t := float(i) / _chime.mix_rate
			var tone := sin(TAU * t * (1460.0 - 98.0 * t)) * exp(-17.0 * t)
			var chip := sin(TAU * t * 3124.0) * exp(-44.0 * t) + sin(TAU * t * 4731.0) * exp(-68.0 * t)
			var echo := maxf(0.0, t - 0.038)
			var second := sin(TAU * 2073.0 * echo) * exp(-31.0 * echo)
			var amp := smoothstep(0.0, 0.0011, t) * (1.0 - smoothstep(0.19, 0.29, t))
			pcm.encode_s16(i * 2, roundi(29200.0 * amp * tanh(0.65 * tone + 0.57 * chip + 0.5 * second)))
		_chime.data = pcm
	return _chime
