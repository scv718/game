extends Node3D

## 라이트닝 체인(2026-12-25, D:/game-art/hero-skills-20261224/CHAIN.md): 한 명씩 튀는 굵은 번개.
## 지팡이에 번개가 모임 → 첫 줄기가 꽂히고 몸이 하얗게 번쩍 → HOP마다 다음 적으로 튐(방금 줄기만 희고 굵다, 앞 줄기는 보라로 식음)
## → 맞은 자리마다 그을음과 감전 불꽃. 피해는 시전 순간 그대로이고 여기서는 보이는 것만 다룬다.
## 모든 그림이 지난 시간 _t만의 함수라 일시정지·배속을 그대로 따르고, 전투 난수를 쓰지 않는다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const SHADER := preload("res://shaders/skill_chain.gdshader")
const GROUND := preload("res://shaders/skill_chain_ground.gdshader")
const SHOCK := preload("res://shaders/skill_chain_shock.gdshader")
const BOLTS := preload("res://assets/vfx/chain/bolts.png")
const MARKS := preload("res://assets/vfx/chain/ground.png")
const NOISE := preload("res://assets/vfx/pro/noise_flow.png")
const Y := Vector3.UP
const HOP := 0.06          # 적에서 적으로 보이는 간격(전과 같음)
const STRIKE := 0.042      # 이 시간마다 번개 모양이 바뀐다
const COOL := 0.12         # 줄기가 식는 빠르기
const BOLT_LIFE := 0.5
const MARK_LIFE := 2.2
const SPARKS := 9
const GATHER := 0.34       # 지팡이에 모이기 시작하는 때(발사 전 초)
# 그림 칸(skill_chain.gdshader): 0~3 긴 줄기, 4~19 짧은 줄기, 20~27 방사 터짐, 28~35 몸 감김
const FLASH := -1.0
const SPARK := -2.0

var _t := 0.0
var _view: Basis
var _from: Vector3
var _caster: WeakRef
var _hits: Array[Dictionary] = []   # {at, foot, ref, start, skin}
var _air: Batch
var _floor: Batch
var _lights: Array[OmniLight3D] = []
var _end := 0.0


## 재질·판 모양은 모든 시전이 나눠 쓴다.
class Kit:
	static var _mats := {}
	static var _strip: ArrayMesh
	static var warmed := false

	static func material(ground: bool) -> ShaderMaterial:
		if not _mats.has(ground):
			var m := ShaderMaterial.new()
			m.shader = GROUND if ground else SHADER
			m.render_priority = 9 if ground else 14   # 바닥은 적 공격 예고(11) 아래
			m.set_shader_parameter(&"atlas", MARKS if ground else BOLTS)
			m.set_shader_parameter(&"noise", NOISE)
			_mats[ground] = m
		return _mats[ground]

	## 몸에 덧씌우는 전기.
	static func skin() -> ShaderMaterial:
		if not _mats.has("skin"):
			var m := ShaderMaterial.new()
			m.shader = SHOCK
			_mats["skin"] = m
		return _mats["skin"]

	## 가로 0~1, 세로 -0.5~0.5. 가로를 나눠 줄기가 휘어질 수 있다.
	static func plane() -> ArrayMesh:
		if _strip == null:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
			for i in 13:
				for v in [1.0, 0.0]:
					st.set_uv(Vector2(i / 12.0, v))
					st.add_vertex(Vector3(i / 12.0, 0.5 - v, 0.0))
			_strip = st.commit()
		return _strip

	static func rnd(a: float, b: float) -> float:
		return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0)


