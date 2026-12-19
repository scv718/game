class_name ArcaneVolley3D
extends RefCounted

## 란(navy_musketeer) 황금 무기고 그림(2026-12-04 사용자 컨셉 아트).
## 캐릭터 상체 바로 등 뒤에 금빛 마법진, 그 둘레에 흰 소환 머스킷(금빛 후광)이 날개처럼 양옆으로 펼쳐진다.
## - idle(): 평소에 떠 있는 무기고(흐린 마법진 + 총). 시전자를 따라다닌다.
## - play(): 한 번 쏘기. 총이 각자 맡은 적 쪽으로 돌아 겨누고 차례로 쏜다. 피해는 탄이 닿을 때 on_hit(적, 총 번호).
##   opts: layout("wing" 날개 · "line" 머리 위 일렬) · circle(마법진 크기 배수, 0이면 안 그림) · gap(총 사이 초) · flash(총구 불꽃 크기)

const CIRCLE := preload("res://assets/vfx/arcane_volley/circle.png")
const MUSKET := preload("res://assets/vfx/arcane_volley/musket.png")
const MUSKET_GLOW := preload("res://assets/vfx/arcane_volley/musket_glow.png")   # 총 실루엣을 1칸 넓힌 흰 그림(후광용)
const SMOKE := preload("res://assets/vfx/arcane_volley/smoke.png")
const GOLD := Color("ffd27a")
const BULLET_SPEED := 80.0   # 진짜 총처럼 거의 바로 닿는다(화살 28)
const RECOIL := 0.5          # 반동으로 뒤로 밀리는 거리
const CIRCLE_PX := 0.062   # 지름 약 8(캐릭터 키 약 6보다 조금 크게)
const GUN_PX := 0.032   # 2026-12-04 조금 줄임(총으로 보이는 선, 전 0.036)
static var LAYOUT := "row"   # 평소·스킬 기본 배치("wing"이면 등 뒤 날개). 비교 캡처가 바꿔 끼우려고 var
const CIRCLE_NUDGE := -0.2   # shortcut: 란 그림 기준값, 무기고 쓰는 캐릭터가 늘면 외형별로
const ROW_GAP := 1.0
const ROW_HEIGHT := 4.6   # 마법진 중심(발 위 4)에서 위로: 세운 총(길이 약 4)이 머리에 안 걸치게
const APPEAR := 0.3
const LINGER := 0.4


## 마법진 중심(시전자 발 기준, 카메라 축). 캐릭터 그림 면보다 살짝 뒤라 캐릭터가 앞에 그려진다.
static func _center(cb: Basis) -> Vector3:
	return cb.y * 4.0 - cb.z * 0.15


## i번째 총의 자리와 화면 각도(오른쪽 0, 위 +). wing: 오른쪽·왼쪽 번갈아, 각 쪽은 위에서 아래로 부채꼴, 개머리판이 테두리에.
static func _slot(i: int, count: int, layout: String, cb: Basis) -> Array:
	var center := _center(cb)
	var half := MUSKET.get_width() * GUN_PX * 0.5
	if layout == "row":   # 2026-12-04 사용자: 원근 날개 대신 머리 위에 일렬로, 총은 세워 둔다
		var rx := (float(i) - (count - 1) * 0.5) * ROW_GAP
		var tier := 0.55 if i % 2 == 0 else -0.55   # 두 층으로 엇갈려야 옆으로 겨눌 때 한 덩어리로 안 겹친다
		return [center + cb.y * (ROW_HEIGHT + tier) + cb.x * rx + cb.z * 0.75, PI * 0.5]
	if layout == "line":
		var x := (float(i) - (count - 1) * 0.5) * 1.3
		return [center + cb.y * 5.2 + cb.x * x + cb.z * 0.6, 0.0]
	var left := i % 2 == 1
	var side_count := count / 2 if left else count - count / 2
	var row := i / 2
	var tilt := 0.0 if side_count <= 1 else lerpf(deg_to_rad(42.0), deg_to_rad(-42.0), float(row) / float(side_count - 1))
	var ang := PI - tilt if left else tilt
	var rim := CIRCLE.get_width() * CIRCLE_PX * 0.5 * 0.72   # 개머리판이 마법진 테두리 안쪽에 살짝 걸치게
	var outward := cb.x * cos(ang) + cb.y * sin(ang)
	# 아래 총은 다리와 겹쳐 보여서 바깥으로 더 띄운다. 위 총은 조금만, 가운데 총은 그대로.
	var extra := (0.5 if tilt > 0.0 else 1.6) * absf(tilt) / deg_to_rad(42.0)   # 위는 조금만(사용자: 위가 너무 멂)
	return [center + outward * (rim + half + extra) + cb.z * 0.6, ang]


