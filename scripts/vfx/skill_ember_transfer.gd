extends RefCounted

## 무기에서 출발하는 가는 불씨와 두 적 사이의 짧은 호. 모든 동작은 전술 시간을 따른다.
const FX := preload("res://scripts/vfx/skill_playback.gd")
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const HEIGHT := 3.65
const KITS := preload("res://scripts/vfx/skill_pro_kits.gd")   # 8묶음 새 그림(PRO.legacy면 안 씀)
static var _bridge: ArrayMesh
static var _spark: ArrayMesh
static var _landing: ArrayMesh
static var _embers: ArrayMesh
var _seed: MeshInstance3D


static func launch(parent: Node, caster: Node3D, origin: Vector3, source: Node3D, seconds: float, on_hit: Callable) -> void:
	# 자동 공격이 고른 적과 화상이 남은 적이 다를 수 있다. 발사 자세만 돌리고 AI의 목표는 보존한다.
	if is_instance_valid(caster) and caster.has_method("_face_towards"):
		caster._face_towards(source.global_position, 1.0)
	var dir := (source.global_position - origin).normalized()
	var from := FX.Contact.source(caster, origin + Y * 1.2, dir)
	var flight := new()
	flight._seed = FX.Projectile.fly(parent, from, FX.Contact.body(source, HEIGHT), seconds, "ember", 1.0,
			source, 0.12, HEIGHT, caster, func(t: float): flight._finish(t, on_hit))
	flight._seed.name = "EmberSeed"
	if not ElementSkills3D.PRO.legacy:
		KITS.ember_hop(parent, flight._seed, seconds)


func _finish(t: float, on_hit: Callable) -> void:
	# 부동소수점 끝값과 Tween 종료 틱이 다를 때도 탄두 하나당 한 번만 처리한다.
	if t < 1.0 or not is_instance_valid(_seed) or _seed.is_queued_for_deletion():
		return
	_seed.hide()
	_seed.queue_free()
	_seed = null
	on_hit.call()


static func touch(parent: Node, source: Node3D) -> Vector3:
	var at := FX.Contact.impact(source, HEIGHT, 1.8)
	if not ElementSkills3D.PRO.legacy:
		KITS.ember_touch(parent, source.global_position, FX.Contact.impact(source))
		return at
	FX.Contact.burst(parent, at, "fire", 0.43)
	return at


## X축은 두 적 사이, Y축은 화면에서 경로에 수직인 쪽이다.
## 호의 앞부분부터 차례로 드러내고 작은 불덩이가 그 앞을 지난다.
static func _build() -> void:
	if _bridge != null:
		return
	var g := Geo.new()
	for layer in 2:
		for i in 33:
			var t := float(i) / 32.0
			var p := X * t + Y * (4.0 * t * (1.0 - t))
			var tangent := Vector3(1, 4.0 - 8.0 * t, 0).normalized()
			var w := Vector3(-tangent.y, tangent.x, 0.0) * (0.154 if layer == 0 else 0.057)
			var rim := Color("ea352300") if layer == 0 else Color("ff85272a")
			var inner := Color("ef451ebd") if layer == 0 else Color("ffd06d")
			g.motion(0.64 * t - 0.012, 0.51)
			g.rail(p - w, p + w, rim, inner, rim, i == 0)
	for i in 7:
		var t := 0.09 + 0.13 * i
		var p := X * t + Y * (4.0 * t * (1.0 - t))
		g.motion(t * 0.64, 0.32, Y * (0.17 + 0.09 * (i % 3)), 0.09)
		g.shard(p, p + Y * 0.12, X * 0.036, Color("fa4419"), Color("ffe589"))
	_bridge = g.bake()
	g = Geo.new()
	g.glow(Vector3.ZERO, X * 1.4, Y * 1.4, Color("ff5222bf"))
	g.shard(-X * 0.96, X * 0.46, Y * 0.48, Color("fc5621"), Color("ffd06a"), 0.68)
	g.shard(-X * 0.6, X * 0.34, Y * 0.26, Color("ffb13b"), Color("fffad6"), 0.68)
	_spark = g.bake()


