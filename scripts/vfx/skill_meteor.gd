extends Node3D

const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const STONE := preload("res://shaders/skill_meteor_stone.gdshader")
const WAKE := preload("res://shaders/skill_meteor_wake.gdshader")
const SHROUD := preload("res://shaders/skill_meteor_shroud.gdshader")
const BLAST := preload("res://shaders/skill_meteor_blast.gdshader")
const LAVA := preload("res://shaders/skill_meteor_lava.gdshader")
const BOOM := preload("res://shaders/skill_meteor_boom.gdshader")
# 5차: 블렌더 Mantaflow로 구운 폭발 연속 그림 3가지(8x8, RGB 불빛 + A 그을음). 만든 도구: D:/game-art/hero-skills-20261224/meteor/blender
const BOOM_TEX: Array[String] = ["res://assets/vfx/meteor/boom_0.png", "res://assets/vfx/meteor/boom_1.png", "res://assets/vfx/meteor/boom_2.png"]
const BOOM_SIZE := 2.35       # 판 한 변 / 판정 반지름. 5차 그림: 불 가장자리 = 그림 반폭의 0.8~0.9
const BOOM_FLASH_SIZE := 2.75 # 섬광은 이른 칸(그림 반폭의 0.55~0.83)
const RING_LEN := 0.15
## 7차(검토: 6차 불길은 굵고 끝이 둥글어 물감 튄 자국 같고, 불기둥은 소시지 같고, 폭발이 5차보다 작다): 몸통은 5차의 큰 불덩이로 되돌리고,
## 그 위에 끝이 바늘 같은 가는 불줄기와 어두운 결을 얹는다(_rays, 그림은 D:/game-art/hero-skills-20261224/meteor/tools/make_rays.py로 계산).
## 불기둥 대신 폭발 안에서 치솟는 가는 불티 줄기. 6차의 큰 돌 10개와 0.85초까지 붉게 식는 불은 그대로다.
const RAYS := preload("res://shaders/skill_meteor_rays.gdshader")
const RAYS_TEX := "res://assets/vfx/meteor/rays.png"
const RAYS_LEN := 0.92
## 4차(검토: 불덩어리가 주인공, 터지는 순간이 가장 큰 차이): 판정 원을 꽉 채우는 0.13초 흰 섬광 → 원 안을 채우며 부풀었다
## 0.55초에 걷히는 불구름 → 바닥에 깔려 식어 가는 돌무더기. 별 가시·수정 같은 기둥·흰 네모 입자·검은 연기는 새 방식에서 뺐다.
const FLASH_LEN := 0.13
const CLOUD_LEN := 0.85
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const FIRE := Color("ff5518")
const GOLD := Color("ffb832")
const HOT := Color("fffbd1")
const COAL := Color("522237")
## 2026-12-23 화려함 보강: 떨어지는 동안 바닥이 달아오르고, 충돌에 바깥 충격파·불씨·연기·짧은 흔들림.
## 시험판(SmoothVfx3D)의 충격파·광원·입자 구성을 이 파일의 Geo 메시로 옮겼다. 화면 전체를 덮는 색은 쓰지 않는다.
## 2026-12-23 2차(레퍼런스: 디아블로 3·4 메테오 프레임 분석): 충돌 순간 크기를 판정 범위의 1.5~1.7배로 키우고,
## 불기둥·바위 파편·짙은 연기·불빛 남은 균열(약 3초)·맞은 적이 바깥으로 젖혀지는 반응을 더했다. 피해·범위·시점은 그대로다.
const AFTERMATH := 3.0
const FLASH_TIME := 0.6
const PILLAR_TIME := 0.6
const ROCKS := 10
const RUBBLE := 22
## 2026-12-24 3차(검토: "검은 폴리곤 덩어리", 참고: 로스트아크 소서리스 종말의 날): 울퉁불퉁한 바위(잡음으로 빚은 구) +
## 용암 균열·하얗게 달궈진 앞면 셰이더 + 몸을 감싸는 불길 판 + 떨어지며 흘리는 불씨·돌조각·연기. 충돌은 불기둥을 키우고
## 흰 중심 섬광, 짧은 불 고리 충격파, 더 많은 돌, 가운데 식어 가는 잔해 더미를 더했다. 피해·범위·시점은 그대로다.
const LEAN := 0.34
const EMBER_ENERGY := 2.6
const FLASH_ENERGY := 9.0
const OMEN_ENERGY := 2.4
const RING_TIME := 0.45
const SHAKE := 0.6   # 4차: 0.3은 게임 화면에서 1~2px밖에 안 움직였다
const SHAKE_TIME := 0.4
## 운석 여러 개가 겹쳐 떨어져도 흔들림은 하나만: 앞의 흔들림이 끝나기 전 충돌은 흔들지 않는다.
static var _shake_until_ms := 0

static var _meshes: Dictionary
var _radius: float
var _view: Basis
var _flight: Node3D
var _path: Vector3
var _stone: MeshInstance3D
var _wake: MeshInstance3D
var _sparks: MeshInstance3D
var _shroud: MeshInstance3D
var _shroud_front: MeshInstance3D
var _warning: MeshInstance3D
var _delay: float
var _falling_stone := false   # 공용 explode()와 착탄의 잔광 분리
var _timer: SceneTreeTimer
var _elapsed := 0.0
var _flash: OmniLight3D
var _wave: MeshInstance3D
var _ring: MeshInstance3D
var _heat: MeshInstance3D
var _omen: OmniLight3D
var _pillar: MeshInstance3D
var _ember: OmniLight3D


static func play(parent: Node, center: Vector3, radius: float, delay: float) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion() or radius <= 0.0:
		return
	_ensure_meshes()
	var fx := new()
	fx.name = &"SkillMeteor"
	fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	parent.add_child(fx)
	fx.global_transform = Transform3D(Basis.IDENTITY, center)
	fx._start(radius, delay)


## 6차: 다른 불 스킬도 크기(radius)만 바꿔 부를 수 있는 터짐 — 섬광·불구름·불줄기·불 고리·위로 솟는 불티·큰 돌. 피해는 없다.
static func explode(parent: Node, ground: Vector3, radius: float) -> void:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion() or radius <= 0.0:
		return
	_ensure_meshes()
	var fx := new()
	fx.name = &"SkillExplosion"
	fx.process_mode = Node.PROCESS_MODE_PAUSABLE
	parent.add_child(fx)
	fx.set_process(false)   # 운석 낙하·충격파 갱신(_process)은 쓰지 않는다(넣은 뒤에 꺼야 한다)
	fx.global_transform = Transform3D(Basis.IDENTITY, ground)
	fx._radius = radius
	fx._view = Geo.view(fx)
	var at := ground + Y * 0.17
	fx._boom(at)
	fx._blast(at)
	fx._rays(at)
	fx._throw_rocks(at)
	fx.get_tree().create_timer(CLOUD_LEN + 1.8, false).timeout.connect(fx.queue_free)


