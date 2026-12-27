extends RefCounted

## 날아가는 시간은 공격 코드가 정한다. 여기서는 무기 끝과 표적 사이의 보이는 궤도만 계산한다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
static var _meshes := {}


static func fly(parent: Node, start: Vector3, end: Vector3, flight: float, kind: String,
		size := 1.0, target: Node3D = null, arc := 0.0, height := 3.0, caster: Node3D = null,
		on_advance: Callable = Callable()) -> MeshInstance3D:
	var cb := Geo.view(parent)
	var axes := Geo.along(end - start, cb)
	var mi := Geo.make(parent, _mesh(kind), &"SkillFlight", start, axes.scaled_local(Vector3(0.06, size, size)))
	var follow: WeakRef = weakref(target) if target != null else null
	var tw := mi.create_tween()
	if on_advance.is_valid():
		tw.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	# 기존 클립의 자세 전환 중에만 발사점을 갱신한다. release가 있는 동작은 확정된 좌표를 그대로 사용한다.
	var model := caster.get("_model3d") as Node3D if is_instance_valid(caster) else null
	var hold := 0.0
	if model and not (model.has_method("released_now") and model.call("released_now")):
		hold = minf(0.065, flight * 0.28)
		tw.tween_method(_aim.bind(mi, weakref(caster), end, cb, size), 0.0, 1.0, hold)
	tw.tween_method(_move.bind(mi, end, cb, size, follow, arc, height, on_advance), 0.0, 1.0, maxf(flight - hold, 0.001))
	tw.tween_callback(mi.queue_free)
	# Optional model-owned visual only. The tween, target, end time and damage timer are unchanged.
	if kind == "arrow" and model != null and model.has_meta(&"bow_arrow_visual"):
		var pass_arrow: Callable = model.get_meta(&"bow_arrow_visual")
		if pass_arrow.is_valid():
			pass_arrow.call(mi, end, flight)
	return mi


static func _aim(t: float, mi: MeshInstance3D, owner_ref: WeakRef, end: Vector3, cb: Basis, size: float) -> void:
	var actor: Node3D = owner_ref.get_ref()
	if not actor or not actor.is_inside_tree():
		return
	var start := Contact.source(actor, mi.global_position, (end - actor.global_position).normalized())
	var axes := Geo.along(end - start, cb)
	mi.global_transform = Transform3D(axes.scaled_local(Vector3(0.07 + t * 0.11, size, size)), start)


static func _move(t: float, mi: MeshInstance3D, end: Vector3, cb: Basis,
		size: float, follow: WeakRef, arc: float, height: float, on_advance: Callable) -> void:
	if not mi.has_meta(&"launch"):
		mi.set_meta(&"launch", mi.global_position)
	var start: Vector3 = mi.get_meta(&"launch")
	if follow:
		var actor: Node3D = follow.get_ref()
		if actor and actor.is_inside_tree() and not actor.is_queued_for_deletion():
			end = Contact.body(actor, height)
			mi.set_meta(&"last_aim", end)
		else:
			# 이동한 표적이 먼저 사라져도 발사 순간의 위치로 궤적이 튀지 않는다.
			end = mi.get_meta(&"last_aim", end)
	var tangent := end - start + Y * (4.0 * arc * (1.0 - 2.0 * t))
	var pos := start.lerp(end, t) + Y * (4.0 * arc * t * (1.0 - t))
	var axes := Geo.along(tangent, cb)
	var stretch := clampf(start.distance_to(pos) / (4.5 * size), 0.06, 1.0)
	mi.global_transform = Transform3D(axes.scaled_local(Vector3(stretch, 1, 1) * size), pos)
	mi.set_instance_shader_parameter(&"phase", t)
	if on_advance.is_valid():
		on_advance.call(t)