## 같은 재질의 판 여러 장을 한 번에 그린다.
class Batch extends MultiMeshInstance3D:
	var n := 0
	var data := PackedFloat32Array()

	func _init(mat: Material, cap: int, bounds: AABB) -> void:
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.use_custom_data = true
		multimesh.mesh = Kit.plane()
		multimesh.instance_count = cap
		multimesh.visible_instance_count = 0
		data.resize(cap * 20)
		material_override = mat
		custom_aabb = bounds
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	## x는 판의 왼쪽 끝 → 오른쪽 끝, o는 왼쪽 끝 가운데.
	func put(o: Vector3, x: Vector3, y: Vector3, z: Vector3, tint: Color, custom: Color) -> void:
		var i := n * 20
		if i >= data.size():
			return
		n += 1
		data[i] = x.x; data[i + 1] = y.x; data[i + 2] = z.x; data[i + 3] = o.x
		data[i + 4] = x.y; data[i + 5] = y.y; data[i + 6] = z.y; data[i + 7] = o.y
		data[i + 8] = x.z; data[i + 9] = y.z; data[i + 10] = z.z; data[i + 11] = o.z
		data[i + 12] = tint.r; data[i + 13] = tint.g; data[i + 14] = tint.b; data[i + 15] = tint.a
		data[i + 16] = custom.r; data[i + 17] = custom.g; data[i + 18] = custom.b; data[i + 19] = custom.a

	## 카메라를 보는 네모 칸(turn: 도는 각, size: 한 변).
	func card(at: Vector3, view: Basis, size: float, turn: float, cell: float, heat: float, bright: float, seed_v: float, glow := 1.0, grow := 2.0) -> void:
		var x := (view.x * cos(turn) + view.y * sin(turn)) * size
		var y := (view.y * cos(turn) - view.x * sin(turn)) * size
		put(at - x * 0.5, x, y, view.z, Color(0.0, seed_v, glow, 0.0), Color(cell, heat, grow, bright))

	func flush() -> void:
		multimesh.buffer = data
		multimesh.visible_instance_count = n
		n = 0


## 지팡이 끝에 번개가 모이는 준비. 발사하거나 취소하면 바로 사라진다.
class Gather extends Node3D:
	var model: Node3D
	var small := 1.0   # 전격탄은 기본 기술이라 작게 모은다
	var _batch: Batch
	var _light := OmniLight3D.new()

	func _ready() -> void:
		top_level = true
		global_transform = Transform3D.IDENTITY
		_batch = Batch.new(Kit.material(false), 24, AABB(model.global_position - Vector3.ONE * 14.0, Vector3.ONE * 28.0))
		add_child(_batch)
		_light.light_color = Color("a9a2ff")
		_light.omni_range = 7.0
		_light.light_energy = 0.0
		add_child(_light)
		add_to_group(&"skill_vfx_3d")
		RenderingServer.frame_pre_draw.connect(_draw)

	func _exit_tree() -> void:
		if RenderingServer.frame_pre_draw.is_connected(_draw):
			RenderingServer.frame_pre_draw.disconnect(_draw)

	func _process(_delta: float) -> void:
		if not is_instance_valid(model) or model.time_to_release() <= 0.0 or (model.has_method("has_focus_target") and not model.has_focus_target()):
			hide()
			queue_free()

	## 뼈가 움직인 뒤 같은 프레임의 지팡이 끝을 따른다.
	func _draw() -> void:
		if not is_instance_valid(model) or not model.is_inside_tree():
			return
		var lead: float = model.time_to_release()
		var p := clampf(1.0 - lead / GATHER, 0.0, 1.0)
		var view := Geo.view(model)
		var tip: Vector3 = (model.focus_position() if model.has_method("focus_position") else Contact.tip(model)) + view.z * 1.4
		var roll := floori(lead / STRIKE)
		var s := float(model.get_instance_id() % 97)
		_batch.card(tip, view, lerpf(1.2, 3.6, p * p) * small, 0.0, FLASH, 0.3 + 0.7 * p, 0.35 + 0.75 * p, Kit.rnd(s, roll))
		for i in 2:   # 가지는 밖에서 안으로 줄어들며 밝아진다
			_batch.card(tip, view, lerpf(5.6, 3.2, p) * (1.0 - 0.3 * i) * small, TAU * Kit.rnd(s + i, roll), 20.0 + floorf(8.0 * Kit.rnd(s + 3.0 + i, roll)), 0.25 + 0.6 * p, smoothstep(0.0, 0.3, p), Kit.rnd(s, roll + 1), 0.7)
		for i in 10:   # 둘레의 불꽃이 끝으로 빨려 든다
			var life := fposmod(p * 2.2 + Kit.rnd(s, i), 1.0)
			var a := TAU * Kit.rnd(s + 7.0, i) + p * 2.0
			var out := view.x * cos(a) + view.y * sin(a)
			var far := lerpf(3.4, 0.4, life * life) * small
			var side := out.cross(view.z)
			var tail := out * -(0.5 + 0.9 * life)
			_batch.put(tip + out * far, tail, side * 0.34, view.z, Color(0.0, 0.0, 0.8, 0.0), Color(SPARK, 0.35 + 0.6 * life, 2.0, smoothstep(0.0, 0.35, life) * smoothstep(0.0, 0.2, p)))
		_batch.flush()
		_light.global_position = tip
		_light.light_energy = 1.7 * p * p * (0.75 + 0.5 * Kit.rnd(s, roll))