static func _ensure_meshes() -> void:
	if _meshes.is_empty():
		_meshes = {
			"stone": _stone_mesh(), "wake": _wake_mesh(), "sparks": _embers(),
			"warning": _circle(false), "wave": _circle(true),
			"impact": _burst(), "debris": _fragments(), "ash": _ash(), "scorch": _scorch(),
			"heat": _heat_disk(), "ring": _outer_ring(), "cinders": _cinders(), "smoke": _smoke(),
			"pillar": _pillar_mesh(), "shroud": _shroud_mesh(false), "shroud_front": _shroud_mesh(true), "blast": _blast_mesh(), "boom0": _boom_mesh(0), "boom1": _boom_mesh(1), "boom2": _boom_mesh(2), "rays": _rays_mesh(), "lava": _lava_mesh(), "fireball": _fireball(), "dome": _dome(), "cracks": _crack_glow(),
		}


func _start(radius: float, delay: float) -> void:
	_falling_stone = true
	_radius = radius
	_view = Geo.view(self)
	_delay = delay
	if delay <= 0.0:
		_strike()
		return
	_warning = Geo.make(self, _meshes.warning, &"MeteorTelegraph", global_position + Y * 0.16,
			Basis.IDENTITY.scaled(Vector3.ONE * radius))
	_heat = Geo.make(self, _meshes.heat, &"MeteorHeat", global_position + Y * 0.12, Basis.IDENTITY.scaled(Vector3.ONE * radius))
	_omen = OmniLight3D.new()
	_omen.light_color = Color("ff6a2a")
	_omen.light_energy = 0.0
	_omen.omni_range = radius * 1.25
	add_child(_omen)
	_omen.position = Y * 1.0
	_flight = Node3D.new()
	add_child(_flight)
	# 3차: 밤 전투 카메라는 거의 수직이라 하늘에서 곧장 내려오면 화면에서 제자리에 커지기만 했다(t4 촬영).
	# 화면 오른쪽 위에서 대각선으로 그어 내려오게 화면 위쪽(땅 위 방향)과 오른쪽으로 비껴 출발한다.
	var screen_up := Vector3(_view.y.x, 0.0, _view.y.z).normalized() if Vector2(_view.y.x, _view.y.z).length() > 0.1 else -Z
	_path = Y * 16.0 + _view.x * 11.0 + screen_up * 12.0
	var axis := Geo.along(-_path.slide(_view.z), _view)
	_flight.basis = axis.scaled(Vector3.ONE * radius * 0.35)
	_stone = Geo.make(_flight, _meshes.stone, &"MeteorCrust", _flight.global_position, _flight.global_basis)
	_wake = Geo.make(_flight, _meshes.wake, &"MeteorWake", _flight.global_position, _flight.global_basis)
	_sparks = Geo.make(_flight, _meshes.sparks, &"MeteorEmbers", _flight.global_position, _flight.global_basis)
	_shroud = Geo.make(_flight, _meshes.shroud, &"MeteorShroud", _flight.global_position, _flight.global_basis)
	_shroud_front = Geo.make(_flight, _meshes.shroud_front, &"MeteorShroudFront", _flight.global_position, _flight.global_basis)
	_shroud_front.set_instance_shader_parameter(&"front", 1.0)
	if not ElementSkills3D.PRO.legacy:
		_sparks.hide()   # 4차: 예전 꼬리 불티 메시의 네모 조각이 흰 네모로 보였다
		_shed_chips(radius, delay)
	_descend(0.0)
	_timer = get_tree().create_timer(delay, false, true)
	_timer.timeout.connect(_strike)


func _process(delta: float) -> void:
	if _timer != null:
		_descend(1.0 - _timer.time_left / _delay)
		return
	_elapsed += delta
	if _elapsed >= AFTERMATH:
		queue_free()
		return
	if is_instance_valid(_ember):
		_ember.light_energy = EMBER_ENERGY * (1.0 - smoothstep(0.4, AFTERMATH, _elapsed))
	if is_instance_valid(_pillar):
		# 불기둥: 0.08초 만에 솟고, 가늘어지며 사라진다.
		var p := _elapsed / PILLAR_TIME
		var h := _radius * (0.3 + 0.7 * smoothstep(0.0, 0.14, p))
		var w := _radius * lerpf(1.0, 0.4, smoothstep(0.1, 1.0, p))
		_pillar.basis = Basis(_view.x * w, _view.y * h, _view.z * _radius)
	if _elapsed >= FLASH_TIME:
		if is_instance_valid(_flash):
			_flash.queue_free()
			_wave.queue_free()
			_ring.queue_free()
		return
	var t := minf(_elapsed / 0.29, 1.0)
	_wave.scale = Vector3.ONE * _radius * (1.0 - 0.88 * (1.0 - t) * (1.0 - t))
	_wave.set_instance_shader_parameter(&"opacity", 1.0 - smoothstep(0.41, 1.0, t))
	_wave.visible = t < 1.0 and ElementSkills3D.PRO.legacy   # 5차: 새 방식은 갈색 판(유리 접시처럼 보임) 대신 _blast 불 고리
	# 바깥 충격파: 판정 범위를 지나 1.35배까지 빠르게 퍼지고 옅어진다.
	var r := minf(_elapsed / RING_TIME, 1.0)
	_ring.scale = Vector3.ONE * _radius * (0.35 + 1.0 * (1.0 - pow(1.0 - r, 3.0)))
	_ring.set_instance_shader_parameter(&"opacity", 1.0 - smoothstep(0.25, 1.0, r))
	_ring.visible = r < 1.0 and ElementSkills3D.PRO.legacy   # 3차: 새 방식도 0.3초만 짧게(끝에 회색 고리로 남지 않게)   # v2(검토: 끝에 남는 큰 회색 고리가 어색함) → 새 방식은 굴러 나가는 흙먼지 덩어리(skill_pro.meteor_impact)
	_flash.light_energy = FLASH_ENERGY * pow(1.0 - smoothstep(0.02, FLASH_TIME, _elapsed), 1.6)


func _descend(t: float) -> void:
	_flight.position = Y * (_radius * 0.295) + _path * (1.0 - t * (0.41 + t * 0.59))
	_stone.basis = Basis(Vector3(0.82, -0.51, 0.34).normalized(), -1.3 + 2.87 * t)
	_wake.scale.x = lerpf(0.55, 0.82, smoothstep(0.0, 0.24, t)) + 0.29 * t
	_wake.set_instance_shader_parameter(&"phase", t)
	_sparks.set_instance_shader_parameter(&"phase", t)
	_shroud.set_instance_shader_parameter(&"phase", t)
	_shroud.scale = Vector3.ONE * lerpf(0.9, 1.15, t)
	_shroud_front.set_instance_shader_parameter(&"phase", t)
	_shroud_front.scale = _shroud.scale
	if not ElementSkills3D.PRO.legacy:
		_wake.scale = Vector3(_wake.scale.x * 2.1, 1.5, 1.0)   # 4차: 불꼬리 2배 길고 굵게
	_warning.set_instance_shader_parameter(&"phase", t)
	_warning.set_instance_shader_parameter(&"opacity", lerpf(0.48, 1.0, smoothstep(0.0, 0.74, t)))
	# 바위가 가까워질수록 떨어질 자리가 달아오른다.
	_heat.set_instance_shader_parameter(&"opacity", 0.75 * t * t)
	_omen.light_energy = OMEN_ENERGY * t * t


