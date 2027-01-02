extends Building3D
class_name CoreBuilding3D

## 핵심 마을 건물 다섯(거점·주점·여관·식료품점·장비점). core_type 하나로 구분하며 scene은 하나다.
## - 자리는 main_3d.tscn(= FortressLayout3D.FACILITIES), 모델·충돌 상자는 CityArt3D가 준다. 거점 = 영주 저택.
## - 레벨(1~3)은 meta "upgrade_level"(여관은 InnCapacity). 효과는 CoreUpgrades. 겉모습은 레벨과 상관없이 하나다.
## - 상호작용(주점 고용·여관 명단 …)은 core_building_interactable_3d.gd가 맡는다.

@export var core_type: String = "tavern"
@export var max_hp := 400
var current_hp := 0
var alive := true
signal health_changed(current: int, maximum: int)
signal defense_failed(core: Node)

const LABELS := {
	"keep": "거점",
	"tavern": "주점",
	"inn": "여관",
	"grocery": "식료품점",
	"equipment": "장비점",
}
## 어둠 속 사거리 판정용 불빛 반지름: 입구 횃불, 창문
const TORCH_LIGHT := 7.0
const WINDOW_LIGHT := 5.5

@onready var _visual: Node3D = $Visual
## 자동 로드 이름을 바로 쓰면 시험 스크립트(-s)가 이 파일을 컴파일하지 못한다.
@onready var _time := get_node("/root/GameTime")
var _marks: Array[OmniLight3D] = []


func _ready() -> void:
	super._ready()
	current_hp = max_hp
	add_to_group("core_buildings_3d")
	if core_type == "inn":
		get_node("/root/InnCapacity").level_changed.connect(func(level: int, _workers: int, _mercs: int): set_upgrade_level(level))
	var lot: Vector2 = FortressLayout3D.FACILITIES[core_type][3]
	set_meta("lot", lot)
	($Visual/NameLabel as Label3D).visible = false
	CityArt3D.facility(_visual, core_type)
	$CollisionShape3D.free()
	CityArt3D.boxes(self, core_type)
	var area := BoxShape3D.new()
	area.size = Vector3(lot.x, 6.0, lot.y)
	$Interact/CollisionShape3D.shape = area
	$Interact/CollisionShape3D.position = Vector3(0, 3.0, 0)
	_marks = [
		CityArt3D.night_mark(self, Vector3(lot.x / 2.0 + 0.5, 2.3, lot.y / 2.0 + 0.5), TORCH_LIGHT),
		CityArt3D.night_mark(self, Vector3(0, 1.6, lot.y / 2.0 + 0.8), WINDOW_LIGHT),
	]
	_time.phase_changed.connect(_on_phase_changed)
	_on_phase_changed(_time.get_phase(), 0)


## 저택은 부서지는 중간 모양이 없다(옛 성채 파손 모델을 붙이지 않는다).
func _setup_damage_visual() -> void:
	pass


func _on_phase_changed(phase: int, _day_number: int) -> void:
	for mark in _marks:
		mark.visible = phase == _time.Phase.NIGHT and not mark.has_meta(SiegeTarget3D.META_DOWN)


func is_night_lit() -> bool:
	return _marks[0].visible


## 업그레이드·불러오기 공통: 레벨을 기록한다.
func set_upgrade_level(level: int, effect := false) -> void:
	set_meta("upgrade_level", level)
	if effect:
		_play_upgrade_burst()


## 업그레이드 순간 먼지 한 번 + 금빛 반짝임. 2초 뒤 스스로 사라진다.
func _play_upgrade_burst() -> void:
	var lot: Vector2 = get_meta("lot")
	for spec in [[Color(0.62, 0.52, 0.4, 0.7), 60, 0.9, 2.5, 1.4], [Color(1.0, 0.85, 0.4), 40, 0.25, 6.0, 1.0]]:
		var p := CPUParticles3D.new()
		p.name = "UpgradeBurst"
		p.one_shot = true
		p.explosiveness = 0.85
		p.amount = spec[1]
		p.lifetime = spec[4]
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(lot.x * 0.5, 1.0, lot.y * 0.5)
		p.position = Vector3(0, 1.0, 0)
		p.direction = Vector3.UP
		p.spread = 60.0
		p.initial_velocity_min = spec[3] * 0.5
		p.initial_velocity_max = spec[3]
		p.gravity = Vector3(0, -1.5, 0)
		var mesh := QuadMesh.new()
		mesh.size = Vector2.ONE * spec[2]
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = spec[0]
		mat.vertex_color_use_as_albedo = true
		mesh.material = mat
		p.mesh = mesh
		p.color_ramp = Gradient.new()
		p.color_ramp.set_color(1, Color(1, 1, 1, 0))
		_visual.add_child(p)
		p.emitting = true
		get_tree().create_timer(2.0).timeout.connect(p.queue_free)


func get_core_type() -> String:
	return core_type

func is_defense_target() -> bool:
	return core_type == "keep" and alive and current_hp > 0

func get_defense_bounds() -> AABB:
	var bounds := AABB(global_position, Vector3.ZERO)
	for child in get_children():
		if child is CollisionShape3D:
			var size: Vector3 = (child.shape as BoxShape3D).size
			bounds = bounds.merge(child.global_transform * AABB(-size / 2, size))
	return bounds

func get_defense_distance(point: Vector3) -> float:
	var bounds := get_defense_bounds()
	var nearest := Vector3(clampf(point.x, bounds.position.x, bounds.end.x), point.y, clampf(point.z, bounds.position.z, bounds.end.z))
	return WorldCoords3D.distance_xz(point, nearest)

func get_defense_attack_point(point: Vector3) -> Vector3:
	var bounds := get_defense_bounds().grow(NavigationPolicy3D.NAV_BAKE_RADIUS_UNITS + 0.25)
	return Vector3(clampf(point.x, bounds.position.x, bounds.end.x), WorldCoords3D.GROUND_Y, clampf(point.z, bounds.position.z, bounds.end.z))

func take_damage(amount: int) -> void:
	if not is_defense_target() or amount <= 0:
		return
	current_hp = maxi(0, current_hp - amount)
	set_visual_integrity(float(current_hp) / maxf(max_hp, 1))
	health_changed.emit(current_hp, max_hp)
	if current_hp == 0:
		alive = false
		for shape in find_children("*", "CollisionShape3D", true, false):
			if shape.get_parent() is StaticBody3D:
				shape.get_parent().remove_child(shape)
				shape.queue_free()
		NavigationPolicy3D.request_rebuild_debounced(get_tree())
		_time.set_time_scale(_time.TIME_SCALE_PAUSE)
		defense_failed.emit(self)


## TASK-022-2: 여관은 InnCapacity(데이터 기반 업그레이드 레벨)를 레벨 소스로 사용한다.
## 그 외 핵심 건물은 여전히 업그레이드 미구현이므로 1을 유지한다(2D와 동일 계약).
func get_level() -> int:
	if core_type == "inn":
		return (Engine.get_main_loop() as SceneTree).root.get_node("InnCapacity").get_level()
	return 1


func get_building_label() -> String:
	return String(LABELS.get(core_type, LABELS["tavern"]))


func get_interact_prompt() -> String:
	return "%s (Lv.%d)" % [get_building_label(), get_level()]
