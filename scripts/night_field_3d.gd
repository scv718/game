extends Node3D

## 성문 앞에 깔린 함정과 기름(night_prep_3d.gd가 부린다). 그림만 있고 충돌이 없어 길 찾기를 막지 않는다.
## - 함정: 밟은 적 하나에게 피해를 주고 살아남으면 느리게 한다. 한 번 쓰면 사라진다. 적 하나는 하룻밤에 한 번만 밟는다.
## - 기름: 습격이 몰려올 때마다 한 번 불이 붙어 띠 안의 적을 1초마다 태운다.
## 적 노드는 붙잡아 두지 않고 매번 격자에서 새로 찾는다. 밟은 적은 instance id로만 기억한다.

const Contact := preload("res://scripts/vfx/skill_contact.gd")
const FireBarrier := preload("res://scripts/vfx/skill_fire_barrier.gd")
const BARRELS := preload("res://assets/production/lowpoly_town/town_barrels.glb")

# ── 조정할 숫자 ──────────────────────────────────────────────
const AHEAD := 50.0             # 성문에서 바깥(서쪽)으로. 40 안쪽은 비스듬한 화면에서 성문 탑에 가려 안 보인다
const TRAP_RADIUS := 9.0        # 함정이 깔리는 둥근 땅
const TRAP_REACH := 2.0         # 이만큼 다가오면 밟은 것
const TRAP_DAMAGE := 30
const TRAP_SLOW := 0.5
const TRAP_SLOW_SECONDS := 3.0
const OIL_SIZE := Vector2(14.0, 18.0)   # 앞뒤, 좌우. 보이는 불과 맞는 곳이 같다
const OIL_FOES := 4             # 이만큼 들어오면 불이 붙는다
const OIL_SECONDS := 12
const OIL_DAMAGE := 20          # 1초마다
const STEP := 0.2

var _pick := ""
var _traps: Array[Vector3] = []   # 남은 함정. 쓴 자리는 INF
var _stepped := {}
var _clock := 0.0
var _wait := 0.0
var _pours := 0
var _burning := 0                 # 남은 초
var _burn_wait := 0.0
var _spikes: MultiMeshInstance3D
var _slick: Node3D


func _ready() -> void:
	set_physics_process(false)


func center() -> Vector3:
	return WorldCoords3D.flatten(WallRampart3D.anchor(get_tree())) + Vector3(-AHEAD, 0, 0)


## 낮에 고른 것을 성문 앞에 보인다. 아침, 취소, 불러오기에서는 이것으로 치운다.
func show_prep(pick: String, traps: int) -> void:
	set_physics_process(false)
	for child in [_spikes, _slick]:
		if child != null:
			child.queue_free()
	_spikes = null
	_slick = null
	_pick = pick
	_traps.clear()
	if pick == "trap":
		_lay_traps(traps)
	elif pick == "oil":
		_lay_oil()


func begin() -> void:
	_stepped.clear()
	_clock = 0.0
	_wait = 0.0
	_pours = 0
	_burning = 0
	set_physics_process(_pick in ["trap", "oil"])


func traps_left() -> int:
	return _traps.filter(func(p): return p != Vector3.INF).size()


func is_burning() -> bool:
	return _burning > 0


func _physics_process(delta: float) -> void:
	_clock += delta
	_wait -= delta
	if _pick == "oil":
		_tick_oil(delta)
	elif _wait <= 0.0:
		_wait = STEP
		_tick_traps()


func _tick_traps() -> void:
	var loud := false
	for foe in EnemyGrid3D.near(get_tree(), center(), TRAP_RADIUS + TRAP_REACH):
		var id: int = foe.get_instance_id()
		if _stepped.has(id):
			continue
		var at: Vector3 = foe.global_position
		for i in _traps.size():
			if WorldCoords3D.distance_xz(_traps[i], at) > TRAP_REACH:
				continue
			_stepped[id] = true
			Contact.burst(self, _traps[i] + Vector3.UP, "steel", 0.8)
			_spikes.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), _traps[i]))
			_traps[i] = Vector3.INF
			foe.take_damage(TRAP_DAMAGE)
			if foe.alive:
				RangedSkills3D._slow(foe, TRAP_SLOW, TRAP_SLOW_SECONDS)
			loud = true
			break
	if loud:
		SoundBank.play(self, "hit_palisade", center())


