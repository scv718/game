extends Node3D

## 세 구역은 각자 착탄까지 남은 시간으로 그린다. 색이 다른 화살촉과 두 갈래 깃은 지붕 위에서도 보인다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Ground := preload("res://scripts/path_snare_3d.gd")
const Y := Vector3.UP
const GOLD := Color(1.12, 0.69, 0.22)
const TIP := Color(1.32, 1.20, 0.83)
const INK := Color(0.12, 0.12, 0.19, 0.93)
const PLUME := Color(0.20, 0.87, 0.93)
const FADE := 0.29
const FALL := 0.29
const SEGMENTS := 48

static var _notes := {}
var _radius: float
var _index: int
var _lift: Vector3
var _crest_depth := Vector3.ZERO
var _crest: MeshInstance3D
var _ring: MeshInstance3D
var _arrows: MeshInstance3D
var _dust: MeshInstance3D


func prepare(at: Vector3, radius: float, index: int) -> void:
	name = "Barrage%d" % (index + 1)
	global_position = at
	_radius = radius
	_index = index
	rebuild()
	var upside := Geo.view(self)
	var camera := get_viewport().get_camera_3d()
	# 직교 카메라에서는 시선 축으로만 띄워도 화면의 위치와 크기는 변하지 않는다.
	# 공중 신호만 지붕 앞에 두고 화살과 지면은 실제 깊이로 가린다.
	if camera != null and camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		_crest_depth = upside.z * 16.0
	_crest = Geo.make(self, _chevrons(index), &"CordonFletching", at + Y * 18.0, upside)


## 깃의 갈래 수가 착탄 순서다. 지상 테두리가 가려져도 다음 묶음의 방향을 미리 읽게 한다.
static func _chevrons(index: int) -> Mesh:
	var g := Geo.new()
	for i in index + 1:
		var tip := Y * (i * 0.56)
		for side in [-1.0, 1.0]:
			var wing := Vector3.RIGHT * float(side) * (1.31 - i * 0.17)
			var outer := tip + wing + Y * 0.78
			g.quad(tip - Y * 0.12, outer, outer + Y * 0.27, tip + Y * 0.39, INK, INK, INK, INK)
			var color := GOLD if i == 0 else PLUME
			g.quad(tip, outer, outer - wing * 0.25 + Y * 0.14, tip + Y * 0.24, TIP, color, color, TIP)
	g.glow(Y * 0.26, Vector3.RIGHT * 1.0, Y * 0.87, Color(GOLD, 0.51))
	return g.bake()


## 이미 열린 쪽의 테두리와 낙하 묶음도 성문 너머로 번지지 않게 자른다.
func _reach(direction: Vector3) -> float:
	var to := global_position + direction * _radius
	if Ground.path_open(self, global_position, to):
		return _radius
	var low := 0.0
	var high := _radius
	for i in 5:
		var mid := (low + high) * 0.5
		if Ground.path_open(self, global_position, global_position + direction * mid):
			low = mid
		else:
			high = mid
	return low


func rebuild() -> void:
	var ring := Geo.new()
	var arrows := Geo.new()
	var dust := Geo.new()
	var side := Geo.view(self).x.slide(Y).normalized()
	if side.is_zero_approx():
		side = Vector3.RIGHT
	_lift = Y * 13.8 - side * 3.25
	var limits := PackedFloat32Array()
	for j in SEGMENTS:
		var angle := TAU * j / SEGMENTS
		limits.append(_reach(Vector3(cos(angle), 0, sin(angle))))
	for j in SEGMENTS + 1:
		var angle := TAU * j / SEGMENTS
		var axis := Vector3(cos(angle), 0, sin(angle))
		var r := limits[j % SEGMENTS]
		var p := axis * r
		var tangent := axis.cross(Y)
		ring.rail(p - axis * 0.36, p, Color(INK, 0.12), TIP, Color(GOLD, 0.68), j % 12 == 0, 0.65)
		if j % 12 == 6 and r > 1.4:
			var tip := p - axis * 1.05
			for sign_x in [-1.0, 1.0]:
				var shoulder: Vector3 = p - axis * 0.32 + tangent * sign_x * 0.53
				ring.shard(shoulder, tip, tangent * 0.14, GOLD, TIP, 0.4)
		if j % 4 == 0 and j < SEGMENTS and r > 1.2:
			var base := axis * r * 0.55
			dust.motion(0.0, 0.92, axis * 0.68 + Y * 0.46, 0.41)
			dust.glow(base, side * 0.85, Y * 0.62, Color(0.96, 0.64, 0.31, 0.53))
			dust.motion(0.0, 0.73, axis * 0.62 + Y * 1.04, 0.43)
			dust.shard(base, base + Y * 1.33 + axis * 0.66, side * 0.13, GOLD, TIP)
	for j in 13:
		var angle := j * 2.39996 + _index * 0.62
		var radial := Vector3(cos(angle), 0, sin(angle))
		var offset := radial * (sqrt(j / 13.0) * _radius * 0.86)
		if j > 0 and not Ground.path_open(self, global_position, global_position + offset):
			continue
		_arrow(arrows, offset, _lift.normalized(), side, 1.34 if j == 0 else 0.87 + 0.07 * (j % 4))
		dust.motion(0.0, 0.63)
		dust.glow(offset, side * 0.89, Y * 0.55, TIP)
	if _ring == null:
		_ring = Geo.make(self, ring.bake(), &"CordonRim", global_position + Y * 0.12, Basis.IDENTITY)
		_arrows = Geo.make(self, arrows.bake(), &"CordonRain", global_position, Basis.IDENTITY)
		_dust = Geo.make(self, dust.bake(), &"CordonContact", global_position + Y * 0.22, Basis.IDENTITY)
	else:
		_ring.mesh = ring.bake()
		_arrows.mesh = arrows.bake()
		_dust.mesh = dust.bake()