## 다음 발사에 라이트닝 체인이 나갈 용병이면 지팡이에 번개를 모은다. 모으는 중이면 true.
static func gather(actor: MercenaryActor3D, lead: float) -> bool:
	var model := actor._model3d
	if model.has_node(^"ChainGather"):
		return true
	if lead > GATHER or ElementSkills3D.PRO.legacy or model.get("weapon_hand") == null:
		return false
	var def := next_skill(actor, lead)
	if def.get("kind") != "chain" and def.get("proj") != "bolt_lightning":
		return false
	var g := Gather.new()
	g.name = &"ChainGather"
	g.model = model
	g.small = 1.0 if def.get("kind") == "chain" else 0.6
	model.add_child(g)
	return true


## lead초 뒤 발사 때 나갈 기술의 정의(없으면 빈 사전)
static func next_skill(actor: MercenaryActor3D, lead: float) -> Dictionary:
	var slots := actor._ground_skill_slots()
	for i in range(slots.size() - 1, -1, -1):   # 시전과 같은 순서: 높은 칸부터
		if slots[i].def.get("kind", "") not in ["passive", "trigger"] and float(actor._skill_cds.get(slots[i].id, 0.0)) <= lead:
			return slots[i].def
	return {}


static func play(parent: Node, from: Vector3, targets: Array, caster: Node3D = null) -> void:
	if targets.is_empty():
		return
	var fx := new()
	fx.name = &"ChainLightning"
	fx._from = from
	fx._caster = weakref(caster) if caster != null else null
	fx._view = Geo.view(parent)
	var box := AABB(from, Vector3.ZERO)
	for e: Node3D in targets:
		var at := Contact.impact(e, 3.0, 1.38)
		box = box.expand(at)
		fx._hits.append({"at": at, "foot": e.global_position, "ref": weakref(e), "start": e.global_position, "skin": _skins(e)})
	parent.add_child(fx)
	fx.top_level = true
	fx.global_transform = Transform3D.IDENTITY
	fx.add_to_group(&"skill_vfx_3d")
	fx._end = (targets.size() - 1) * HOP + MARK_LIFE
	box = box.grow(9.0)
	fx._floor = Batch.new(Kit.material(true), targets.size() * 3, box)
	fx._air = Batch.new(Kit.material(false), 10 + targets.size() * (10 + SPARKS), box)
	fx.add_child(fx._floor)
	fx.add_child(fx._air)
	for i in mini(targets.size(), 2):   # 두 등이 번갈아 다음 적으로 옮겨 간다
		var l := OmniLight3D.new()
		l.light_color = Color("a8b4ff")
		l.omni_range = 10.0
		l.omni_attenuation = 1.2
		l.light_energy = 0.0
		fx.add_child(l)
		fx._lights.append(l)
	if not Kit.warmed:   # ElementSkills3D.warm_up의 표적에는 몸이 없다 → 안 보이게 작은 상자로 번쩍임 셰이더를 미리 만든다
		Kit.warmed = true
		var box_mesh := MeshInstance3D.new()
		box_mesh.mesh = BoxMesh.new()
		box_mesh.scale = Vector3.ONE * 0.001
		box_mesh.material_overlay = Kit.skin()
		fx.add_child(box_mesh)
		box_mesh.global_position = fx._hits[0].at
	fx._process(1.0 / 120.0)


## 번쩍일 그림들. 다른 덧씌움을 이미 쓰는 메시는 건드리지 않는다.
static func _skins(e: Node3D) -> Array:
	var out := []
	var body := e.get("_visual") as Node3D
	if body != null:
		for m: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			if m.is_visible_in_tree() and (m.material_overlay == null or m.material_overlay == Kit.skin()):
				out.append(weakref(m))
	return out


func _exit_tree() -> void:
	for h in _hits:
		_shock(h, 0.0)


func _shock(h: Dictionary, level: float) -> void:
	for ref: WeakRef in h.skin:
		var m := ref.get_ref() as MeshInstance3D
		if m == null:
			continue
		if level > 0.0:
			m.material_overlay = Kit.skin()
			m.set_instance_shader_parameter(&"shock", level)
		elif m.material_overlay == Kit.skin():
			m.material_overlay = null
	if level <= 0.0:
		h.skin = []