## 등 뒤 "문"처럼: 바라보는 방향(facing, XZ)에 맞춰 마법진·총 배치를 고친다(사용자 2026-12-04).
## 정면(남)을 보면 둥근 원이 등 뒤에, 옆을 보면 등 쪽으로 비켜서 좁은 문처럼, 뒤(북)를 보면 등이 보이니 몸 앞에.
## 돌려주는 것: [가로 배율, 화면 옆 비킴(벡터), 깊이(카메라 쪽 +)]
static func _gate(facing: Vector3, cb: Basis) -> Array:
	var f := Vector2(facing.x, facing.z)
	if f.length_squared() < 0.0001:
		return [1.0, Vector3.ZERO, -0.15]
	f = f.normalized()
	var side := absf(f.x)
	var sx := lerpf(1.0, 0.3, side)
	var shift := cb.x * (-signf(f.x) * side * 2.0)
	var depth := 0.45 if f.y < -0.3 else -0.15
	return [sx, shift, depth]


## 무기고 노드(idle)의 마법진·총을 facing에 맞춰 놓는다. 부드럽게 돌도록 매 프레임 조금씩.
static func orient(node: Node3D, facing: Vector3, cb: Basis, weight := 1.0) -> void:
	# 마법진은 등 뒤에 붙어 있으니 몸을 돌리면 같이 돈다(옆을 보면 등 쪽 좁은 문). 일렬 총은 아래에서 따로 놓는다.
	var g := _gate(facing, cb)
	var cur: Array = node.get_meta("gate", g)
	var sx := lerpf(float(cur[0]), float(g[0]), weight)
	var shift: Vector3 = (cur[1] as Vector3).lerp(g[1], weight)
	var depth := lerpf(float(cur[2]), float(g[2]), weight)
	node.set_meta("gate", [sx, shift, depth])
	var base := cb.y * 4.0
	for c in node.get_children():
		if c.name == "Circle":
			# 란 그림은 몸이 칸 가운데보다 1~2px 왼쪽에 있다(총이 오른쪽): 원을 몸 가운데에 맞춘다
			c.position = base + shift + cb.z * depth + cb.x * CIRCLE_NUDGE
			c.global_basis = cb   # 2026-12-05 카메라가 기울면(확대) 처음 각도 그대로면 눕어서 아래 반이 땅에 묻혔다
			c.scale = Vector3(sx, 1.0, 1.0)
			(c.material_override as StandardMaterial3D).no_depth_test = depth > 0.0
		elif c.has_meta("rel"):
			var rel: Vector3 = c.get_meta("rel")
			var bob := sin(Time.get_ticks_msec() * 0.0025 + float(c.get_index()) * 1.3) * 0.12   # 살짝 떠다님
			if LAYOUT == "row":   # 일렬: 방향 따라 비키거나 줄지 않고 머리 위 그대로
				c.position = _center(cb) + rel + cb.y * bob + (c.get_meta("kick", Vector3.ZERO) as Vector3)
				c.set_meta("cur_ang", c.get_meta("rest_ang", 0.0))
				if not (c.has_meta("tween") and is_instance_valid(c.get_meta("tween")) and (c.get_meta("tween") as Tween).is_running()):
					_set_angle(c, cb, float(c.get_meta("rest_ang", 0.0)))
					c.scale = Vector3.ONE
				continue
			c.position = base + shift + cb.x * (rel.dot(cb.x) * sx) + cb.y * (rel.dot(cb.y) + bob) + cb.z * (0.6 + maxf(depth, 0.0)) + (c.get_meta("kick", Vector3.ZERO) as Vector3)
			# 옆에서 보면 바퀴 모양 총도 가로로 줄어 보인다: 각도와 길이를 같은 배율로
			var rest := float(c.get_meta("rest_ang", 0.0))
			var dx := cos(rest) * sx
			var dy := sin(rest)
			var ang := atan2(dy, dx)
			c.set_meta("cur_ang", ang)
			if not (c.has_meta("tween") and is_instance_valid(c.get_meta("tween")) and (c.get_meta("tween") as Tween).is_running()):
				_set_angle(c, cb, ang)
				c.scale = Vector3(sqrt(dx * dx + dy * dy), 1.0, 1.0)