func _tick_oil(delta: float) -> void:
	if _burning <= 0:
		var spawner := get_tree().get_first_node_in_group("first_encounter_spawner_3d")
		if _wait > 0.0 or spawner == null or _pours >= spawner.SURGE_TIMES.size() or _clock < spawner.SURGE_TIMES[_pours]:
			return
		_wait = STEP
		if _in_oil().size() < OIL_FOES:
			return
		_pours += 1
		_burning = OIL_SECONDS
		_burn_wait = 0.0
		for side in [-0.25, 0.25]:   # 불의 띠 두 줄이 기름 자리를 채운다
			FireBarrier.play(self, center() + Vector3(OIL_SIZE.x * side, 0, 0), Vector3.LEFT, OIL_SIZE.y, OIL_SIZE.x * 0.5, OIL_SECONDS)
		SoundBank.play(self, "skill_fire_wall", center())
	_burn_wait -= delta
	if _burn_wait > 0.0:
		return
	_burn_wait += 1.0
	_burning -= 1
	for foe in _in_oil():
		foe.take_damage(OIL_DAMAGE)


func _in_oil() -> Array:
	var at := center()
	return EnemyGrid3D.near(get_tree(), at, OIL_SIZE.length() * 0.5).filter(func(foe):
		var off: Vector3 = foe.global_position - at
		return absf(off.x) <= OIL_SIZE.x * 0.5 and absf(off.z) <= OIL_SIZE.y * 0.5)


# ── 그림 ─────────────────────────────────────────────────────

func _lay_traps(count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_spikes = MultiMeshInstance3D.new()
	_spikes.multimesh = MultiMesh.new()
	_spikes.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_spikes.multimesh.mesh = _spike_mesh()
	_spikes.multimesh.instance_count = count
	add_child(_spikes)
	var middle := center()
	for i in count:   # 해바라기 씨처럼 고르게
		var spot := middle + Vector3.RIGHT.rotated(Vector3.UP, i * 2.39996) * TRAP_RADIUS * sqrt((i + 0.5) / count)
		_traps.append(spot)
		_spikes.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), spot))


## 바닥 판 위에 비스듬히 박은 뾰족한 말뚝 다섯.
static func _spike_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.28
	cone.height = 2.6
	cone.radial_segments = 5
	cone.rings = 1
	for i in 5:
		var out := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 4.0) if i < 4 else Vector3.ZERO
		st.append_from(cone, 0, Transform3D(Basis(Vector3.UP.cross(out).normalized(), 0.45) if i < 4 else Basis(), out * 0.95 + Vector3.UP * 1.15))
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color("d8b27c")
	wood.emission_enabled = true          # 밤에도 자리가 보이게
	wood.emission = Color("d8b27c")
	wood.emission_energy_multiplier = 0.25
	wood.roughness = 0.9
	st.set_material(wood)
	return st.commit()


func _lay_oil() -> void:
	_slick = Node3D.new()
	add_child(_slick)
	_slick.global_position = center()
	var pool := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = OIL_SIZE
	pool.mesh = plane
	pool.position.y = 0.14
	var fade := GradientTexture2D.new()
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(0.5, 0.5)
	fade.fill_to = Vector2(1.0, 0.5)
	fade.gradient = Gradient.new()
	fade.gradient.set_color(0, Color(0.05, 0.035, 0.03, 0.92))
	fade.gradient.set_color(1, Color(0.05, 0.035, 0.03, 0.0))
	fade.gradient.add_point(0.8, Color(0.05, 0.035, 0.03, 0.85))
	var oil := StandardMaterial3D.new()
	oil.albedo_texture = fade
	oil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	oil.metallic = 0.5
	oil.roughness = 0.18
	pool.material_override = oil
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_slick.add_child(pool)
	for side in [-1.0, 1.0]:
		var barrels := BARRELS.instantiate() as Node3D
		barrels.position = Vector3(OIL_SIZE.x * 0.4, 0, side * (OIL_SIZE.y * 0.5 + 1.5))
		barrels.scale = Vector3.ONE * 2.2
		_slick.add_child(barrels)