func _process(delta: float) -> void:
	_t += delta
	if _t >= _end:
		queue_free()
		return
	_view = Geo.view(self)
	var who := _caster.get_ref() as Node3D if _caster != null else null
	if who != null and who.is_inside_tree():
		_from = Contact.source(who, _from, Vector3.ZERO)
	for h in _hits:   # 걷는 적을 따라간다. 사라지면 마지막 자리에 남는다.
		var e := h.ref.get_ref() as Node3D
		if e != null and e.is_inside_tree():
			h.at += e.global_position - h.start
			h.start = e.global_position
	_staff()
	var from := _from
	for i in _hits.size():
		var age := _t - i * HOP
		if age < 0.0:
			break
		_hit(i, _hits[i], age - 0.016)
	for i in _hits.size():   # 줄기는 늘 터짐과 몸 감김 위에, 방금 튄 것이 맨 위
		var age := _t - i * HOP
		if age >= 0.0 and age < BOLT_LIFE:
			_bolt(i, from, _hits[i].at, age)
		from = _hits[i].at
	_air.flush()
	_floor.flush()
	for k in _lights.size():
		var i := mini(_hits.size() - 1, floori(_t / HOP))
		i -= posmod(i - k, 2)
		if i >= 0:
			var a := _t - i * HOP
			_lights[k].global_position = _hits[i].at + Y * 0.6
			_lights[k].light_energy = 2.6 * smoothstep(0.0, 0.02, a) * exp(-a / 0.1)


## 지팡이 끝: 쏘는 순간 터지고, 번개가 다 튈 때까지 잔불이 남는다.
func _staff() -> void:
	var hold := (_hits.size() - 1) * HOP + 0.14
	if _t > hold:
		return
	var at := _from + _view.z * 1.4
	var roll := floorf(_t / STRIKE)
	var heat := maxf(exp(-_t / 0.07), 0.45 * (1.0 - _t / hold))
	_air.card(at, _view, 1.6 + 1.6 * heat, 0.0, FLASH, heat, 0.3 + 0.7 * heat, Kit.rnd(3.0, roll), 0.7)
	_air.card(at, _view, 2.6 + 2.2 * heat, TAU * Kit.rnd(5.0, roll), 20.0 + floorf(8.0 * Kit.rnd(9.0, roll)), 0.85 * heat, 1.0, Kit.rnd(4.0, roll), 0.6)


## 줄기 하나. 다음 적으로 튈 때까지는 희고 굵고, 그 뒤로 보라 실이 되어 끊어진다.
func _bolt(i: int, a: Vector3, b: Vector3, age: float) -> void:
	var span := b - a
	var length := span.length()
	if length < 0.05:
		return
	var last := i == _hits.size() - 1
	var hold := HOP + (0.05 if last else 0.0)
	var heat := 1.0 if age < hold else exp(-(age - hold) / COOL)
	var roll := floorf(age / STRIKE)
	var side := _view.z.cross(span).normalized()
	if side.y < 0.0:
		side = -side   # 휘어짐은 늘 화면 위쪽: 머리 위로 튀어 넘는다
	var long := length > 7.0
	var tall := clampf(length * 0.36, 3.0, 4.6) if long else clampf(length * 0.9, 2.8, 4.2)
	var grow := minf(age / 0.03, 1.0) * 1.08
	var fade := 1.0 - smoothstep(BOLT_LIFE * 0.6, BOLT_LIFE, age)
	var x := span / 0.88
	var lift := _view.z * 1.6
	for k in (3 if heat > 0.6 else (2 if heat > 0.2 else 1)):
		var seed_v := Kit.rnd(i * 7.0 + k * 3.0, roll)
		var cell := floorf(seed_v * 3.999) if long else 4.0 + floorf(seed_v * 15.999)
		var high: float = tall * [1.0, 0.8, 1.25][k] * lerpf(0.7, 1.0, heat)
		var bow: float = length * (0.10 if long else 0.15) / high * (0.6 + 0.8 * Kit.rnd(i, roll)) * [1.0, 0.85, 1.12][k]
		_air.put(a - x * 0.06 + lift, x, side * high, _view.z, Color(bow, seed_v, 1.0 if k == 0 else 0.4, float(Kit.rnd(k + 2.0, roll + i) > 0.5)),
				Color(cell, heat * [1.0, 0.55, 0.4][k], grow, fade * [1.0, 0.8, 0.7][k]))