static func _facing_of(actor: Node) -> Vector3:
	var v: Node3D = actor.get_node_or_null("Visual") if is_instance_valid(actor) else null
	return MercSprite3D.facing_from_yaw(v.rotation.y) if v != null else Vector3(0, 0, 1)


static func _camera(parent: Node) -> Camera3D:
	return parent.get_viewport().get_camera_3d() if is_instance_valid(parent) and parent.is_inside_tree() else null


## 평소 무기고. follow를 따라다니고 follow가 사라지면 같이 사라진다. 총 수를 바꾸려면 지우고 다시 만든다.
static func idle(follow: Node3D, count: int) -> Node3D:
	var cam := _camera(follow)
	var cb := cam.global_basis if cam != null else Basis.IDENTITY
	var root := _root(follow.get_parent(), follow.global_position, follow)
	root.name = "ArsenalIdle"
	var circle := _sprite(CIRCLE, CIRCLE_PX * 0.85, root, _center(cb), true)
	circle.name = "Circle"
	circle.global_basis = cb
	(circle.material_override as StandardMaterial3D).no_depth_test = false
	circle.modulate = Color(1, 1, 1, 0.8)   # 2026-12-05 사용자: 조금 더 진하게(전 0.45)
	for i in count:
		var s: Array = _slot(i, count, LAYOUT, cb)
		var gun := _gun(root, s[0], cb, s[1])
		_set_alpha(gun, 0.0)   # 2026-12-04 사용자: 평소엔 총이 안 보이고, 쏠 때 서서히 나타난다
		gun.set_meta("rest_ang", s[1])
		gun.set_meta("rel", (s[0] as Vector3) - _center(cb))
	orient(root, _facing_of(follow), cb)
	return root