func _strike() -> void:
	_timer = null
	if not is_inside_tree() or is_queued_for_deletion() or get_parent().is_queued_for_deletion():
		queue_free()
		return
	if _flight != null:
		_flight.hide()
		_flight.queue_free()
		_warning.hide()
		_warning.queue_free()
		_heat.queue_free()
		_omen.queue_free()
	# 마을 바닥은 0.16~0.2로 고르지 않아, 바닥 자국은 0.23 위에 둔다(이전 0.11은 땅에 묻혀 안 보였다).
	var ground := global_position + Y * 0.17
	var axes := Basis.IDENTITY.scaled(Vector3.ONE * _radius)
	_wave = Geo.make(self, _meshes.wave, &"MeteorShockwave", ground, axes.scaled(Vector3.ONE * 0.12))
	Geo.play(self, _meshes.scorch, &"MeteorScorch", ground + Y * 0.06, axes, AFTERMATH - 0.05, 0.0, 0.6)
	if ElementSkills3D.PRO.legacy:
		Geo.play(self, _meshes.ash, &"MeteorDust", ground, axes, 1.14, 0.02)
	var legacy: bool = ElementSkills3D.PRO.legacy
	var focus := ground + (Y * 0.31 + _view.z * 0.53) * _radius
	if legacy:
		Geo.play(self, _meshes.debris, &"MeteorDebris", ground + _view.z * (_radius * 0.23), axes, 0.81)
		Geo.play(self, _meshes.impact, &"MeteorImpact", focus, _view.scaled(Vector3.ONE * _radius * 1.45), 0.32, 0.0, 0.18)
	else:
		_boom(ground)
		_blast(ground)
		_rays(ground)
	_flash = OmniLight3D.new()
	_flash.light_color = Color("ff913f")
	_flash.light_energy = FLASH_ENERGY
	_flash.omni_range = _radius * 1.6
	add_child(_flash)
	_flash.position = Y * _radius * 0.45
	_ring = Geo.make(self, _meshes.ring, &"MeteorOuterWave", ground + Y * 0.02, axes.scaled(Vector3.ONE * 0.35))
	if legacy:
		Geo.play(self, _meshes.cinders, &"MeteorCinders", ground + Y * 0.1, axes, 1.5)
		Geo.play(self, _meshes.smoke, &"MeteorSmoke", ground + Y * 0.3, _view.scaled(Vector3.ONE * _radius), 1.35, 0.04, 0.42)
		Geo.play(self, _meshes.dome, &"MeteorFlashDome", ground + Y * 0.05, axes, 0.26, 0.0, 0.0)
		Geo.play(self, _meshes.fireball, &"MeteorFireball", focus, _view.scaled(Vector3.ONE * _radius), 0.55, 0.0, 0.3)
	else:
		ElementSkills3D.PRO.flash(self, ground + Y * 2.0, Color(1.0, 0.92, 0.75), 10.0, _radius * 1.3, 0.07, 0.2)
	if legacy:
		Geo.play(self, _meshes.cracks, &"MeteorCrackGlow", ground + Y * 0.075, axes, AFTERMATH - 0.05, 0.0, 0.55)
	else:
		var lava := Geo.make(self, _meshes.lava, &"MeteorLavaGround", ground + Y * 0.32, Basis.IDENTITY.scaled(Vector3.ONE * _radius) * Basis(X, -PI / 2.0))
		var lt := lava.create_tween()
		lt.tween_method(func(a: float) -> void: lava.set_instance_shader_parameter(&"age", a), 0.0, 1.0, AFTERMATH - 0.05)
	if legacy:
		_pillar = Geo.play(self, _meshes.pillar, &"MeteorPillar", ground, _view.scaled(Vector3.ONE * _radius), PILLAR_TIME, 0.0, 0.35)
	_ember = OmniLight3D.new()
	_ember.light_color = Color("ff5a1e")
	_ember.light_energy = EMBER_ENERGY
	_ember.omni_range = _radius * 1.5
	add_child(_ember)
	_ember.position = Y * 0.7
	_throw_rocks(ground)
	if not legacy:
		_rubble(ground)
	_lean_hit(ground)
	if not ElementSkills3D.PRO.legacy:  # 2026-12-24 2묶음: 그림 입자 불덩이·연기·흙먼지·식어 가는 구덩이(부모에 붙여 3초 뒤에도 마저 사라짐)
		ElementSkills3D.PRO.meteor_impact(get_parent(), global_position, _radius)
	# 짧고 묵직하게: 겹쳐도 각 흔들림이 카메라 오프셋을 절대값으로 정해 커지지 않는다.
	if Time.get_ticks_msec() >= _shake_until_ms:
		_shake_until_ms = Time.get_ticks_msec() + int((SHAKE_TIME + 0.05) * 1000)
		ElementSkills3D._shake(self, SHAKE, SHAKE_TIME)