static func _mesh(kind: String) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var g := Geo.new()
	match kind:
		"arrow", "pierce", "snipe", "fixed_shot":
			_arrow(g, O, X, Y, kind)
		"ember":
			# 화염구보다 가는 한 줄. 넓은 폭발은 없다.
			g.glow(-X * 0.32, X * 1.35, Y * 0.72, Color("ff5328b8"))
			g.shard(-X * 3.6, X * 0.16, Y * 0.24, Color("df3119ac"), Color("ff973c"), 0.81)
			g.shard(-X * 2.4, X * 0.10, Y * 0.12, Color("ffae53"), Color("fff9c5"), 0.85)
			g.shard(-X * 2.1 + Y * 0.40, -X * 0.24, Y * 0.08, Color("f94b19c2"), Color("ffcd75"))
			g.shard(-X * 2.8 - Y * 0.26, -X * 1.65 - Y * 0.17, Y * 0.065, Color("ff633a"), Color("ffcd75"))
		"bullet":
			var p: Array = Contact.COLORS.sun
			g.glow(-X * 0.49, X * 1.65, Y * 0.53, Color(p[1], 0.62))
			g.shard(-X * 3.9, O, Y * 0.135, Color(p[1], 0.42), p[3], 0.91)
			g.shard(-X * 1.4, X * 0.23, Y * 0.085, p[2], p[3], 0.76)
			g.glow(O, X * 0.55, Y * 0.36, p[3])
		"iron":
			# 흑철참은 판정의 좌우 폭이 드러나는 수평 초승달이다.
			var p: Array = Contact.COLORS.iron
			for layer in 3:
				for i in 37:
					var t := i / 36.0
					var k := sin(PI * t)
					var pos := Vector3(-1.7 * pow(2.0 * t - 1.0, 2), (2.0 * t - 1.0) * 1.8, 0)
					if layer == 0:
						g.rail(pos - X * k * 3.05, pos, Color(p[0], 0.0), p[0], p[2], i == 0, 0.61)
					elif layer == 1:
						g.rail(pos - X * 0.92 * k, pos + X * 0.1 * k, p[1], p[3], p[2], i == 0, 0.81)
					else:
						g.rail(pos - X * 0.37 * k, pos - X * 0.2 * k, p[2], p[3], p[3], i == 0)
			for i in 6:
				var tail := Y * (i - 2.5) * 0.52
				g.shard(tail - X * (3.0 + sin(i * 2.3)), tail - X * 0.6, Y * 0.055, p[1], p[2])
		_:
			_comet(g, kind)
	_meshes[kind] = g.bake()
	return _meshes[kind]


## 화살은 쐐기촉, 자루, 두 갈래 깃과 가늘어지는 빛줄기를 각각 그린다.
static func _arrow(g: RefCounted, tip: Vector3, forward: Vector3, side: Vector3, kind: String) -> void:
	var p: Array = Contact.COLORS.sun
	if kind == "fixed_shot":
		# 일반 궁수의 한 발은 긴 빛줄기 없이 촉과 깃만 남긴다.
		g.quad(tip - forward * 2.48 - side * 0.094, tip - forward * 2.48 + side * 0.094,
				tip - forward * 0.3 + side * 0.094, tip - forward * 0.3 - side * 0.094,
				Color("967045"), Color("967045"), Color("e4bd74"), Color("e4bd74"))
		for sign_y in [-1.0, 1.0]:
			var wing: Vector3 = side * sign_y
			g.quad(tip, tip - forward * 0.63 + wing * 0.21, tip - forward * 0.49, tip - forward * 0.28,
					Color("fff6ce"), Color("ffda86"), Color("e2aa58"), Color("fff6ce"))
			var base := tip - forward * 1.8
			g.quad(base, base - forward * 0.26 + wing * 0.18, base - forward * 0.78 + wing * 0.18,
					base - forward * 0.53, Color("fde1ab"), Color("f8e4b4"), Color("be8451"), Color("f3c685"))
		return
	var heavy := kind == "snipe"
	var trail := 6.6 if heavy else (5.3 if kind == "pierce" else 3.8)
	var w := 0.3 if heavy else 0.19
	g.glow(tip - forward * 1.35, forward * 3.4, side * (w * 3.8), Color(p[2], 0.53))
	g.shard(tip - forward * trail, tip, side * w, Color(p[1], 0.46), p[3], 0.72)
	g.shard(tip - forward * 2.55, tip - forward * 0.12, side * 0.105, p[0], p[3])
	for sign_y in [-1.0, 1.0]:
		var s: Vector3 = side * sign_y
		g.quad(tip, tip - forward * 0.9 + s * w * 1.37, tip - forward * 0.64, tip - forward * 0.31,
				p[3], p[2], p[1], p[3])
		var base := tip - forward * 1.86
		g.quad(base, base - forward * 0.26 + s * w, base - forward * 0.81 + s * w,
				base - forward * 0.52, p[3], p[2], p[1], p[2])
		if heavy or kind == "pierce":
			g.shard(tip - forward * trail + s * w * 1.7, tip - forward * 0.75 + s * w,
					s * 0.052, Color(p[1], 0.4), p[2])
	if heavy:
		g.glow(tip - forward * 0.4, forward * 1.46, side * 0.76, Color(p[3], 0.75))


