extends Node3D

## 룬 상태 표시: 유닛에 붙어 RuneCombat3D의 상태값(rune_state)을 읽고, 걸려 있는 동안만 그린다.
## 돌·얼음·진흙은 불투명한 덩어리, 김·모래·열기·물방울은 스킬 획(skill_geometry)이다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const O := Vector3.ZERO
const KINDS := ["shell", "stone", "veil", "blind", "ice", "root", "chill", "heat", "frost", "clay", "lift", "down", "iceroot", "crack", "sink", "glass"]
## 몸 자체를 올리거나 내리는 상태(키에 대한 비율).
const SHIFT := {"lift": 0.42, "sink": -0.32, "down": -0.3}

var state := {}
var height := 6.0
var _parts := {}
var _clock := 0.0
var _faded: Array = []
static var _shapes := {}


func _process(delta: float) -> void:
	if get_parent().get("alive") == false:
		queue_free()
		return
	_clock += delta
	for kind in KINDS:
		var level := _level(kind)
		if level > 0 and not _parts.has(kind):
			_parts[kind] = call("_make_" + kind)
			add_child(_parts[kind])
			_parts[kind].set_meta("born", _clock)
		elif level == 0 and _parts.has(kind):
			_end(kind)
		if _parts.has(kind):
			_move(kind, _parts[kind], level)
	_shift(delta)


## 떠오르거나 잠긴 몸. 판정 자리는 그대로 두고 그림만 옮긴다.
var _body: Node3D
var _base_y := 0.0
var _offset := 0.0


func _shift(delta: float) -> void:
	var goal := 0.0
	for kind in SHIFT:
		if _parts.has(kind):
			goal = float(SHIFT[kind]) * height
	if goal == 0.0 and _offset == 0.0:
		return
	if not is_instance_valid(_body):
		var owner_node := get_parent()
		for key in ["_monster_model", "_model3d"]:
			if owner_node.get(key) is Node3D:
				_body = owner_node.get(key)
		if _body == null and owner_node.get_script() == null:   # 던전 무대의 배우
			_body = owner_node.get_child(0) as Node3D
		if _body == null:
			return
		_base_y = _body.position.y
	_offset = move_toward(_offset, goal, delta * height * 2.6)
	_body.position.y = _base_y + _offset


## 0이면 안 걸림. 쌓이는 것(heat·frost)은 쌓인 수.
func _level(kind: String) -> int:
	if kind in ["heat", "frost"]:
		var most := 0
		for key: String in state:
			if key.begins_with(kind + "@") and not key.ends_with("_left"):
				most = maxi(most, int(state[key]))
		return most
	if kind == "chill" and state.has("snow"):
		return 0   # 눈보라가 이미 보인다
	return 1 if state.has(kind) else 0


func _end(kind: String) -> void:
	_parts[kind].queue_free()
	_parts.erase(kind)
	if kind == "veil":
		_fade(0.0)
	elif kind in ["shell", "ice", "iceroot"]:   # 깨져 흩어진다
		Contact.burst(get_parent().get_parent(), global_position + Y * height * (0.15 if kind == "iceroot" else 0.45), "earth" if kind == "shell" else "ice", 1.0)


func _exit_tree() -> void:
	_fade(0.0)
	if is_instance_valid(_body):
		_body.position.y = _base_y


## 안개 동안 몸을 비치게 한다.
func _fade(amount: float) -> void:
	if amount > 0.0 and _faded.is_empty():
		_faded = get_parent().find_children("*", "MeshInstance3D", true, false).filter(func(n): return not n.is_in_group("skill_vfx_3d") and not is_ancestor_of(n))
	for mesh in _faded:
		if is_instance_valid(mesh):
			mesh.transparency = amount
	if amount == 0.0:
		_faded.clear()