static func _stone_mesh() -> ArrayMesh:
	# 3차: 20면체를 세 번 나눈 구(1280면)를 잡음으로 울퉁불퉁하게 빚고, 몇 군데를 평평하게 깎아 모난 암석 윤곽을 만든다.
	var verts: Array[Vector3] = []
	var faces: Array[Vector3i] = []
	var t := (1.0 + sqrt(5.0)) * 0.5
	for v in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
			Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		verts.append((v as Vector3).normalized())
	for f in [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
			[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]:
		faces.append(Vector3i(f[0], f[1], f[2]))
	for _level in 3:
		var mid := {}
		var next: Array[Vector3i] = []
		for f in faces:
			var m: Array[int] = [0, 0, 0]
			var e: Array[Vector2i] = [Vector2i(f.x, f.y), Vector2i(f.y, f.z), Vector2i(f.z, f.x)]
			for k in 3:
				var key := Vector2i(mini(e[k].x, e[k].y), maxi(e[k].x, e[k].y))
				if not mid.has(key):
					mid[key] = verts.size()
					verts.append(((verts[key.x] + verts[key.y]) * 0.5).normalized())
				m[k] = int(mid[key])
			next.append(Vector3i(f.x, m[0], m[2]))
			next.append(Vector3i(f.y, m[1], m[0]))
			next.append(Vector3i(f.z, m[2], m[1]))
			next.append(Vector3i(m[0], m[1], m[2]))
		faces = next
	var noise := FastNoiseLite.new()
	noise.seed = 73005
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 4
	noise.frequency = 0.9
	var cuts := [Vector4(0.62, 0.55, 0.56, 0.7), Vector4(-0.7, -0.3, 0.64, 0.74), Vector4(0.1, -0.95, -0.3, 0.68), Vector4(-0.2, 0.7, -0.68, 0.76), Vector4(0.9, -0.2, -0.4, 0.8), Vector4(-0.5, 0.2, -0.85, 0.78)]
	for i in verts.size():
		var d := verts[i]
		var r := 1.0 + 0.4 * noise.get_noise_3dv(d * 0.8) + 0.12 * noise.get_noise_3dv(d * 3.0 + Vector3(9, 2, 5)) + 0.04 * noise.get_noise_3dv(d * 8.0)
		var p := d * r
		for c: Vector4 in cuts:
			var nrm := Vector3(c.x, c.y, c.z).normalized()
			var over: float = p.dot(nrm) - c.w
			if over > 0.0:
				p -= nrm * over * 0.92
		verts[i] = p * Vector3(1.22, 0.86, 1.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in verts:
		st.add_vertex(v)
	for f in faces:
		st.add_index(f.x)
		st.add_index(f.z)
		st.add_index(f.y)
	st.generate_normals()
	var material := ShaderMaterial.new()
	material.shader = STONE
	st.set_material(material)
	return st.commit()


## 바위를 감싸는 불길 판: 바위 뒤(로컬 -Z = 카메라 반대쪽)에 두어 바위 몸을 가리지 않는다.
static var _shroud_mat: ShaderMaterial


static func _shroud_mesh(in_front: bool) -> QuadMesh:
	if _shroud_mat == null:
		_shroud_mat = ShaderMaterial.new()
		_shroud_mat.shader = SHROUD
		_shroud_mat.render_priority = 10
	var quad := QuadMesh.new()
	# 4차: 뒤 판은 꼬리가 2배 넘게 길고 굵다. 앞 판은 바위 몸을 덮는 불 혀(카메라 쪽으로 띄움).
	quad.size = Vector2(5.0, 4.0) if in_front else Vector2(24.0, 8.0)
	quad.center_offset = Vector3(-0.5, 0.0, 1.4) if in_front else Vector3(-8.0, 0.0, -1.5)
	quad.material = _shroud_mat
	return quad


static func _lava_mesh() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var material := ShaderMaterial.new()
	material.shader = LAVA
	material.render_priority = 9
	material.set_shader_parameter(&"noise", load("res://assets/vfx/pro/dissolve.png"))
	quad.material = material
	return quad


## 4차: 섬광·불구름 판(반지름 1). 땅에 눕혀 판정 원과 같은 크기로 그린다.
static func _blast_mesh() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var material := ShaderMaterial.new()
	material.shader = BLAST
	material.set_shader_parameter(&"noise", load("res://assets/vfx/pro/dissolve.png"))
	material.render_priority = 20
	quad.material = material
	return quad


func _blast(ground: Vector3) -> void:
	# 5차: 가장자리만 밝은 얇은 불 고리, 0.15초.
	var mi := Geo.make(self, _meshes.blast, &"MeteorBlastRing", ground + Y * 0.3, Basis.IDENTITY.scaled(Vector3.ONE * _radius) * Basis(X, -PI / 2.0))
	var tw := mi.create_tween()
	tw.tween_method(func(a: float) -> void: mi.set_instance_shader_parameter(&"age", a), 0.0, 1.0, RING_LEN)
	tw.tween_callback(mi.queue_free)


static func _boom_mesh(v: int) -> QuadMesh:
	var quad := QuadMesh.new()
	var material := ShaderMaterial.new()
	material.shader = BOOM
	material.set_shader_parameter(&"flow_map", preload("res://assets/vfx/pro/noise_flow.png"))
	material.set_shader_parameter(&"atlas", load(BOOM_TEX[v]))
	material.render_priority = 20
	quad.material = material
	return quad


# 5차: 섬광(이른 칸, 흰 심→노랑→주황) + 크기·회전·시작을 달리한 불구름 3장(밝은 심, 그을음, 바깥·위로 뻗는 결).
func _boom(ground: Vector3) -> void:
	var at := ground + Y * 1.2
	# 섬광이 공용 충돌 효과(MeteorImpact)를 맡는다(skill_ground_timing 시험이 이 이름으로 확인).
	var fl := _flip(0, &"MeteorImpact", at + _view.z * 0.5, _radius * BOOM_FLASH_SIZE, FLASH_LEN, 5.0, 10.0, 1.0, randf() * TAU, 0.0)
	fl.sorting_offset = 10.0
	var sizes := [0.96, 0.76, 0.59] if _falling_stone else [1.0, 0.9, 0.8]
	for v in 3:
		# 세 장을 원 안에서 조금씩 다른 쪽으로 비켜 겹쳐, 합친 모양이 둥근 공이 되지 않게
		var off := Vector3.ZERO if v == 0 else Vector3(cos(TAU * v / 3.0 + 0.7), 0.0, sin(TAU * v / 3.0 + 0.7)) * _radius * 0.2
		_flip(v, &"MeteorBlast", at + off - _view.z * 0.1 * v, _radius * BOOM_SIZE * sizes[v], CLOUD_LEN - v * 0.04, 8.0 + v * 2.0, 31.0 + v * 2.0, 0.0, TAU * v / 3.0 + randf_range(-0.5, 0.5), 0.02 + v * 0.035, off)


func _flip(v: int, label: StringName, at: Vector3, size: float, seconds: float, a: float, b: float, flash: float, spin: float, delay: float, offset := Vector3.ZERO) -> MeshInstance3D:
	# 세 장 중 둘은 한쪽으로 늘여(1.0~1.3배) 합친 윤곽이 둥근 공이 되지 않게
	var stretch := Vector3(size * (1.0 + 0.15 * v), size * (1.0 + 0.3 * ((v + 1) % 3) / 2.0), size)
	var mi := Geo.make(self, _meshes["boom%d" % v], label, at, Basis(_view.x * stretch.x, _view.y * stretch.y, _view.z * stretch.z))
	mi.set_instance_shader_parameter(&"f0", a)
	mi.set_instance_shader_parameter(&"f1", b)
	mi.set_instance_shader_parameter(&"flash", flash)
	mi.set_instance_shader_parameter(&"spin", spin)
	if _falling_stone:
		var center := Vector2(offset.dot(_view.x), -offset.dot(_view.y))
		mi.set_instance_shader_parameter(&"impact_space", Vector4(center.x, center.y, stretch.x, stretch.y) / _radius)
		mi.set_instance_shader_parameter(&"impact_time", Vector2(delay, seconds))
	mi.set_instance_shader_parameter(&"age", 0.0)
	mi.visible = delay <= 0.0
	var tw := mi.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
		tw.tween_callback(mi.show)
	tw.tween_method(func(t: float) -> void: mi.set_instance_shader_parameter(&"age", t), 0.0, 1.0, seconds)
	tw.tween_callback(mi.queue_free)
	return mi


static func _rays_mesh() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.center_offset = Vector3(0.5, 0.0, 0.0)   # 왼쪽 끝(뿌리)이 원점
	var material := ShaderMaterial.new()
	material.shader = RAYS
	material.set_shader_parameter(&"atlas", load(RAYS_TEX))
	material.render_priority = 21   # 불덩이(20) 위
	quad.material = material
	return quad


## 7차: 불덩이에서 뻗는 가는 불줄기 + 불덩이를 가르는 어두운 결 + 화면 위로 솟는 바늘 불티. 카메라를 보는 판 묶음 하나로 그린다.
func _rays(ground: Vector3) -> void:
	var rng := RandomNumberGenerator.new()   # 새로 만들면 씨앗이 제각각이다. 전투 난수(randf)는 쓰지 않는다.
	var list: Array[Dictionary] = []
	var gusts: Array[float] = []   # 불길이 몰리는 방향 몇 곳: 고른 별 모양이 되지 않게
	for i in 6:
		gusts.append(rng.randf() * TAU)
	for i in 40:   # 어두운 결: 흰 섬광이 가라앉을 때부터 불덩이를 바깥으로 가른다
		var from := rng.randf_range(0.1, 0.6)
		var wait := lerpf(0.27, 0.1, from / 0.6) + rng.randf() * 0.06   # 가운데는 흰빛이 꺼진 뒤에(먼저 나오면 잿빛 얼룩)
		_ray(list, gusts[i % 6] + rng.randfn(0.55, 0.3) if i % 2 else rng.randf() * TAU, from, rng.randf_range(0.4, 0.95), rng.randf_range(0.25, 0.62), wait, rng.randf_range(0.28, 0.45), 0.25, 0.0, 1.0, rng.randf_range(0.6, 0.95), rng, rng.randfn(0.0, 0.1))
	for i in 44:   # 안쪽 결: 공처럼 매끈한 속을 바깥으로 흐르는 불길로
		_ray(list, rng.randf() * TAU, rng.randf_range(0.2, 0.6), rng.randf_range(0.3, 0.85), rng.randf_range(0.14, 0.42), rng.randf_range(0.13, 0.32), rng.randf_range(0.2, 0.38), rng.randf_range(0.2, 0.5), rng.randf_range(0.4, 1.0), 0.0, 0.9, rng, rng.randfn(0.0, 0.14))
	for i in 30:   # 여운: 식어 가는 붉은 불길 올. 기울기를 흩어 별 모양이 되지 않게
		_ray(list, rng.randf() * TAU, rng.randf_range(0.05, 0.6), rng.randf_range(0.25, 0.55), rng.randf_range(0.2, 0.42), rng.randf_range(0.25, 0.44), rng.randf_range(0.28, 0.46), rng.randf_range(0.1, 0.3), rng.randf_range(0.14, 0.36), 0.0, 0.75, rng, rng.randfn(0.0, 0.16))
	for i in 84:   # 윤곽을 찢는 불줄기: 대부분 짧고 몇 개만 길다
		var a: float = gusts[i % 6] + rng.randfn(0.0, 0.3) if i % 3 else rng.randf() * TAU
		var far := pow(rng.randf(), 2.6)
		_ray(list, a, rng.randf_range(0.4, 0.95), lerpf(0.3, 1.25, far), rng.randf_range(0.16, 0.34) * lerpf(1.0, 1.4, far),
				rng.randf_range(0.0, 0.17), rng.randf_range(0.2, 0.44), rng.randf_range(0.1, 0.4), rng.randf_range(0.5, 1.25), 0.0, 1.0, rng)
	for i in 34:   # 위로 솟는 불티 줄기: 밑동은 불덩이 안, 몇 갈래로 몰리고 높이와 시작이 제각각
		var high := rng.randf_range(0.6, 2.3)
		var length := rng.randf_range(0.45, 1.25)
		_ray(list, PI * 0.5 + rng.randfn(0.0, 0.07), 0.0, length, rng.randf_range(0.016, 0.042), rng.randf_range(0.0, 0.22), rng.randf_range(0.22, 0.5), high / length, 1.0, 2.0, 1.0, rng, [-0.42, -0.1, 0.3][i % 3] + rng.randfn(0.0, 0.1))
	_spawn_rays(list, ground + Y * 1.2 + _view.z * 0.8)


func _spawn_rays(list: Array[Dictionary], at: Vector3) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _meshes.rays
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i].at)
		mm.set_instance_color(i, list[i].tint)
		mm.set_instance_custom_data(i, list[i].custom)
	var mi := MultiMeshInstance3D.new()
	mi.name = &"MeteorRays"
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(-Vector3.ONE * _radius * 4.0, Vector3.ONE * _radius * 8.0)
	add_child(mi)
	mi.global_position = at
	mi.set_instance_shader_parameter(&"age", 0.0)
	var tw := mi.create_tween()
	tw.tween_method(func(t: float) -> void: mi.set_instance_shader_parameter(&"age", t), 0.0, RAYS_LEN, RAYS_LEN)
	tw.tween_callback(mi.queue_free)


