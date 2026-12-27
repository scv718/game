extends Node3D

## 주점 손님과 주인. 전장용 기울기·무기·전투 처리는 쓰지 않고, 자리의 +Z 방향을 바라본다.
const Motion := preload("res://scripts/tavern_motion_3d.gd")
const HEIGHT := 1.65
const RESIDENTS := "res://assets/production/village_people/"
const HOST := "resident_elder"
# 이브의 주점 의상은 마을 인물과 뼈대를 공유한다. 전용 리그가 생기면 해당 모델을 우선한다.
const EVE_RIG := "resident_redhair"
const EVE_MESH := "res://assets/production/tavern_guests/field_alchemist.res"

var player: AnimationPlayer
var look: String
var model_key: String
var _rest_yaw := 0.0
var motion := Motion.new()
var _attentive := false


## 마을 주민은 별도 동작 파일을 쓴다. 겉옷의 가중치를 수정한 용병은 전장과 같은 몸체를 쓴다.
static func asset_paths(key: String) -> Array[String]:
	if key != HOST:
		var adjusted := MercModel3D.DIR + "motions/skins/" + key + ".glb"
		if ResourceLoader.exists(adjusted):
			return [adjusted]
		var original := MercModel3D.DIR + key + ".glb"
		if ResourceLoader.exists(original):
			return [original]
	var person := key if key.begins_with("resident_") else EVE_RIG
	var paths: Array[String] = [RESIDENTS + person + ".glb", RESIDENTS + "motion/" + person + ".res"]
	if key == "field_alchemist":
		paths.append(EVE_MESH)
	return paths


func setup(key: String, seat_index: int, with_mug := true) -> void:
	look = key
	var paths := asset_paths(key)
	model_key = paths[0].get_file().get_basename()
	var model := (load(paths[0]) as PackedScene).instantiate() as Node3D
	# 녹시아 원본은 재생기가 없다. 주점은 인사·잔 동작만 쓰고 전투 장비는 연결하지 않는다.
	if key == "eclipse_noxia":
		var hook := load("res://scripts/legend_motion/eclipse_noxia/entry.gd") as Script
		hook.call("prepare", model)
	if paths.has(EVE_MESH):
		var body := model.get_node("Armature/Skeleton3D/" + EVE_RIG) as MeshInstance3D
		body.mesh = load(EVE_MESH) as ArrayMesh
	var pivot := Node3D.new()
	pivot.rotation.y = -PI / 2.0
	add_child(pivot)
	pivot.add_child(model)
	for sphere in model.find_children("Icosphere*", "MeshInstance3D", true, false):
		sphere.free()
	var bounds := AABB()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var local_box: AABB = (pivot.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		bounds = local_box if bounds.size == Vector3.ZERO else bounds.merge(local_box)
		mesh.extra_cull_margin = bounds.size.y
	if paths[0].begins_with(MercModel3D.DIR):   # 용병은 필드·던전과 같은 색 보정
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			MercModel3D.grade(mesh, null, true)   # 방 조명 음영은 살리고 색만 보정. 외곽선은 원근 카메라에서 비껴 보여 뺐다
	var factor := HEIGHT / maxf(0.001, bounds.size.y)
	model.scale *= factor
	var center := bounds.get_center()
	model.position -= Vector3(center.x, bounds.position.y, center.z) * factor

	player = model.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var bank := load(paths[1]) as AnimationLibrary if paths.size() > 1 else player.get_animation_library(&"")
	# 공격·이동과 같은 리소스를 쓰는 본편 인물의 애니메이션은 바꾸지 않는다.
	var idle := bank.get_animation(&"idle").duplicate() as Animation
	idle.loop_mode = Animation.LOOP_LINEAR
	var library := AnimationLibrary.new()
	library.add_animation(&"idle", idle)
	if player.has_animation_library(&""):
		player.remove_animation_library(&"")
	player.add_animation_library(&"", library)
	player.play(&"idle")
	player.speed_scale = 0.78 + 0.04 * ((seat_index + 3) % 5)
	player.seek(fposmod(0.618 * (seat_index + 2), 1.0) * idle.length, true)
	motion.name = "TavernMotion"
	add_child(motion)
	motion.setup(model, player, model_key, seat_index, with_mug)
	_rest_yaw = (0.16 if seat_index in [0, 2] else -0.16) if seat_index >= 0 else 0.0
	rotation.y = _rest_yaw


func face_player(active: bool) -> void:
	if _attentive != active:
		_attentive = active
		motion.set_engaged(active)


func _process(delta: float) -> void:
	var target_yaw := _rest_yaw
	if _attentive:
		var eye := get_parent_node_3d().to_local(get_viewport().get_camera_3d().global_position)
		target_yaw = atan2(eye.x, eye.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-8.0 * delta))