## 한 번 쏘기. targets[i] = i번째 총이 쏠 적(총 수 = targets 길이). 마지막 탄이 닿는 시간(초)을 돌려준다.
static func play(origin: Vector3, targets: Array, parent: Node, on_hit: Callable, follow: Node3D = null, opts: Dictionary = {}) -> float:
	if targets.is_empty() or not is_instance_valid(parent) or not parent.is_inside_tree():
		return 0.0
	var cam := _camera(parent)
	var cb := cam.global_basis if cam != null else Basis.IDENTITY
	var layout := str(opts.get("layout", LAYOUT))
	var gap := float(opts.get("gap", 0.09))
	var circle_scale := float(opts.get("circle", 1.0))
	var root := _root(parent, origin, follow)
	var gate := _gate(_facing_of(follow), cb) if layout == "wing" else [1.0, Vector3.ZERO, -0.15]
	var n := targets.size()
	var end := APPEAR + 0.25 + gap * n + LINGER
	# 평소 무기고의 총은 쏘는 동안 숨긴다(같은 자리에 쏘는 총이 나타난다). 흐린 마법진은 그대로.
	var idle_node: Node3D = Arsenal3D.idle_of(follow)
	if idle_node != null:
		_show_guns(idle_node, false)
		# 다음 스킬이 이어 쓰는 중이면(Arsenal3D.busy) 그 스킬이 끝날 때 다시 보인다.
		var idle_ref: WeakRef = weakref(idle_node)
		var follow_ref: WeakRef = weakref(follow)
		parent.get_tree().create_timer(end + 0.6).timeout.connect(func():
			var idle_guns: Node3D = idle_ref.get_ref()
			var owner: Node3D = follow_ref.get_ref()
			if idle_guns != null and owner != null and not Arsenal3D.busy(owner):
				_show_guns(idle_guns, true))
	if circle_scale > 0.0:
		var circle := _sprite(CIRCLE, CIRCLE_PX, root, cb.y * 4.0 + gate[1] + cb.z * float(gate[2]), true)
		circle.global_basis = cb
		(circle.material_override as StandardMaterial3D).no_depth_test = float(gate[2]) > 0.0
		circle.scale = Vector3.ONE * 0.1
		var tw := circle.create_tween()
		tw.tween_property(circle, "scale", Vector3(float(gate[0]), 1.0, 1.0) * circle_scale, APPEAR).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_interval(end - APPEAR)
		tw.tween_property(circle, "modulate:a", 0.0, 0.3)
	var last := 0.0
	for i in n:
		var s: Array = _slot(i, n, layout, cb)
		var rel: Vector3 = (s[0] as Vector3) - _center(cb)
		var pos: Vector3 = s[0] if layout != "wing" else cb.y * 4.0 + gate[1] + cb.x * (rel.dot(cb.x) * float(gate[0])) + cb.y * rel.dot(cb.y) + cb.z * (0.6 + maxf(float(gate[2]), 0.0))
		var out_ang: float = s[1]
		if layout == "wing":
			out_ang = atan2(sin(out_ang), cos(out_ang) * float(gate[0]))
		var gun := _gun(root, _center(cb) if idle_node == null else pos, cb, out_ang)
		_set_alpha(gun, 0.0)   # 서서히 나타난다(후광 포함)
		var g := gun.create_tween()
		g.tween_property(gun, "position", pos, APPEAR).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		g.parallel().tween_method(func(v: float): if is_instance_valid(gun): _set_alpha(gun, v), 0.0, 1.0, APPEAR)
		g.tween_interval(end - APPEAR)
		g.tween_property(gun, "modulate:a", 0.0, 0.25)
		g.parallel().tween_property(gun.get_child(0), "modulate:a", 0.0, 0.25)   # 후광(자식)은 부모 투명도를 안 따른다
		g.tween_callback(gun.hide)
		var target: Node3D = targets[i]
		if not is_instance_valid(target):
			continue
		var aim_ang := out_ang
		if cam != null:
			var d := cam.unproject_position(target.global_position + Vector3.UP * 1.0) - cam.unproject_position(origin + pos)
			aim_ang = atan2(-d.y, d.x)
		var turn_at := APPEAR + 0.05 + gap * i
		var gt := gun.create_tween()
		gt.tween_interval(turn_at)
		gt.tween_method(func(v: float): if is_instance_valid(gun): _set_angle(gun, cb, v), out_ang, out_ang + wrapf(aim_ang - out_ang, -PI, PI), 0.15)
		var fire_at := turn_at + 0.2
		var flight := clampf((origin + pos).distance_to(target.global_position) / BULLET_SPEED, 0.04, 0.25)
		gt.tween_interval(0.05)
		gt.tween_callback(_fire.bind(gun, weakref(target), parent, on_hit, flight, i, float(opts.get("flash", 0.35))))
		last = maxf(last, fire_at + flight)
	parent.get_tree().create_timer(maxf(end, last) + 0.35).timeout.connect(root.queue_free)
	if is_instance_valid(follow):   # 이 동안 다른 스킬·평타는 쉰다(Arsenal3D.busy)
		Arsenal3D.hold(follow, maxf(end, last) + 0.3)
	return last


