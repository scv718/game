extends RefCounted

## 짧은 황동 촉과 시위를 잡아 두는 두 갈래 걸쇠. 큰 섬광과 긴 궤적은 저격에 남겨 둔다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const O := Vector3.ZERO
const INK := Color("39253a")
const BRASS := Color("e49838")
const RIM := Color("ffd376")
const TIP := Color(1.24, 1.12, 0.81)
static var _meshes := {}
static var _twang: AudioStreamWAV


static func _mesh(kind: StringName) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var g := Geo.new()
	match kind:
		&"bolt":
			g.shard(-X * 4.1, -X * 0.17, Y * 0.14, Color(BRASS, 0.08), RIM, 0.81)
			g.shard(-X * 2.66, O, Y * 0.12, INK, TIP)
			g.shard(-X * 1.27, O, Y * 0.36, INK, BRASS, 0.34)
			g.shard(-X * 1.08, O, Y * 0.27, BRASS, TIP, 0.28)
			g.glow(-X * 0.31, X * 0.8, Y * 0.58, Color(RIM, 0.5))
			for side in [-1, 1]:
				g.shard(Vector3(-2.82, 0.28 * side, 0), -X * 1.91, Y * 0.11, BRASS, RIM)
		&"clasp":
			# 두 이빨을 좁은 시위 양옆에 얹는다. 끝점은 발사 가능 시점부터 서로 오므린다.
			g.glow(O, X * 1.1, Y * 1.85, Color(BRASS, 0.26))
			for side in [-1, 1]:
				var p: Vector3 = Y * side
				var top := p * 1.15
				var rail := X * 0.52
				# 낮에는 풀밭, 밤에는 횃불에 겹치므로 검은 윤곽과 밝은 가로 핀을 따로 둔다.
				g.quad(top - rail, top + rail, X * 0.13, -X * 0.13, INK, INK, INK, INK)
				g.quad(p * 0.94 - X * 0.35, p * 0.94 + X * 0.35, p * 0.08 + X * 0.052, p * 0.08 - X * 0.052, BRASS, RIM, TIP, RIM)
				g.quad(p * 1.19 - rail, p * 1.19 + rail, p * 1.03 + rail, p * 1.03 - rail, RIM, BRASS, RIM, TIP)
				g.shard(p * 0.77, p * 0.15, X * 0.135, RIM, TIP, 0.25)
			g.shard(-X * 0.8, X * 0.8, Y * 0.17, INK, TIP)
		&"splinter":
			for side in [-1, 1]:
				g.motion(0.0, 0.94, -X * 0.47 + Y * side * 0.85, 0.25)
				g.shard(O, Vector3(-0.44, 0.48 * side, 0.0), X * 0.12, BRASS, TIP)
			g.motion(0.06, 0.71, -X * 0.48)
			g.shard(-X * 1.18, O, Y * 0.16, INK, RIM)
	_meshes[kind] = g.bake()
	return _meshes[kind]


static func bolt(parent: Node3D) -> void:
	Geo.make(parent, _mesh(&"bolt"), &"BrassHead", parent.global_position, parent.global_basis)


static func splinter(parent: Node, point: Vector3, axes: Basis) -> void:
	Geo.play(parent, _mesh(&"splinter"), &"BrassSplinter", point, axes, 0.19).top_level = true


static func clasp(parent: Node3D) -> void:
	Geo.make(parent, _mesh(&"clasp"), &"BowClasp", parent.global_position, parent.global_basis)


static func socket(foe: EnemyActor3D) -> Node3D:
	var rig := foe._monster_model
	if rig != null and rig._skeleton != null:
		for path in [^"BowSocket_L", ^"JavelinSocket_L", ^"FlameSocket_R"]:
			var mount := rig._skeleton.get_node_or_null(path) as Node3D
			if mount != null:
				return mount
	return null


static func follow(mark: Node3D, foe: EnemyActor3D, mount: Node3D, tension: float) -> void:
	var camera := Geo.view(foe)
	var grip := foe.global_position + camera.y * 3.0
	if is_instance_valid(mount):
		grip = mount.global_position
	var offset := (grip - foe.global_position).dot(camera.x)
	var side := clampf(offset / 0.38, -1.0, 1.0)
	# 투창과 활은 손의 바깥쪽, 이미 뻗어 있는 불꽃은 손 바로 옆에 둔다.
	var out := clampf(2.05 - absf(offset), 0.46, 1.55)
	var point := grip + camera.x * side * out + camera.y * 1.09 + camera.z * 3.2
	var axes := camera.rotated(camera.z, -side * 0.17)
	axes.y *= 1.0 - 0.55 * smoothstep(0.0, 1.0, tension)
	axes.x *= 1.0 + 0.26 * sin(PI * tension)
	mark.global_transform = Transform3D(axes, point)


## 실제 사격이 보류되는 순간 한 번만 재생한다. 소리는 걸쇠와 함께 정지·제거된다.
static func tighten(mark: Node) -> AudioStreamPlayer:
	if _twang == null:
		_twang = AudioStreamWAV.new()
		_twang.format = AudioStreamWAV.FORMAT_16_BITS
		_twang.mix_rate = 24000
		var data := PackedByteArray()
		data.resize(2 * roundi(0.42 * _twang.mix_rate))
		for i in data.size() >> 1:
			var t := float(i) / _twang.mix_rate
			var wire := sin(TAU * (630.0 + 185.0 * t) * t) * exp(-10.0 * t)
			var click := sin(TAU * 1887.0 * t) + 0.62 * sin(TAU * 2642.0 * t)
			var env := smoothstep(0.0, 0.001, t) * (1.0 - smoothstep(0.29, 0.42, t))
			data.encode_s16(i * 2, roundi(28500.0 * env * tanh(click * exp(-66.0 * t) + wire * 0.69)))
		_twang.data = data
	var player := AudioStreamPlayer.new()
	player.bus = &"SFX"
	player.stream = _twang
	player.volume_db = -9.0
	player.pitch_scale = maxf(Engine.time_scale, 0.01)
	mark.add_child(player)
	player.play()
	return player