## 판 하나. root·length·width·travel은 판정 반지름의 배(travel만 판 길이의 배), side는 뿌리를 옆으로 비키는 거리.
func _ray(list: Array[Dictionary], angle: float, root: float, length: float, width: float, start: float, life: float, travel: float, heat: float, kind: float, power: float, rng: RandomNumberGenerator, side := 0.0) -> void:
	if _falling_stone:
		# 흰 면이 갈라지기 시작할 때 그 틈을 따라가는 어두운 결. 공용 폭발은 기존 시간을 쓴다.
		if kind == 1.0:
			start = 0.038 + start * 0.33
			width *= 0.69
			life *= 0.73
		elif kind == 0.0:
			# 불티를 굵게 겹치지 않고, 몇 개만 먼저 밖으로 튄다.
			width *= 0.63 if root > 0.36 else 0.51
			if root < 0.40 and start < 0.34:
				root += 0.12
				power *= 0.72
		else:
			# 이른 세로 불티는 아래쪽을 비우고 비껴 솟는다.
			angle += side * 0.58
			width *= 0.76
	var d := _view.x * cos(angle) + _view.y * sin(angle)
	var n := _view.y * cos(angle) - _view.x * sin(angle)
	if rng.randf() < 0.5:
		n = -n
	list.append({"at": Transform3D(Basis(d * length * _radius, n * width * _radius, _view.z), (d * root + _view.x * side) * _radius),
			"tint": Color(start, life, travel, heat), "custom": Color(float(rng.randi() % 16), rng.randf(), kind, power)})


static func _wake_mesh() -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2(6.8, 3.8)
	quad.center_offset = Vector3(-1.85, 0.0, -0.12)
	var material := ShaderMaterial.new()
	material.shader = WAKE
	material.render_priority = 11
	quad.material = material
	return quad