## 평타: 떠 있는 총들이 그 자리에서 적 쪽으로 돌아 쏘고 제자리로 돌아온다(새 총을 만들지 않아 겹치지 않는다).
## targets[i] = i번째 총이 쏠 적. 마지막 탄이 닿는 시간(초).
static func shoot_idle(idle_node: Node3D, targets: Array, parent: Node, on_hit: Callable) -> float:
	var cam := _camera(parent)
	if cam == null:
		return 0.0
	var cb := cam.global_basis
	var guns := idle_node.get_children().filter(func(c): return c.name != "Circle")
	var last := 0.0
	for i in mini(guns.size(), targets.size()):
		var gun: Sprite3D = guns[i]
		var target: Node3D = targets[i]
		if not is_instance_valid(target):
			continue
		var rest := float(gun.get_meta("cur_ang", gun.get_meta("rest_ang", 0.0)))
		gun.scale = Vector3.ONE   # 겨눌 때는 제 길이
		var d := cam.unproject_position(target.global_position + Vector3.UP * 1.0) - cam.unproject_position(gun.global_position)
		var aim := rest + wrapf(atan2(-d.y, d.x) - rest, -PI, PI)
		if gun.has_meta("tween") and is_instance_valid(gun.get_meta("tween")):
			(gun.get_meta("tween") as Tween).kill()
		var flight := clampf(gun.global_position.distance_to(target.global_position) / BULLET_SPEED, 0.04, 0.25)
		var t := gun.create_tween()
		gun.set_meta("tween", t)
		var at := 0.04 * i
		var shown := float(gun.modulate.a)
		var fade_in := 0.25 * (1.0 - shown)   # 이미 보이는 중이면(연속 공격) 바로
		t.tween_interval(at)
		t.tween_method(func(v: float): if is_instance_valid(gun): _set_alpha(gun, v), shown, 0.95, fade_in)
		t.tween_method(func(v: float): if is_instance_valid(gun): _set_angle(gun, cb, v), rest, aim, 0.1)
		t.tween_interval(0.02)
		t.tween_callback(_fire.bind(gun, weakref(target), parent, on_hit, flight, i, 0.25))
		t.tween_interval(0.23)
		t.tween_method(func(v: float): if is_instance_valid(gun): _set_angle(gun, cb, v), aim, rest, 0.2)
		t.tween_interval(0.8)   # 다음 공격이 이어지면 이 사이에 다시 잡혀서 안 사라진다
		t.tween_method(func(v: float): if is_instance_valid(gun): _set_alpha(gun, v), 0.95, 0.0, 0.4)
		last = maxf(last, at + fade_in + 0.12 + flight)
	return last


static func _set_alpha(gun: Sprite3D, a: float) -> void:
	gun.modulate.a = a
	for c in gun.get_children():
		if c is Sprite3D:
			c.modulate.a = a


static func _show_guns(idle_node: Node3D, on: bool) -> void:
	for c in idle_node.get_children():
		if c.name != "Circle":
			c.visible = on


## 시전자를 따라다니는 뿌리. 시전자의 자식으로 붙이면 회전·크기가 섞여서, 매 프레임 위치만 따라간다.
static func _root(parent: Node, origin: Vector3, follow: Node3D) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_transform = Transform3D(Basis.IDENTITY, origin)
	if is_instance_valid(follow):
		var tree := parent.get_tree()
		follow.tree_exiting.connect(root.queue_free, CONNECT_ONE_SHOT)
		var follow_ref: WeakRef = weakref(follow)
		var track := func():
			var actor: Node3D = follow_ref.get_ref()
			if actor != null and actor.is_inside_tree():
				root.global_position = actor.global_position
		tree.process_frame.connect(track)
		root.tree_exiting.connect(func(): if tree.process_frame.is_connected(track): tree.process_frame.disconnect(track))
	return root