func _hit(i: int, h: Dictionary, age: float) -> void:
	if age < 0.0:
		return
	var s := i * 13.0 + 1.0
	var roll := floorf(age / 0.05)
	var at: Vector3 = h.at + _view.z * 1.8
	var blink := Kit.rnd(s, roll)
	# 몸: 3장 하얗게 → 전기가 타고 흐름 → 드문드문 지직
	var shock := 0.9 if age < 0.04 else 0.6 * exp(-(age - 0.04) / 0.22) * (0.6 + 0.6 * blink)
	if not h.skin.is_empty():
		_shock(h, shock if age < 0.75 else 0.0)
	# 맞는 순간의 불덩이와 사방으로 뻗는 번개
	if age < 0.08:
		_air.card(at, _view, lerpf(3.8, 2.2, age / 0.08), 0.0, FLASH, 1.0 - age * 6.0, 1.0 - age * 9.0, Kit.rnd(s, 2.0), 0.7)
	if age < 0.2:
		_air.card(at, _view, lerpf(6.6, 5.0, age / 0.2), TAU * blink, 20.0 + floorf(8.0 * Kit.rnd(s + 2.0, roll)), 0.8 * exp(-age / 0.08), 1.0 - smoothstep(0.12, 0.2, age), blink, 0.45, age / 0.02)
	# 몸에 감긴 전기: 모양이 바뀌며 식는다. 그 뒤로는 가끔씩만 튄다.
	var late := age > 0.42
	if age > 0.03 and age < 1.25 and (not late or blink > 0.72):
		var heat := 0.42 if late else 0.5 * exp(-age / 0.3)
		_air.card(at - _view.y * 0.5 + (_view.x * (blink - 0.85) * 5.0 if late else Vector3.ZERO), _view, 3.4 if late else 5.6, 0.0,
				(20.0 if late else 28.0) + floorf(8.0 * Kit.rnd(s + 5.0, roll)), heat, 0.8 - 0.5 * smoothstep(0.7, 1.25, age), blink, 0.55)
	for k in SPARKS:
		_spark(at, h.foot, s + k * 1.7, k, age)
	# 바닥: 비친 빛, 번개 모양으로 달아오른 금, 그을음
	var up := Y * 0.22
	var shine := smoothstep(0.0, 0.02, age) * (exp(-age / 0.11) + 0.16 * exp(-age / 0.5) * blink)
	if shine > 0.01:
		_mark(h.foot + up, 13.0, 0.0, Color(1.0, Kit.rnd(s, 1.0), 0.0), Color(-1.0, 0.0, 0.0, shine * 0.6))
	var out := smoothstep(0.55, 1.0, age / MARK_LIFE)
	_mark(h.foot + up * 1.1, 8.4, TAU * Kit.rnd(s, 3.0), Color(minf(age / 0.06, 1.0) * 1.12, Kit.rnd(s, 4.0), 0.0),
			Color(float(i % 4), exp(-age / 0.6) * (0.75 + 0.25 * blink), 1.0 - out, 0.0))


func _mark(at: Vector3, size: float, turn: float, tint: Color, custom: Color) -> void:
	var x := Vector3(cos(turn), 0.0, sin(turn)) * size
	_floor.put(at - x * 0.5, x, Vector3(-sin(turn), 0.0, cos(turn)) * size, Y, tint, custom)


## 튀어 나가 땅에 한 번 튕기는 불꽃.
func _spark(at: Vector3, foot: Vector3, s: float, k: int, age: float) -> void:
	var life := 0.28 + 0.5 * Kit.rnd(s, 8.0)
	if age >= life:
		return
	var a := TAU * (k + Kit.rnd(s, 9.0)) / SPARKS
	var speed := 7.0 + 13.0 * Kit.rnd(s, 10.0)
	var v := Vector3(cos(a) * speed, 3.0 + 9.0 * Kit.rnd(s, 11.0), sin(a) * speed)
	var p := _fly(at, foot.y, v, age)
	var q := _fly(at, foot.y, v, maxf(age - 0.06, 0.0))
	var x := p - q
	x -= _view.z * x.dot(_view.z)
	if x.length_squared() < 0.0001:
		return
	x = x.normalized() * maxf(x.length(), 0.6)
	var heat := 1.0 - age / life
	_air.put(p - x, x, _view.z.cross(x).normalized() * (0.16 + 0.14 * Kit.rnd(s, 12.0)), _view.z, Color(0.0, 0.0, 0.7, 0.0), Color(SPARK, 0.25 + 0.75 * heat, 2.0, smoothstep(0.0, 0.25, heat)))


func _fly(at: Vector3, floor_y: float, v: Vector3, t: float) -> Vector3:
	var drag := (1.0 - exp(-3.0 * t)) / 3.0
	var y := at.y + v.y * drag - 16.0 * t * t
	if y < floor_y + 0.25:
		y = floor_y + 0.25 + (floor_y + 0.25 - y) * 0.3
	return Vector3(at.x + v.x * drag, y, at.z + v.z * drag)