## 속성에 따라 불꽃・물방울・번개 줄기의 궤적을 비행축 주위에 겹친다.
static func _comet(g: RefCounted, kind: String) -> void:
	var p: Array = Contact.COLORS.get(kind, Contact.COLORS.water)
	g.glow(-X * 0.45, X * 2.65, Y * 1.62, Color(p[1], 0.51))
	var mineral := kind in ["ice", "earth"]
	var fire := kind == "fire"
	var water := kind == "water"
	var lightning := kind == "lightning"
	var wind := kind == "wind"
	if wind:
		# 진행 방향으로 구부러진 푸른 잎 모양.
		for j in 2:
			for i in 33:
				var t := i / 32.0
				var a := 2.7 * (t - 0.5) + j * 0.32
				var dir := Vector3(cos(a), sin(a), 0.0)
				var edge := dir * (1.48 + 0.19 * j) - X * 0.75 + Z * t * 0.46
				var width := (0.85 if j == 0 else 0.15) * sin(PI * t)
				g.rail(edge - dir * width, edge, Color(p[1], 0), p[3], p[2], i == 0, 0.8)
	for j in (3 if lightning else 4):
		var a := TAU * j / 4.0
		var radial := Y * cos(a) + Z * sin(a)
		for i in 23:
			var u := i / 22.0
			var k := sin(PI * u)
			var length := 4.7 + 0.72 * sin(j * 8.2)
			var spine := -X * length * (1.0 - u)
			var width := (0.66 if fire else 0.35) * k * (0.65 + u)
			var offset := radial * k * 0.36
			if lightning:
				offset += Y * (sin(floor(i * 0.5) * 12.15 + j * 3.3) * 0.52 * k)
				width *= 0.33
			elif fire:
				offset += Y * ((1.0 - u) * (0.34 + sin(u * 8.4 + j * 7.3) * 0.34))
			elif mineral:
				offset = radial * 0.36 * k
				offset.y += sin(j * 3.45) * 0.32 * k
				width *= 0.55 if kind == "ice" else 0.96
			else:
				offset += (Y * sin(u * 7.8 + a) + Z * cos(u * 7.8 + a)) * (0.32 + u * 0.27) * k
				width *= 0.58 if water else 0.4
			var c := spine + offset
			g.rail(c - Y * width, c + Y * width, Color(p[0], 0), Color(p[2] if j % 2 else p[3], u), Color(p[1], u * 0.82), i == 0)
	if mineral:
		# 얼음은 긴 창, 돌은 뭉툭한 다면체.
		var r := 0.48 if kind == "ice" else 0.71
		var h := 1.12 if kind == "ice" else 0.67
		for i in 7:
			var a := TAU * i / 7
			var b := TAU * (i + 1) / 7
			var c := (Y * cos(a) + Z * sin(a)) * r
			var d := (Y * cos(b) + Z * sin(b)) * r
			if kind == "earth":
				c.x = sin(a * 3.0) * 0.29
				d.x = sin(b * 3.0) * 0.29
			g.quad(-X * h, c, X * h, d, p[0], p[i % 2], p[3], p[1 + i % 2])
		if kind == "ice":
			for sign_y in [-1.0, 1.0]:
				g.shard(-X * 1.8 + Y * sign_y * 0.72, X * 0.56, Y * 0.14, p[1], p[3])
		else:
			g.shard(-X * 0.68, X * 0.63 + Y * 0.15, Y * 0.055, p[1], p[2])
	elif not wind:
		var r := 0.63 if fire else 0.53
		for i in 29:
			var a := TAU * i / 28
			var edge := (X * cos(a) + Y * sin(a)) * r
			g.rail(edge * 0.02, edge, p[3], p[2], p[1], i == 0, 0.76)
		g.glow(O, X * r * 1.2, Y * r, Color(p[3], 0.92))
		g.shard(-X * 2.15, X * 0.82, Y * 0.2, p[2], p[3], 0.81)
		if water:
			g.glow((X + Y) * 0.21, X * 0.24, Y * 0.15, Color.WHITE)
	for i in 15:
		var t := i / 15.0
		var dir := Y * cos(i * 2.4) + Z * sin(i * 2.4)
		var pos := -X * (3.4 * t + 0.4) + dir * (0.6 + 0.32 * sin(i * 7.4))
		g.motion(t * 0.72 - 0.12, 0.49, -X * 1.1 + dir * 0.52, -0.33 if fire else 0.18)
		if kind == "earth":
			g.shard(pos - X * 0.39, pos, Y * 0.16, p[0], p[1])
		elif water:
			g.glow(pos, X * 0.27, Y * 0.15, p[3])
		else:
			g.shard(pos - X * 0.54, pos, Y * 0.081, p[1], p[3])


