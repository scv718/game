extends RefCounted
class_name ActorModel3D

## 통합(2026-10-27): 용병/적 캡슐 placeholder를 low-poly 캐릭터 GLB로 교체한다.
## - 캡슐(BodyVisual)은 숨기기만 한다. 기존 hit flash 재질 경로와 테스트 계약은 그대로 둔다.
## - 아트 GLB는 +Z를 정면으로 export되고, 액터의 yaw 규약(atan2(-x, -z))은 -Z가 정면이므로
##   180도 회전한 피벗 아래에 붙인다. 피벗은 Visual의 자식이라 회전은 기존 코드가 그대로 맡는다.
## - 재질은 툰 확산 + 개별 복제본이라, 같은 모델을 쓰는 다른 액터에 피격 발광이 번지지 않는다.

const MERC := "res://assets/production/lowpoly_chars/merc.glb"
const RAIDER := "res://assets/production/lowpoly_chars/raider.glb"
const VILLAGER := "res://assets/production/lowpoly_chars/villager.glb"
const PIVOT_NAME := "ArtModel"

## AI 생성 몬스터(뼈대 + "walk" 동작 포함, 도트풍 질감). 적 외형 전용이며 전투 stat과 무관하다.
const AI_MONSTER_DIR := "res://assets/production/ai_monsters/rigged_px/"
## 일반 적이 돌아가며 입는 외형(일반 등급 10종).
const AI_COMMON := ["ghoul", "flayed_hound", "rot_zombie", "bone_crawler", "plague_rat",
	"rift_imp", "hollow_cultist", "carrion_crow", "husk", "bog_horror"]
## 몬스터별 키(m). 걷기 동작은 재생 속도 1에서 키 * WALK_STRIDE m/s를 걷도록 만들어져 있다.
const AI_HEIGHT := {
	"ghoul": 1.8, "flayed_hound": 1.2, "rot_zombie": 1.85, "bone_crawler": 1.1, "plague_rat": 0.9,
	"rift_imp": 1.2, "hollow_cultist": 1.8, "carrion_crow": 1.5, "husk": 1.75, "bog_horror": 2.4,
	"death_knight": 2.4, "flesh_abomination": 3.6, "bone_golem": 5.0, "rift_ogre": 4.5, "wraith": 2.8,
	"blood_witch": 1.9, "rift_sovereign": 9.0, "lich_king": 3.5, "abyss_maw": 8.0, "fallen_captain": 3.2,
}
const WALK_ANIM := "walk"
const WALK_STRIDE := 0.75


static func ai_monster_path(id: String) -> String:
	return AI_MONSTER_DIR + id + ".glb"


## AI 몬스터를 붙인다. 도트 렌더에 맞게 질감을 번짐 없이(가장 가까운 텍셀) 찍는다.
## 반환: 걷기 AnimationPlayer(없으면 null). 모델 로드에 실패하면 캡슐이 그대로 남는다.
static func attach_ai_monster(visual: Node3D, body_mesh: MeshInstance3D, id: String) -> AnimationPlayer:
	var pivot := attach(visual, body_mesh, ai_monster_path(id))
	if pivot == null:
		return null
	_nearest(pivot)
	var found := pivot.find_children("*", "AnimationPlayer", true, false)
	if found.is_empty():
		return null
	var player := found[0] as AnimationPlayer
	if not player.has_animation(WALK_ANIM):
		return null
	player.get_animation(WALK_ANIM).loop_mode = Animation.LOOP_LINEAR
	return player


## 이동 속도(m/s)에 맞춰 걷기 재생 속도를 바꾸고, 멈추면 일시정지한다(공격·대기 중 제자리 걸음 방지).
static func update_walk(player: AnimationPlayer, speed: float, height: float) -> void:
	if player == null:
		return
	if speed < 0.05:
		if player.is_playing():
			player.pause()
		return
	player.speed_scale = clampf(speed / maxf(height * WALK_STRIDE, 0.1), 0.4, 3.0)
	if not player.is_playing():
		player.play(WALK_ANIM)


static func _nearest(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var mat := mi.get_surface_override_material(s) as StandardMaterial3D
			if mat != null:
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for c in node.get_children():
		_nearest(c)


## visual 아래에 모델을 붙이고 body_mesh를 숨긴다. 실패하면 캡슐을 그대로 둔다.
static func attach(visual: Node3D, body_mesh: MeshInstance3D, glb_path: String) -> Node3D:
	if visual == null or not ResourceLoader.exists(glb_path):
		return null
	var scene := load(glb_path) as PackedScene
	if scene == null:
		return null
	var pivot := Node3D.new()
	pivot.name = PIVOT_NAME
	pivot.rotation.y = PI
	pivot.add_child(scene.instantiate())
	visual.add_child(pivot)
	_toon(pivot)
	if body_mesh != null:
		body_mesh.visible = false
	return pivot


## 피격 발광을 모델 재질에도 반영한다(모델이 없으면 아무것도 안 한다).
static func set_flash(visual: Node3D, on: bool, color: Color = Color(0.9, 0.15, 0.1)) -> void:
	var pivot := visual.get_node_or_null(PIVOT_NAME) if visual != null else null
	if pivot != null:
		_flash(pivot, on, color)


static func _flash(node: Node, on: bool, color: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for s in mi.get_surface_override_material_count():
			var mat := mi.get_surface_override_material(s) as StandardMaterial3D
			if mat != null:
				mat.emission_enabled = on
				mat.emission = color
	for c in node.get_children():
		_flash(c, on, color)


static func _toon(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var base := mi.mesh.surface_get_material(s)
				var mat := (base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
				mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				mat.roughness = 1.0
				mi.set_surface_override_material(s, mat)
	for c in node.get_children():
		_toon(c)