static func _arrow(g: Geo, p: Vector3, back: Vector3, side: Vector3, size: float) -> void:
	var up := back * size
	var w := side * size
	var root := p + up * 0.43
	var nock := p + up * 2.75
	g.quad(root - w * 0.095, root + w * 0.095, nock + w * 0.095, nock - w * 0.095,
			INK, GOLD, GOLD, INK)
	for sign_x in [-1.0, 1.0]:
		var edge: Vector3 = w * sign_x
		g.quad(p, p + up * 0.80 + edge * 0.33, root, root, TIP, GOLD, TIP, TIP)
		g.quad(nock - up * 0.97, nock - up * 0.64 + edge * 0.28, nock + edge * 0.32, nock - up * 0.23,
				INK, PLUME, Color(0.78, 1.15, 1.23), INK)
	g.glow(root, w * 0.63, up * 0.91, Color(GOLD, 0.51))
	g.shard(nock + up * 1.47, nock, w * 0.062, Color(PLUME, 0.31), PLUME, 0.77)


func seek(t: float) -> void:
	var ready := smoothstep(-0.45, -0.07, t)
	_crest.visible = t < -FALL + 0.05
	if _crest.visible:
		var pulse := smoothstep(-0.55, -FALL, t)
		_crest.position = _crest_depth + _lift + Y * lerpf(4.7, 1.25, pulse)
		_crest.set_instance_shader_parameter(&"opacity", (0.55 + pulse * 0.45) * (1.0 - smoothstep(-FALL, -FALL + 0.05, t)))
	_ring.visible = t < 0.13
	_ring.set_instance_shader_parameter(&"opacity", (0.55 + 0.45 * ready) * (1.0 - smoothstep(0.0, 0.13, t)))
	_arrows.visible = t > -FALL and t < FADE
	if _arrows.visible:
		var u := clampf(1.0 + t / FALL, 0.0, 1.0)
		_arrows.position = _lift * (1.0 - u * u) + Y * 0.04
		_arrows.set_instance_shader_parameter(&"opacity", smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.045, FADE, t)))
	_dust.visible = t >= 0.0 and t < FADE
	if _dust.visible:
		_dust.set_instance_shader_parameter(&"phase", maxf(0.075, t / FADE))


func impact() -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.play_sfx(_thud(_index), -6.0)


## 나무가 박히는 낮은 소리와 금속성 어택. 2배속에서도 다음 착탄 전에 감쇠한다.
static func _thud(index: int) -> AudioStreamWAV:
	if _notes.has(index):
		return _notes[index]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1430 + index
	var rate := 24000
	var pcm := PackedByteArray()
	pcm.resize(5520)
	for i in pcm.size() >> 1:
		var t := float(i) / rate
		var tone := sin(TAU * ((116.0 + index * 16.0) * t + 1.6 * (1.0 - exp(-87.0 * t))))
		var click := rng.randf_range(-0.82, 0.82) + sin(TAU * (1240.0 + index * 118.0) * t) * 0.57
		var sample := (tone + click * exp(-56.0 * t)) * exp(-38.0 * t) * smoothstep(0.0, 0.001, t)
		pcm.encode_s16(i * 2, roundi(32760.0 * tanh(sample) * (1.0 - smoothstep(0.09, 0.115, t))))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = pcm
	_notes[index] = stream
	return stream