static func _gun(root: Node3D, pos: Vector3, cb: Basis, ang: float) -> Sprite3D:
	var gun := _sprite(MUSKET, GUN_PX, root, pos)
	var glow := _sprite(MUSKET_GLOW, GUN_PX, gun, Vector3(0, 0, -0.05), true)   # 총 모양 금빛 후광
	glow.scale = Vector3(1.03, 1.25, 1.0)   # 2026-12-04 사용자: 후광 조금 줄임(전 1.06x1.5, 밝기 1.0)
	(glow.material_override as StandardMaterial3D).albedo_color = Color(0.6, 0.45, 0.18)
	_set_angle(gun, cb, ang)
	return gun


## glow: 더하기 섞기(검은 바탕은 사라지고 금빛만 빛난다). modulate가 먹게 정점 색을 쓴다.
static func _sprite(tex: Texture2D, px: float, parent: Node, pos: Vector3, glow := false) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = px
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.shaded = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	s.no_depth_test = true
	s.render_priority = 9
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if glow:
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.vertex_color_use_as_albedo = true
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mat.no_depth_test = true
		mat.render_priority = 8
		s.material_override = mat
	parent.add_child(s)
	s.position = pos   # parent(무기고 뿌리) 기준 자리
	return s


## 총을 카메라를 향해 세우고 화면 각도 ang(오른쪽 0, 위 +)로 돌린다(그림의 총구는 오른쪽). 왼쪽을 겨누면 위아래를 뒤집는다.
static func _set_angle(gun: Sprite3D, cb: Basis, ang: float) -> void:
	gun.global_basis = cb * Basis(Vector3(0, 0, 1), ang)
	gun.flip_v = cos(ang) < 0.0
	for c in gun.get_children():
		if c is Sprite3D:
			c.flip_v = gun.flip_v


static func _live_target(ref: WeakRef) -> Node3D:
	var target: Node3D = ref.get_ref()
	if target == null or not target.is_inside_tree() or target.is_queued_for_deletion() or not target.get("alive"):
		return null
	return target