static func _embers() -> ArrayMesh:
	var g := Geo.new()
	g.glow(Vector3.ZERO, X * 1.94, Y * 1.71, Color(FIRE, 0.74))
	var rng := RandomNumberGenerator.new()
	rng.seed = 338
	for i in 30:
		var sign_y := -1.0 if i % 2 == 0 else 1.0
		var base := Vector3(rng.randf_range(-0.97, 0.49), sign_y * rng.randf_range(0.68, 1.01), 0.1)
		var side := sign_y * rng.randf_range(0.15, 0.84)
		var length := rng.randf_range(2.45, 5.01)
		g.motion(i / 30.0 - 0.13, rng.randf_range(0.27, 0.54), -X * length + Y * side)
		if i % 5 == 0:
			var p := base + Y * sign_y * 0.13
			g.shard(p - X * 0.65, p, Y * 0.13, FIRE, GOLD)
			g.quad(p - X * 0.19, p - Y * 0.11, p + X * 0.12, p + Y * 0.10, FIRE, COAL, COAL, FIRE)
		else:
			g.shard(base - X * rng.randf_range(0.3, 0.94), base, Y * rng.randf_range(0.027, 0.079), FIRE, HOT, 0.8)
	return g.bake()


static func _circle(impact: bool) -> ArrayMesh:
	var g := Geo.new()
	if impact:
		g.arc(0.97, 0.19, 0.0, TAU, Color(FIRE, 0.26), GOLD, 0.0, -1.0, 0.0, false)
		for i in 7:
			g.arc(0.98, 0.092, TAU * i / 7.0, 0.68, FIRE, HOT, 0.07, 0.91)
	else:
		g.arc(0.99, 0.066, 0.0, TAU, Color(FIRE, 0.54), GOLD, 0.0, -1.0, 0.0, false)
		g.glow(Vector3.ZERO, X * 0.97, Z * 0.97, Color(FIRE, 0.39))
		for i in 4:
			var a := TAU * i / 4.0
			var d := X * cos(a) + Z * sin(a)
			g.arc(1.0, 0.057, a - 0.25, 0.50, Color(GOLD, 0.67), HOT)
			g.motion(0.0, 1.18, -d * 0.66)
			g.shard(d * 0.92, d * 0.79, d.cross(Y) * 0.025, FIRE, HOT)
			g.motion()
	return g.bake()


static func _burst() -> ArrayMesh:
	var g := Geo.new()
	var o := Vector3.ZERO
	g.glow(o, X * 0.98, Y * 0.72, Color(FIRE, 0.78))
	g.glow(o, X * 0.51, Y * 0.49, GOLD)
	for i in 12:
		var a := PI * i / 11.0
		var d := Vector3(cos(a), sin(a), 0.0)
		var h := 0.37 + 0.14 * sin(i * 4.52) + (0.27 if i % 3 == 1 else 0.0)
		var side := d.cross(Z) * (0.184 if i % 3 == 1 else 0.115)
		g.motion(-0.11, 0.95, d * 0.23)
		g.shard(d * h - Y * 0.097, -d * 0.14, side, FIRE, GOLD, 0.73)
		g.shard(d * (h * 0.83) - Y * 0.091, -d * 0.14, side * 0.56, GOLD, HOT, 0.61)
	for i in 16:
		var a := PI * i / 15.0 + 0.104 * sin(i * 4.3)
		var d := Vector3(cos(a), sin(a), 0.0)
		var h := 0.55 + 0.24 * sin(i * 2.8)
		var w := 0.021 + 0.009 * cos(i * 5.63)
		g.motion(-0.03 + 0.078 * sin(i * 2.7), 0.92, d * h, 0.16)
		g.shard(d * 0.08, d * (0.15 + h * 0.56), d.cross(Z) * w, GOLD, HOT, 0.79)
	g.motion()
	g.glow(o, X * 0.43, Y * 0.38, HOT)
	g.glow(o, X * 0.3, Y * 0.28, Color.WHITE)   # 3차: 흰 중심
	g.glow(o, X * 0.79, Y * 0.067, HOT)
	g.glow(o, X * 0.058, Y * 0.62, HOT)
	return g.bake()


static func _fragments() -> ArrayMesh:
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9211
	for i in 39:
		var a := i * 2.4
		var d := Vector3(cos(a), 0.0, sin(a))
		var side := d.cross(Y)
		var high := i % 3 != 1
		var h := rng.randf_range(0.75, 2.06) if high else rng.randf_range(0.19, 0.58)
		var r := rng.randf_range(0.61, 0.95)
		var p := d * rng.randf_range(0.011, 0.097)
		var vel := d * (r - p.length()) + Y * h
		g.motion(rng.randf_range(-0.02, 0.073), rng.randf_range(0.57, 0.93), vel, h)
		if i % 3 == 0:
			var w := rng.randf_range(0.038, 0.084)
			var b := side * w
			var top := p + Y * w * 1.67 + d * w
			var foot := p - Y * w * 0.48
			g.quad(p - b, top, p + b, foot, FIRE, COAL, COAL, GOLD)
			g.quad(p + b, top, p + d * w, foot, FIRE, COAL, COAL, GOLD)
		else:
			var tail := p - vel.normalized() * rng.randf_range(0.07, 0.23)
			g.shard(tail, p, side * 0.015, FIRE, HOT, 0.83)
			g.glow(p, d * 0.069, Y * 0.067, GOLD)
	return g.bake()


static func _ash() -> ArrayMesh:
	var g := Geo.new()
	for i in 15:
		var a := i * 2.4
		var d := Vector3(cos(a), 0.0, sin(a))
		var p := d * 0.19 + Y * 0.043
		var w := 0.21 + sin(i * 5.62) * 0.053
		var tone := Color("453444a9").lerp(Color("a7674196"), float(i % 4) / 3.0)
		g.motion(i * 0.011, 0.82, d * (0.64 + cos(3.71 * i) * 0.13) + Y * w, 0.1)
		g.glow(p, d.cross(Y) * w * 1.4, Y * w, tone)
		g.glow(p, d * w, d.cross(Y) * w * 1.35, tone)
	return g.bake()


static func _scorch() -> ArrayMesh:
	var g := Geo.new()
	# 적이 몰린 가운데는 몸에 가리므로, 그을음은 판정 범위 바깥까지 번지게 한다.
	g.glow(Vector3.ZERO, X * 2.0, Z * 1.85, Color("120709"))
	g.glow(Vector3.ZERO, X * 1.1, Z * 1.0, Color("160608"))
	for i in 11:
		var a := TAU * i / 11.0 + 0.19 * sin(i * 5.4)
		var d := Vector3(cos(a), 0.0, sin(a))
		var b := d.cross(Y)
		g.motion(0.0, 0.92)
		for j in 5:
			var f := j * 0.25
			var p := d * (0.1 + f * (1.0 + 0.2 * cos(i * 2.1))) + b * 0.06 * sin(9.55 * i + 3.91 * j)
			var w := b * (0.055 * (1.0 - f * 0.7))
			g.rail(p - w, p + w, COAL, GOLD.lerp(FIRE, f), COAL, j == 0)
	return g.bake()


## 떨어질 자리의 열기: 낮은 원판 두 겹. 불투명도는 낙하 진행도로 올린다.
static func _heat_disk() -> ArrayMesh:
	var g := Geo.new()
	g.glow(Vector3.ZERO, X * 1.0, Z * 1.0, Color(FIRE, 0.5))
	g.glow(Vector3.ZERO, X * 0.55, Z * 0.55, Color(GOLD, 0.42))
	return g.bake()