static func transfer(parent: Node, from: Vector3, receiver: Node3D, seconds: float, on_arrival: Callable) -> void:
	_build()
	var bridge := Geo.make(parent, _bridge, &"EmberBridge", from, Basis.IDENTITY)
	var spark := Geo.make(bridge, _spark, &"EmberSpark", from, Geo.view(parent))
	spark.top_level = true
	var cb := Geo.view(parent)
	var target: WeakRef = weakref(receiver)
	var side := 1.0 if (FX.Contact.body(receiver, HEIGHT) - from).dot(cb.x) >= 0.0 else -1.0
	var step := _hop.bind(bridge, spark, from, target, cb, side)
	step.call(0.0)
	if not ElementSkills3D.PRO.legacy:
		KITS.ember_hop(parent, spark, seconds)
	var tw := bridge.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_method(step, 0.0, 1.0, seconds)
	tw.tween_callback(spark.hide)
	tw.tween_callback(on_arrival)
	tw.tween_method(_fade.bind(bridge), 0.64, 1.0, seconds * 0.55)
	tw.tween_callback(bridge.queue_free)


static func _hop(t: float, bridge: MeshInstance3D, spark: MeshInstance3D, from: Vector3, target: WeakRef, cb: Basis, side: float) -> void:
	var enemy: Node3D = target.get_ref()
	if not is_instance_valid(enemy) or not enemy.is_inside_tree() or enemy.is_queued_for_deletion() or enemy.get("alive") == false:
		bridge.hide()
		spark.hide()
		return
	var delta := FX.Contact.body(enemy, HEIGHT) + cb.z * 1.8 - from
	# 가로로 붙은 적의 머리 위로 넘기고, 세로로 겹치면 한쪽 어깨 바깥으로 꺾는다.
	if delta.slide(cb.z).length_squared() < 0.01:
		delta += cb.x * 0.12 * side
	var up := cb.z.cross(delta).normalized() * side
	up *= lerpf(2.5, 4.45, absf(up.dot(cb.y)))
	bridge.global_transform = Transform3D(Basis(delta, up, cb.z), from)
	bridge.set_instance_shader_parameter(&"phase", 0.64 * t)
	var head := from + delta * t + up * (4.0 * t * (1.0 - t))
	spark.global_transform = Transform3D(Geo.along(delta + up * (4.0 - 8.0 * t), cb), head)


static func _fade(t: float, bridge: MeshInstance3D) -> void:
	bridge.set_instance_shader_parameter(&"phase", t)
	bridge.set_instance_shader_parameter(&"opacity", 1.0 - smoothstep(0.64, 1.0, t))


## 새 수신자에게만 발밑 불꽃과 위로 날리는 금빛 재를 붙인다.
static func ignite(receiver: Node3D, seconds: float) -> void:
	if _embers == null:
		var g := Geo.new()
		# 한 불덩이에서 튄 재는 같은 높이의 줄이 되지 않도록 낙차와 속도를 달리한다.
		for i in 5:
			var x: float = [0.04, -0.66, 0.53, -1.17, 1.08][i]
			var rise: float = [0.07, 0.54, 0.94, 0.18, 0.42][i]
			var scale := 1.0 - i * 0.13
			g.motion(-0.08 + 0.042 * i, 0.94 - 0.06 * i, X * x + Y * rise, 2.85 - 0.23 * i)
			g.glow(Vector3.ZERO, X * 0.77 * scale, Y * 0.96 * scale, Color("ff642374"))
			g.shard((Y * 0.84 - X * x * 0.27) * scale, -Y * 0.10, X * 0.18 * scale, Color("fa5721"), Color("fff2a9"), 0.76)
		_landing = g.bake()
		g = Geo.new()
		for i in 16:
			var x := sin(4.7 * i) * (0.43 + 0.22 * (i % 5))
			var p := X * x + Y * (0.24 * (i % 3))
			g.motion((i % 8) * 0.104 - 0.02, 0.26, X * (x * 0.48) + Y * (1.4 + 0.51 * (i % 4)), 0.45)
			g.shard(p, p + Y * 0.44 + X * 0.08, X * 0.13, Color("ff541f"), Color("ffe693"))
		_embers = g.bake()
	if not ElementSkills3D.PRO.legacy:
		KITS.ember_catch(receiver.get_parent(), receiver.global_position)
		FX.Fire.flames(receiver, receiver.global_position + Geo.view(receiver).y * 1.2, 0.82, seconds)   # 화상 동안 몸에 남는 불(판정 시간과 같음)
		return
	var cb := Geo.view(receiver)
	var at := receiver.global_position + cb.y * 1.2
	Geo.play(receiver, _landing, &"EmberCatch", FX.Contact.body(receiver, HEIGHT) + cb.z * 1.8, cb, 0.30)
	FX.Fire.flames(receiver, at, 0.82, seconds)
	Geo.play(receiver, _embers, &"TransferredEmbers", at + cb.z * 1.45, cb, seconds, 0.0, 0.94)