## 발을 묶는 속박 사격은 맞은 곳을 따라 두 가닥의 금빛 띠가 조여든다.
static func pin(target: Node3D) -> void:
	if not _meshes.has("pin"):
		var p: Array = Contact.COLORS.sun
		var g := Geo.new()
		for j in 2:
			var begin := PI * j
			g.arc(1.45, 0.19, begin, TAU * 1.1, p[1], p[3], 1.16, 1.0, 0.06, true, 0.84)
			for i in 5:
				var a := begin + i * 0.62
				var dir := X * cos(a) + Z * sin(a)
				g.motion(0.03 + i * 0.017, 0.68, Y * 1.03 - dir * 0.44)
				g.shard(dir * 1.35, dir * 1.35 + Y * 0.43, Y.cross(dir) * 0.13, p[1], p[3])
			g.motion()
		_meshes["pin"] = g.bake()
	var ring := Geo.play(target, _meshes["pin"], &"ArrowBind", target.global_position, Basis.IDENTITY, 0.74, 0.65)
	var tw := ring.create_tween().set_parallel()
	tw.tween_property(ring, "scale", Vector3(0.66, 1.18, 0.66), 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "rotation:y", -TAU, 0.74).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## 화살비는 마법진 없이 세 묶음이 판정 시점 전후로 떨어진다.
static func rain(parent: Node, center: Vector3, radius: float, delay: float, arrows := "arrow") -> void:
	var cb := Geo.view(parent)
	var right := cb.x.slide(Y).normalized()
	if right.is_zero_approx():
		right = X
	var forward := right.cross(Y).normalized()
	var offset := -right * 4.8 + Y * 16.0
	# 캐시한 세 묶음은 카메라의 상하 기울기와 무관하게 같은 지면 원 안에 닿는다.
	var fall := -offset.normalized()
	var axes := Basis(fall, forward.cross(fall), forward)
	for group in 3:
		var key := "volley_%s_%d" % [arrows, group]
		if not _meshes.has(key):
			var g := Geo.new()
			for i in 6:
				var n := i * 3 + group
				var a := 2.39996 * n
				var r := sqrt((n + 0.7) / 18.0)
				var pos := axes.inverse() * (right * cos(a) + forward * sin(a)) * r
				_arrow(g, pos * 5.0, X, Y, arrows)
			_meshes[key] = g.bake()
		var landing := center + Y * 0.17
		var duration := maxf(delay * 0.76, 0.08)
		var start := maxf(0.0, delay - duration + (group - 1) * 0.064)
		var mi := Geo.make(parent, _meshes[key], &"ArrowRain", landing + offset, axes.scaled(Vector3.ONE * radius / 5.0))
		mi.hide()
		var tw := mi.create_tween()
		tw.tween_interval(start)
		tw.tween_callback(mi.show)
		tw.tween_property(mi, "global_position", landing, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(mi, "transparency", 1.0, 0.19)
		tw.tween_callback(mi.queue_free)


static func volley_warning(parent: Node, center: Vector3, radius: float, delay: float) -> void:
	if not _meshes.has("volley_warning"):
		var g := Geo.new()
		for arm in 4:
			var start := TAU * arm * 0.25 + 0.10
			var inward := Vector3(cos(start), 0.0, sin(start))
			var side := inward.cross(Y)
			g.motion()
			g.arc(0.98, 0.044, start, 1.21, Color("886034a1"), Color("f6c87fe0"), 0.0, -1.0, 0.0, false)
			for i in 2:
				g.motion(0.31 + float(i) * 0.13, 0.68 - float(i) * 0.13, -inward * 0.30)
				var base := inward * (0.95 - float(i) * 0.12)
				g.shard(base + side * 0.086, base - inward * 0.15, inward * 0.025, Color("e9a85a"),
						Color("fff2c0"))
				g.shard(base - side * 0.086, base - inward * 0.15, inward * 0.025, Color("e9a85a"),
						Color("fff2c0"))
		_meshes["volley_warning"] = g.bake()
	var axes := Basis.IDENTITY.scaled(Vector3(radius, 1.0, radius))
	var warning := Geo.make(parent, _meshes["volley_warning"], &"VolleyLandingZone", center + Y * 0.13, axes)
	var duration := delay + 0.18
	var hit_phase := delay / duration
	warning.set_instance_shader_parameter(&"opacity", 0.39)
	var tween := warning.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(func(t: float):
		var lead := smoothstep(0.12, hit_phase, t)
		var fade := 1.0 - smoothstep(hit_phase, 1.0, t)
		warning.set_instance_shader_parameter(&"phase", t)
		warning.set_instance_shader_parameter(&"opacity", lerpf(0.39, 1.0, lead) * fade), 0.0, 1.0, duration)
	tween.tween_callback(warning.queue_free)