## 바깥 충격파: 얇은 금빛 고리.
static func _outer_ring() -> ArrayMesh:
	var g := Geo.new()
	g.arc(1.0, 0.05, 0.0, TAU, Color(FIRE, 0.55), HOT, 0.0, -1.0, 0.0, false)
	g.arc(0.94, 0.12, 0.0, TAU, Color(FIRE, 0.0), Color(GOLD, 0.35), 0.0, -1.0, 0.0, false)
	return g.bake()


## 사방으로 튀었다 떨어지는 불씨: 범위 밖까지 날아가 떨어진다.
static func _cinders() -> ArrayMesh:
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 51731
	for i in 72:
		var a := i * 2.399 + rng.randf_range(-0.2, 0.2)
		var d := Vector3(cos(a), 0.0, sin(a))
		var up := rng.randf_range(0.7, 2.1)
		var vel := d * rng.randf_range(0.8, 1.9) + Y * up
		g.motion(rng.randf_range(0.0, 0.1), rng.randf_range(0.45, 0.9), vel, up * 1.1)
		var p := d * 0.1 + Y * 0.08
		g.shard(p - vel.normalized() * rng.randf_range(0.07, 0.17), p, d.cross(Y) * 0.018, FIRE, HOT, 0.8)
		if i % 3 == 0:
			g.glow(p, X * 0.07, Y * 0.07, GOLD)
	return g.bake()


## 짙은 연기: 카메라를 향한 덩어리가 1초쯤 솟으며 바깥으로 흩어진다. 아랫부분은 불빛을 받아 붉다.
static func _smoke() -> ArrayMesh:
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7741
	for i in 24:
		var a := i * 2.4
		var d := Vector3(cos(a), sin(a) * 0.45, 0.0)
		var p := d * rng.randf_range(0.1, 0.55)
		var w := rng.randf_range(0.5, 0.8)
		var lit := 1.0 if i < 8 else 0.0
		var tone := Color("1d1719").lerp(Color("3b302f"), rng.randf()).lerp(Color("8a3a20"), lit * 0.55)
		g.motion(i * 0.01, rng.randf_range(0.75, 1.0), Y * rng.randf_range(0.7, 1.3) + d * rng.randf_range(0.4, 0.8))
		g.glow(p, X * w * 1.25, Y * w, tone)
	return g.bake()


## 불기둥: 카메라를 향한 판. 노드 크기를 _process에서 세로로 늘였다 가늘게 줄인다.
static func _pillar_mesh() -> ArrayMesh:
	var g := Geo.new()
	g.glow(Y * 1.0, X * 0.7, Y * 1.3, Color(FIRE, 0.9))
	g.glow(Y * 0.95, X * 0.38, Y * 1.2, GOLD)
	g.glow(Y * 0.8, X * 0.17, Y * 1.0, HOT)
	g.glow(Y * 0.05, X * 1.0, Y * 0.4, Color(GOLD, 0.95))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4401
	for i in 16:
		var x := rng.randf_range(-0.3, 0.3)
		var h := rng.randf_range(1.3, 2.4)
		g.motion(rng.randf_range(0.0, 0.25), rng.randf_range(0.45, 0.75), Y * h + X * x * 0.8)
		var p := X * x + Y * rng.randf_range(0.1, 0.6)
		g.shard(p - Y * rng.randf_range(0.3, 0.6), p, X * rng.randf_range(0.07, 0.14), FIRE, GOLD if i % 2 else HOT, 0.7)
	return g.bake()


## 충돌 순간의 불덩이: 카메라를 향한 빛 덩어리들이 부풀며 흩어진다.
static func _fireball() -> ArrayMesh:
	var g := Geo.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	for i in 11:
		var a := TAU * i / 11.0 + rng.randf_range(-0.2, 0.2)
		var d := Vector3(cos(a), sin(a) * 0.8 + 0.25, 0.0)
		var w := rng.randf_range(0.42, 0.65)
		g.motion(0.0, rng.randf_range(0.65, 1.0), d * rng.randf_range(0.5, 0.9))
		g.glow(d * 0.15, X * w, Y * w, Color(FIRE, 0.8) if i % 2 else Color(GOLD, 0.85))
	g.motion(0.0, 0.6, Y * 0.2)
	g.glow(Vector3.ZERO, X * 0.55, Y * 0.5, HOT)
	return g.bake()


## 바닥 섬광: 판정 범위의 1.7배 원판이 0.26초에 꺼진다.
static func _dome() -> ArrayMesh:
	var g := Geo.new()
	g.glow(Vector3.ZERO, X * 1.7, Z * 1.7, Color(FIRE, 0.55))
	g.glow(Vector3.ZERO, X * 1.0, Z * 1.0, Color(GOLD, 0.75))
	g.glow(Vector3.ZERO, X * 0.75, Z * 0.75, HOT)   # 3차: 흰 중심(겹쳐 하얗게 포화)
	g.glow(Vector3.ZERO, X * 0.6, Z * 0.6, HOT)
	g.glow(Vector3.ZERO, X * 0.45, Z * 0.45, Color.WHITE)
	g.glow(Vector3.ZERO, X * 0.3, Z * 0.3, Color.WHITE)
	return g.bake()


## 갈라진 땅의 불빛: 균열 끝과 가운데에 남는 잉걸불 점. 3초 동안 천천히 식는다.
static func _crack_glow() -> ArrayMesh:
	var g := Geo.new()
	g.glow(Vector3.ZERO, X * 1.2, Z * 1.2, Color(FIRE, 0.6))
	g.glow(Vector3.ZERO, X * 0.5, Z * 0.5, GOLD)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8813
	for i in 22:
		var a := TAU * i / 22.0 + rng.randf_range(-0.15, 0.15)
		var d := Vector3(cos(a), 0.0, sin(a))
		var p := d * rng.randf_range(0.45, 1.15)
		var w := rng.randf_range(0.08, 0.15)
		g.glow(p, d * w * 2.2, d.cross(Y) * w, Color(GOLD, 0.85) if i % 3 == 0 else Color(FIRE, 0.8))
	return g.bake()


