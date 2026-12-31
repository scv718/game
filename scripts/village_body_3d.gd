extends Node3D
class_name VillageBody3D

## 마을 인물의 +X 정면, 78관절 리그와 48fps 원본 동작. 위치와 이동 경로는 부모가 맡는다.
const DIR := "res://assets/production/village_people/"
const HEIGHT := 8.625 * WorldCoords3D.ACTOR_SCALE
const RUN_STRIDE := 1.56
const TILT := deg_to_rad(30.0)
# 지면에 닿은 쪽 발끝이 원본 보행 한 주기에 뒤로 이동하는 거리(월드 단위, 배율 1 기준). tools/bake_gait.gd의 travel.
const STRIDE := {
	"resident_farmer": 4.702, "resident_housewife": 3.661, "resident_elder": 3.373,
	"resident_porter": 5.047, "resident_redhair": 3.716, "resident_granny": 3.732,
}

var look: String
var body: Node3D
var skeleton: Skeleton3D
var player: AnimationPlayer
var unit: float
var _yaw := 0.0
var _tilt := TILT
var _stride := 4.65


static func has_model(key: String) -> bool:
	return ResourceLoader.exists(DIR + key + ".glb") and ResourceLoader.exists(DIR + "motion/" + key + ".res")


static func resident(visual: Node3D, key: String, index: int) -> VillageBody3D:
	if not STRIDE.has(key) or not has_model(key):
		return null
	var person := VillageBody3D.new()
	person.name = "ResidentBody"
	visual.add_child(person)
	if not person.setup(key, fposmod(index * 0.763932, 2.0)):
		person.free()
		return null
	person.face(-PI * 0.5, 0.0)
	return person


static var _held := {}   # 사람 모델 8종(약 15MB). 들고 있지 않으면 아침마다 모두 다시 읽어 멈춘다


func setup(key: String, phase: float, track := "") -> bool:
	if not _held.has(key):
		_held[key] = [load(DIR + key + ".glb"), load(DIR + "motion/" + key + ".res")]
	var model := _held[key][0] as PackedScene
	var bank := _held[key][1] as AnimationLibrary
	if model == null or bank == null or not bank.has_animation(&"idle") or not bank.has_animation(&"walk"):
		return false
	look = key
	_stride = STRIDE.get(key, _stride) * WorldCoords3D.ACTOR_SCALE
	body = model.instantiate() as Node3D
	add_child(body)
	# 첫 재생 때 AnimationMixer가 모든 트랙의 경로를 저장한다.
	if not track.is_empty():
		var socket := Node3D.new()
		socket.name = track
		body.add_child(socket)
	skeleton = body.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	player = body.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if skeleton == null or player == null:
		return false
	var mesh := skeleton.get_node_or_null(look) as MeshInstance3D
	if mesh == null or mesh.get_aabb().size.y < 0.01:
		return false
	unit = HEIGHT / mesh.get_aabb().size.y
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	if player.has_animation_library(&""):
		player.remove_animation_library(&"")
	if player.add_animation_library(&"", bank) != OK:
		return false
	player.play(&"idle")
	player.seek(phase, true)
	return true


func face(yaw: float, delta: float) -> void:
	_yaw = yaw if delta <= 0.0 else lerp_angle(_yaw, yaw, 1.0 - exp(-15.0 * delta))
	var camera := get_viewport().get_camera_3d()
	var right := camera.global_basis.x.normalized() if camera != null else Vector3.RIGHT
	global_basis = (Basis(right, -_tilt) * Basis(Vector3.UP, _yaw)).scaled(Vector3.ONE * unit * float(get_parent().get_meta(&"grow", 1.0)))


func step(direction: Vector3, speed: float, delta: float) -> void:
	face(atan2(-direction.z, direction.x), delta)
	locomotion(speed, delta)


func locomotion(speed: float, delta: float) -> void:
	var clip := &"idle"
	if speed > 0.05:
		clip = &"walk"
	var stride := _stride
	if speed > 5.8 and player.has_animation(&"run"):
		clip = &"run"
		stride = RUN_STRIDE * unit
	if player.current_animation != clip:
		player.play(clip, 0.11)
	player.speed_scale = 1.0 if clip == &"idle" else clampf(speed / stride, 0.5, 2.9)
	player.advance(delta)