static func _fire(gun: Sprite3D, target_ref: WeakRef, parent: Node, on_hit: Callable, flight: float, index: int, flash_size: float) -> void:
	var target := _live_target(target_ref)
	if target == null or not is_instance_valid(parent) or not parent.is_inside_tree() or not is_instance_valid(gun):
		return
	var dir := gun.global_basis.x.normalized()
	var muzzle := gun.global_position + dir * (MUSKET.get_width() * gun.pixel_size * 0.5 * gun.scale.x)
	# 반동: 총열 반대로 확 밀렸다가 돌아온다(평소 총은 orient가 kick을 더하고, 스킬 총은 자리를 직접 옮긴다)
	var managed := gun.has_meta("rel")
	var base := gun.position
	var kick := gun.create_tween()
	kick.tween_method(func(v: float):
		if not is_instance_valid(gun):
			return
		gun.set_meta("kick", -dir * v)
		if not managed:
			gun.position = base - dir * v, 0.0, RECOIL, 0.03)
	kick.tween_method(func(v: float):
		if not is_instance_valid(gun):
			return
		gun.set_meta("kick", -dir * v)
		if not managed:
			gun.position = base - dir * v, RECOIL, 0.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var k := gun.create_tween()   # 쏠 때 번쩍
	k.tween_property(gun, "modulate", Color(2.0, 1.7, 1.2, gun.modulate.a), 0.04)
	k.tween_property(gun, "modulate", Color(1, 1, 1, gun.modulate.a), 0.15)
	_bang(muzzle, dir, target, parent, on_hit, flight, index, flash_size)


## 2026-12-04 사용자 "캐릭터도 총 들고 쏴야지": 란 본인의 사격. 공격 그림에서 총구가 번쩍하는 칸(4번째, 14fps)에 맞춰 쏜다.
const HAND_DELAY := 3.0 / 14.0


static func hand_shot(actor: Node3D, target: Node3D, on_hit: Callable) -> void:
	var actor_ref: WeakRef = weakref(actor)
	var target_ref: WeakRef = weakref(target)
	actor.get_tree().create_timer(HAND_DELAY).timeout.connect(func():
		var shooter: Node3D = actor_ref.get_ref()
		var enemy := _live_target(target_ref)
		if shooter == null or not shooter.is_inside_tree() or shooter.is_queued_for_deletion() or enemy == null:
			return
		var parent := shooter.get_parent()
		var cam := _camera(parent)
		if cam == null:
			return
		var cb := cam.global_basis
		var f := Vector2(enemy.global_position.x - shooter.global_position.x, enemy.global_position.z - shooter.global_position.z).normalized()
		# 그림 속 총구: 발에서 약 28px 위, 옆을 볼 때 몸에서 약 28px 앞(px 0.125)
		var muzzle := shooter.global_position + cb.y * 3.4 + cb.x * (f.x * 3.3) + cb.z * 0.3
		var flight := clampf(muzzle.distance_to(enemy.global_position) / BULLET_SPEED, 0.04, 0.25)
		_bang(muzzle, (enemy.global_position + Vector3.UP - muzzle).normalized(), enemy, parent, on_hit, flight, -1, 0.35))


## 총구 불꽃·화약 연기·총소리·탄 궤적, 닿으면 불꽃·흙먼지와 on_hit(target, index).
static func _bang(muzzle: Vector3, dir: Vector3, target: Node3D, parent: Node, on_hit: Callable, flight: float, index: int, flash_size: float) -> void:
	var flash := VfxPlayer3D.play("hit_spark", muzzle, parent)
	if flash != null:
		flash.scale = Vector3.ONE * flash_size
	_smoke(muzzle, parent, 0.9, Color(0.85, 0.83, 0.8))
	_smoke(muzzle + dir * 0.4, parent, 0.6, Color(0.9, 0.88, 0.84))
	var audio := parent.get_tree().root.get_node_or_null("AudioManager")
	if audio != null and audio.has_method("play_id"):
		audio.play_id("musket_shot", muzzle)
	_tracer(muzzle, target.global_position + Vector3.UP * 1.0, parent, flight)
	parent.get_tree().create_timer(flight).timeout.connect(_impact.bind(weakref(target), weakref(parent), on_hit, index))


static func _impact(target_ref: WeakRef, parent_ref: WeakRef, on_hit: Callable, index: int) -> void:
	var target := _live_target(target_ref)
	var parent: Node = parent_ref.get_ref()
	if target == null or parent == null or not parent.is_inside_tree() or not on_hit.is_valid():
		return
	var hit_at := target.global_position + Vector3.UP * 1.0
	var spark := VfxPlayer3D.play("hit_spark", hit_at, parent)
	if spark != null:
		spark.scale = Vector3.ONE * 0.4
	_smoke(hit_at, parent, 0.5, Color(0.6, 0.52, 0.42))
	on_hit.call(target, index)


## 총알 궤적: 가늘고 밝은 줄이 거의 바로 날아간다.
static func _tracer(from: Vector3, to: Vector3, parent: Node, flight: float) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.1, 0.1, 2.6)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.95, 0.75)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.85, 0.5)
	mat.emission_energy_multiplier = 3.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	if from.distance_to(to) > 0.01:
		mesh.look_at_from_position(from, to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var tw := mesh.create_tween()
	tw.tween_property(mesh, "global_position", to, flight)
	tw.tween_callback(mesh.queue_free)


## 연기 한 덩이: 커지며 위로 흩어지고 사라진다.
static func _smoke(at: Vector3, parent: Node, size: float, tint: Color) -> void:
	var s := Sprite3D.new()
	s.texture = SMOKE
	s.pixel_size = 0.16 * size
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	s.no_depth_test = true
	s.render_priority = 7
	s.modulate = Color(tint.r, tint.g, tint.b, 0.75)
	parent.add_child(s)
	s.global_position = at
	var tw := s.create_tween().set_parallel()
	tw.tween_property(s, "scale", Vector3.ONE * 2.2, 0.7).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "global_position", at + Vector3.UP * 0.9 + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3)), 0.7)
	tw.tween_property(s, "modulate:a", 0.0, 0.7).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(s.queue_free)