func _move(kind: String, part: Node3D, level: int) -> void:
	var age: float = _clock - float(part.get_meta("born"))
	var grow := minf(1.0, age / 0.18)
	match kind:
		"shell":
			part.rotation.y = _clock * 1.1
			part.position.y = height * 0.42 + sin(_clock * 2.0) * 0.12
			part.scale = Vector3.ONE * grow
		"stone", "ice", "root", "clay", "iceroot", "down", "sink":
			part.scale = Vector3(1.0, grow, 1.0)
			if kind != "stone":
				_ahead(part)
		"frost":
			_ahead(part)
			for i in part.get_child_count():
				part.get_child(i).visible = i < level * 3
		"veil":
			part.global_basis = Geo.view(self).scaled(Vector3.ONE * height / 6.0)
			part.set_instance_shader_parameter(&"phase", fposmod(_clock / 1.5, 1.0))
			_fade(0.55)
		"lift":
			part.rotation.y = -_clock * 9.0
			part.scale = Vector3(1.0, grow, 1.0) * height / 6.0
		"glass", "crack":
			part.global_basis = Geo.view(self).scaled(Vector3.ONE * height / 6.0 * (0.7 + 0.3 * grow))
			part.global_position = global_position + Y * height * 0.5 + Geo.view(self).z * _wide() * 1.2
		"heat":
			part.global_basis = Geo.view(self).scaled(Vector3.ONE * height / 6.0 * (0.55 + 0.16 * level))
			part.set_instance_shader_parameter(&"phase", fposmod(_clock / 0.8, 1.0))
			part.set_instance_shader_parameter(&"opacity", 0.3 + 0.16 * level)
		"blind":
			part.rotation.y = -_clock * 7.0
		"chill":
			part.global_basis = Geo.flat(Geo.view(self).x).scaled(Vector3.ONE * height / 6.0)   # 물방울은 납작해서 카메라를 봐야 보인다
			_ahead(part)
			part.set_instance_shader_parameter(&"phase", fposmod(_clock / 0.9, 1.0))


## 화면 자리는 그대로 두고 카메라 쪽으로 당긴다. 덩치 큰 적의 몸에 얼음과 진흙이 묻히지 않는다.
func _ahead(part: Node3D) -> void:
	part.global_position = global_position + Geo.view(self).z * _wide() * 1.3