## 바위 파편: 운석 껍질 조각이 사방으로 튀어 땅에 떨어진 뒤 잠깐 남았다가 작아져 사라진다.
func _throw_rocks(ground: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ground.x * 131.0 + ground.z * 71.0)
	for i in ROCKS:
		var rock := Geo.make(self, _meshes.stone, &"MeteorRock", ground, Basis.IDENTITY)
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var a := TAU * i / ROCKS + rng.randf_range(-0.3, 0.3)
		# 6차: 게임 거리에서도 보이게 크게, 불구름 바깥까지 포물선으로(0.5~0.7초), 불붙은 짧은 꼬리
		var land := ground + Vector3(cos(a), 0.0, sin(a)) * _radius * rng.randf_range(1.0, 1.6) - Y * 0.1
		var start := ground + Y * _radius * 0.25
		var peak := _radius * rng.randf_range(0.5, 1.1)
		var size := _radius * rng.randf_range(0.11, 0.17)
		var flight := rng.randf_range(0.5, 0.7)
		rock.set_instance_shader_parameter(&"lead", 0.0)
		rock.set_instance_shader_parameter(&"heat", rng.randf_range(0.5, 1.0))
		var spin := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var turns := rng.randf_range(4.0, 9.0)
		var reveal := 0.22   # 공용 폭발의 바위가 보이기 시작하는 시점
		if _falling_stone:
			reveal = 0.105 + 0.035 * ((i * 3) % 4)
		var fly := func(t: float, k: float) -> void:
			rock.position = start.lerp(land, t) + Y * (4.0 * peak * t * (1.0 - t)) - global_position
			rock.visible = t > reveal
			rock.basis = Basis(spin, turns * t).scaled(Vector3.ONE * size * k)
		fly.call(0.0, 1.0)
		# 값은 돌마다 같게: 입자 재질은 값 묶음마다 하나씩 만들어 두므로, 돌마다 다르면 칠 때마다 새로 만든다
		ElementSkills3D.PRO.emitter(rock, "flame", rock.global_transform.orthonormalized(), _radius * 0.04, 24, 0.14, Vector2(_radius * 0.11, _radius * 0.18), Vector2(0.1, 0.4), 0.0, 20.0, 0.4, 0.1)
		var tw := rock.create_tween()
		tw.tween_method(func(t: float) -> void: fly.call(t, 1.0), 0.0, 1.0, flight)
		tw.tween_interval(rng.randf_range(0.5, 0.8))
		tw.tween_method(func(k: float) -> void: fly.call(1.0, k), 1.0, 0.0, 0.3)
		tw.tween_callback(rock.queue_free)


## 3차: 떨어지는 동안 바위 껍질 조각이 떨어져 나가 뒤로 처지며 떨어진다(실제 바위 메시, 달아오른 균열).
func _shed_chips(radius: float, delay: float) -> void:
	for i in 7:
		var at_t := delay * (0.12 + 0.11 * i)
		get_tree().create_timer(at_t, false).timeout.connect(func() -> void:
			if not is_instance_valid(_flight) or not _flight.is_inside_tree():
				return
			var start := _flight.global_position + _view.y * radius * 0.12 * sin(i * 2.3)
			var chip := Geo.make(self, _meshes.stone, &"MeteorChip", start, Basis.IDENTITY)
			chip.set_instance_shader_parameter(&"lead", 0.0)
			chip.set_instance_shader_parameter(&"heat", 0.9)
			var drift := _path.normalized() * radius * 0.5 + _view.x * radius * 0.25 * cos(i * 1.7)
			var size := radius * (0.035 + 0.02 * float(i % 3))
			var spin := Vector3(sin(i * 1.3), cos(i * 2.1), 0.5).normalized()
			var tw := chip.create_tween()
			tw.tween_method(func(t: float) -> void:
				chip.global_position = start + drift * t - Y * radius * 0.9 * t * t
				chip.basis = Basis(spin, t * 7.0).scaled(Vector3.ONE * size * (1.0 - t * 0.6)), 0.0, 1.0, 0.45)
			tw.tween_callback(chip.queue_free))


## 3차: 가운데 남는 잔해 더미. 반쯤 묻힌 바위 조각이 용암 균열로 빛나다 식고(heat 1→0.15), 끝에 가라앉아 사라진다.
func _rubble(ground: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(ground.x * 37.0 + ground.z * 113.0)
	for i in RUBBLE:
		var rock := Geo.make(self, _meshes.stone, &"MeteorRubble", ground, Basis.IDENTITY)
		var a := TAU * i / RUBBLE + rng.randf_range(-0.4, 0.4)
		# 5차: 적이 몰려도 보이게 절반은 원 가장자리(0.72~0.95)에 더 큰 돌로
		var k := 0.05 if i == 0 else (rng.randf_range(0.72, 0.95) if i % 2 == 0 else sqrt(rng.randf_range(0.04, 0.6)))
		var at := ground + Vector3(cos(a), 0.0, sin(a)) * _radius * k
		var size := _radius * (0.28 if i == 0 else (rng.randf_range(0.15, 0.21) if k > 0.7 else rng.randf_range(0.1, 0.16)))
		var axes := Basis(Vector3(rng.randf_range(-1, 1), 1.0, rng.randf_range(-1, 1)).normalized(), rng.randf() * TAU)
		rock.position = at - global_position - Y * size * 0.35
		rock.basis = axes.scaled(Vector3(1.0, 0.45, 1.0) * size)
		rock.set_instance_shader_parameter(&"lead", 0.0)
		rock.set_instance_shader_parameter(&"heat", 1.0)
		rock.visible = false
		var tw := rock.create_tween()
		tw.tween_interval(0.12 + rng.randf() * 0.1)   # 흰 섬광이 지난 뒤 드러난다
		tw.tween_callback(rock.show)
		tw.tween_method(func(h: float) -> void: rock.set_instance_shader_parameter(&"heat", h), 1.0, 0.15, AFTERMATH - 0.9)
		tw.tween_property(rock, "position", rock.position - Y * size * 0.9, 0.5)
		tw.tween_callback(rock.queue_free)


## 맞은 적: 모델만 폭발 바깥쪽으로 젖혔다가 돌아온다. 실제 위치·피해·판정은 건드리지 않는다.
func _lean_hit(ground: Vector3) -> void:
	for e in EnemyGrid3D.near(get_tree(), ground, _radius):
		var model = e.get("_monster_model") if is_instance_valid(e) else null
		if not (model is Node3D) or not is_instance_valid(model) or not (model.get_parent() is Node3D):
			continue
		var away: Vector3 = (e.global_position - ground) * Vector3(1, 0, 1)
		if away.length_squared() < 0.01:
			away = _view.x * -1.0
		var dist := away.length() / _radius
		var axis: Vector3 = (model.get_parent() as Node3D).global_basis.orthonormalized().inverse() * Y.cross(away.normalized())
		_lean(model, axis.normalized(), LEAN * (1.0 - 0.45 * clampf(dist, 0.0, 1.0)))


static func _lean(model: Node3D, axis: Vector3, amount: float) -> void:
	# 여러 메테오가 겹쳐도 원래 자세로 돌아오게: 첫 반응이 원래 자세를 맡기고, 마지막 반응이 되돌린다.
	var count: int = model.get_meta(&"meteor_lean_count", 0)
	if count == 0:
		model.set_meta(&"meteor_lean_base", model.basis)
	model.set_meta(&"meteor_lean_count", count + 1)
	var base: Basis = model.get_meta(&"meteor_lean_base")
	var tilt := func(angle: float) -> void:
		model.basis = Basis(axis, angle) * base
	var tw := model.create_tween()
	tw.tween_method(tilt, 0.0, amount, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(tilt, amount, 0.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		var left: int = model.get_meta(&"meteor_lean_count", 1) - 1
		if left <= 0:
			model.basis = model.get_meta(&"meteor_lean_base", base)
			model.remove_meta(&"meteor_lean_count")
			model.remove_meta(&"meteor_lean_base")
		else:
			model.set_meta(&"meteor_lean_count", left))
