extends MeshInstance3D
## 화염구와 관통 화살의 준비(2026-12-25): 발사 직전 무기 끝에 불덩이가 부풀거나 빛살이 조여든다. 발사하거나 취소하면 바로 사라진다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const FIREBALL := preload("res://scripts/vfx/skill_fireball.gd")
const PIERCE := preload("res://scripts/vfx/skill_pierce.gd")
const CHAIN := preload("res://scripts/vfx/skill_chain.gd")
const LEAD := 0.3
var model: Node3D
var fire := false


## 다음 발사가 화염구나 관통 화살이면 모으기를 붙인다. 모으는 중이면 true.
static func begin(actor: MercenaryActor3D, lead: float) -> bool:
	var m := actor._model3d
	if m.has_node(^"SkillGather"):
		return true
	if lead > LEAD or ElementSkills3D.PRO.legacy or m.get("weapon_hand") == null:
		return false
	var def := CHAIN.next_skill(actor, lead)
	var is_fire: bool = def.get("kind") == "proj_aoe" and def.get("element") == "fire"
	if not is_fire and not (def.get("kind") == "line" and def.get("arrows", false)):
		return false
	var g := new()
	g.name = &"SkillGather"
	g.model = m
	g.fire = is_fire
	m.add_child(g)
	return true


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if fire:
		mesh = FIREBALL.ball_mesh()
		set_instance_shader_parameter(&"tail", 0.0)
	else:
		mesh = QuadMesh.new()
		material_override = PIERCE._material("gather")
	add_to_group(&"skill_vfx_3d")
	_process(0.0)


func _process(_delta: float) -> void:
	var lead: float = model.time_to_release()
	if lead <= 0.0:
		queue_free()
		return
	var p := clampf(1.0 - lead / LEAD, 0.0, 1.0)
	var view := Geo.view(model)
	var size := FIREBALL.SIZE * lerpf(0.25, 1.05, p) if fire else 3.6
	global_transform = Transform3D(view.scaled(Vector3.ONE * size), Contact.tip(model) + view.z * 0.8)
	if fire:
		set_instance_shader_parameter(&"now", (1.0 - p) * -LEAD)
		set_instance_shader_parameter(&"power", smoothstep(0.0, 0.4, p))
	else:   # 터지는 빛살을 거꾸로 돌리면 바깥에서 화살촉으로 조여든다
		set_instance_shader_parameter(&"t", lerpf(0.75, 0.12, p))