static func _solid(color: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m


## 모난 덩어리. sides각 기둥이고 top이 0이면 뾰족하다.
static func _chunk(root: Node3D, key: String, color: Color, radius: float, tall: float, top: float, sides: int, at: Vector3, tilt: Vector3, glow := 0.0) -> void:
	if not _shapes.has(key):
		var mesh := CylinderMesh.new()
		mesh.radial_segments = sides
		mesh.rings = 1
		mesh.bottom_radius = 1.0
		mesh.top_radius = top
		mesh.height = 1.0
		mesh.material = _solid(color, glow)
		_shapes[key] = mesh
	var piece := MeshInstance3D.new()
	piece.mesh = _shapes[key]
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(piece)
	piece.position = at
	piece.rotation = tilt
	piece.scale = Vector3(radius, tall, radius * 0.75)


static func _around(i: int, count: int, radius: float) -> Vector3:
	var a := TAU * i / count + 0.4
	return Vector3(cos(a), 0, sin(a)) * radius


func _wide() -> float:
	return clampf(height * 0.36, 1.6, 4.2)


func _make_shell() -> Node3D:
	var root := Node3D.new()
	for i in 6:
		_chunk(root, "shell%d" % (i % 2), Color("c99a4e") if i % 2 else Color("8d6a3c"), 0.62, 1.25, 0.62, 5,
				_around(i, 6, _wide() * 1.15) + Y * (0.7 if i % 2 else -0.6), Vector3(0.4 * i, i, 0.5), 0.25)
	return root


func _make_stone() -> Node3D:
	var root := Node3D.new()
	for i in 7:
		var at := _around(i, 7, _wide() * 0.95)
		var tall := height * (0.34 if i % 2 else 0.22)
		_chunk(root, "stone%d" % (i % 2), Color("a7a39a") if i % 2 else Color("7c7a78"), 0.72, tall, 0.55, 4,
				at + Y * tall * 0.45, Vector3(at.z * 0.12, i, -at.x * 0.12))
	return root


func _make_ice() -> Node3D:
	var root := Node3D.new()
	for i in 9:
		var at := _around(i, 9, _wide() * 0.72)
		var tall := height * (0.95 if i % 3 == 0 else 0.6)
		_chunk(root, "ice%d" % (i % 2), Color("9fe6ff") if i % 2 else Color("5fb4f0"), 0.62, tall, 0.0, 5,
				at + Y * tall * 0.46, Vector3(at.z * 0.13, i, -at.x * 0.13), 0.55)
	return root


func _make_frost() -> Node3D:
	var root := Node3D.new()
	for i in 6:
		var at := _around(i * 2 + i / 3, 7, _wide() * 0.8)
		_chunk(root, "ice1", Color("9fe6ff"), 0.36, height * 0.26, 0.0, 5, at + Y * height * 0.12, Vector3(at.z * 0.18, i, -at.x * 0.18), 0.55)
	return root


func _make_root() -> Node3D:
	var root := Node3D.new()
	for i in 8:
		var at := _around(i, 8, _wide() * (0.85 if i % 2 else 0.5))
		_chunk(root, "mud%d" % (i % 2), Color("7a5636") if i % 2 else Color("5d4029"), 0.95, 1.1 if i % 2 else 1.7, 0.5, 7,
				at + Y * 0.5, Vector3(at.z * 0.14, i, -at.x * 0.14))
	return root


## 구운 흙 껍질: 붉은 흙판이 몸을 덮는다.
func _make_clay() -> Node3D:
	var root := Node3D.new()
	for i in 12:   # 틈 사이로 몸이 보이는 얇은 판
		var at := _around(i * 5, 12, _wide() * 0.62)
		_chunk(root, "clay%d" % (i % 2), Color("c25a30") if i % 2 else Color("8c3a1e"), 0.6, height * 0.2, 0.7, 5,
				at + Y * height * (0.1 + 0.068 * i), Vector3(at.z * 0.12, i, -at.x * 0.12), 0.35)
	return root


func _make_iceroot() -> Node3D:
	var root := Node3D.new()
	for i in 8:
		var at := _around(i, 8, _wide() * (0.85 if i % 2 else 0.5))
		_chunk(root, "ice%d" % (i % 2), Color("9fe6ff") if i % 2 else Color("5fb4f0"), 0.75, 1.5 if i % 2 else 2.1, 0.15, 5,
				at + Y * 0.7, Vector3(at.z * 0.2, i, -at.x * 0.2), 0.55)
	return root


## 눈사태에 깔림: 몸 아래쪽을 덮은 눈더미.
func _make_down() -> Node3D:
	var root := Node3D.new()
	for i in 9:
		var at := _around(i, 9, _wide() * (0.9 if i % 2 else 0.4))
		_chunk(root, "snow%d" % (i % 2), Color("f4faff") if i % 2 else Color("d3e6f5"), 1.25, 1.5, 0.45, 8, at + Y * 0.7, Vector3(at.z * 0.1, i, -at.x * 0.1), 0.2)
	return root


func _make_sink() -> Node3D:
	var root := Node3D.new()
	for i in 10:
		var at := _around(i, 10, _wide() * 0.95)
		_chunk(root, "mud%d" % (i % 2), Color("7a5636") if i % 2 else Color("5d4029"), 0.8, 0.6, 0.6, 7, at + Y * 0.25, Vector3(at.z * 0.1, i, -at.x * 0.1))
	return root


func _stroke(key: String, draw: Callable) -> MeshInstance3D:
	if not _shapes.has(key):
		var g := Geo.new()
		draw.call(g)
		_shapes[key] = g.bake()
	var mi := MeshInstance3D.new()
	mi.mesh = _shapes[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 6.0
	mi.add_to_group(&"skill_vfx_3d")
	return mi


## 아래 획들은 키 6을 기준으로 그린다.
func _make_veil() -> Node3D:
	return _lift(_stroke("veil", func(g: Geo):
		for i in 16:
			var side := sin(i * 2.4) * 1.5
			g.motion(i / 16.0 - 0.25, 0.5, Y * 2.2 + X * sin(i * 1.7) * 0.7)
			g.glow(Vector3(side, -2.4 + 0.24 * i, 0.4), X * 1.2, Y * 1.5, Color(0.9, 0.95, 1.0, 0.4))
		g.motion()
		g.glow(O, X * 2.7, Y * 3.9, Color(0.82, 0.88, 0.98, 0.5))), 0.5)


func _make_heat() -> Node3D:
	return _lift(_stroke("heat", func(g: Geo):
		g.glow(O, X * 3.6, Y * 4.2, Color("ff6a1e"))
		g.glow(O, X * 2.0, Y * 2.7, Color("fff2cc"))
		for i in 12:
			var side := sin(i * 2.4) * 1.5
			g.motion(i / 12.0 - 0.2, 0.45, Y * 2.4)
			g.shard(Vector3(side, -1.6 + 0.2 * i, 0.5), Vector3(side, -0.6 + 0.2 * i, 0.5), X * 0.14, Color("ffb040"), Color("ffffff"))), 0.5)


func _make_blind() -> Node3D:
	return _lift(_stroke("blind", func(g: Geo):
		for i in 3:
			g.arc(1.5 + 0.22 * i, 0.3, i * TAU / 3.0, 4.2, Color("d29a45"), Color("fff0c4"), 0.25, -1.0, 0.45 * (i - 1))
		for i in 12:
			var a := 2.4 * i
			var d := X * cos(a) + Z * sin(a)
			g.shard(d * 2.1 + Y * 0.6 * sin(i), d * 2.1 + d.cross(Y) * 0.5 + Y * 0.6 * sin(i), Y * 0.09, Color("c98f3c"), Color("ffe3a4"))), 0.8)


func _make_chill() -> Node3D:
	return _lift(_stroke("chill", func(g: Geo):
		for i in 10:
			var a := 2.4 * i
			var at := (X * cos(a) + Z * sin(a)) * 1.9 + Y * (5.0 + 0.8 * sin(i * 1.7))
			g.motion(i / 10.0 - 0.35, 0.65, -Y * 3.0, 0.8)
			g.glow(at, X * 0.5, Y * 0.7, Color("5fc0ff"))
			g.shard(at - Y * 0.45, at + Y * 0.75, X * 0.24, Color("2a8cff"), Color("f0fbff"), 0.3)
		g.motion()
		g.arc(1.9, 0.2, 0.0, TAU, Color("3a9bff"), Color("d8f4ff"), 0.0, -1.0, 0.15, false)), 0.0)


func _make_lift() -> Node3D:
	return _stroke("lift", func(g: Geo):
		var p: Array = Contact.COLORS.water
		for i in 4:
			var a := i * TAU / 4.0
			g.arc(2.0, 0.5, a, TAU * 1.1, p[1], p[3], 5.4, 1.5, 0.0, true, 1.2)
			g.arc(2.2, 0.2, a + 0.5, TAU * 0.9, Color("8fe0b8"), p[3], 5.0, 1.7, 0.3, true, 1.2)
		for i in 10:
			var d := _around(i, 10, 2.3)
			g.glow(d + Y * 0.5 * i, X * 0.3, Y * 0.4, p[2]))


## 언 몸에 붉은 금이 간 표시.
func _make_crack() -> Node3D:
	return _stroke("crack", func(g: Geo):
		for i in 5:
			var from := X * (sin(i * 2.4) * 1.1) + Y * (cos(i * 2.4) * 1.5)
			g.glow(from, X * 1.1, Y * 1.1, Color("8fdcff", 0.55))
		for i in 4:
			var last := X * (0.5 - 0.35 * i) + Y * 2.0
			for k in 5:
				var next := last + X * (0.55 if (k + i) % 2 else -0.5) - Y * (0.7 + 0.1 * i)
				g.shard(last, next, (next - last).cross(Z).normalized() * 0.12, Color("d8301a"), Color("ffd07a"))
				last = next)


## 몸 앞의 투명한 막: 비스듬한 판 몇 장의 모서리만 밝다.
func _make_glass() -> Node3D:
	return _stroke("glass", func(g: Geo):
		for i in 6:
			var a := TAU * i / 6.0
			var b := TAU * (i + 1) / 6.0
			var pa := X * cos(a) * 2.2 + Y * sin(a) * 3.0
			var pb := X * cos(b) * 2.2 + Y * sin(b) * 3.0
			var tint := Color("a8f0ee", 0.16 + 0.1 * (i % 2))
			g.quad(O, pa, pb, O, tint, tint, tint, tint)
			g.shard(pa, pb, (pb - pa).cross(Z).normalized() * 0.09, Color("bff8f4", 0.8), Color("ffffff"))
			g.shard(O, pa, pa.cross(Z).normalized() * 0.035, Color("bff8f4", 0.5), Color("ffffff", 0.8)))


func _lift(part: Node3D, share: float) -> Node3D:
	part.scale = Vector3.ONE * height / 6.0
	part.position.y = height * share
	return part
