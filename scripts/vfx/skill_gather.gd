extends MeshInstance3D
## 화염구, 물탄, 화살(관통·조준), 돌 탄환, 바람 칼날, 화염창의 준비(2026-12-25~26): 발사 직전 무기 끝에 불덩이가 부풀거나 빛살이 조여들거나 돌 조각이 뭉친다. 발사하거나 취소하면 바로 사라진다.
const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const Contact := preload("res://scripts/vfx/skill_contact.gd")
const FIREBALL := preload("res://scripts/vfx/skill_fireball.gd")
const PIERCE := preload("res://scripts/vfx/skill_pierce.gd")
const SHOT := preload("res://scripts/vfx/skill_shot.gd")
const CHAIN := preload("res://scripts/vfx/skill_chain.gd")
const LEAD := 0.3
var model: Node3D
var fire := false
var water := false
var stone := false
var shape := ""       # "blade" = 도는 바람 초승달, "lance" = 표적 쪽으로 자라는 불의 창
var small := false   # 조준 사격은 기본 기술이라 빛살이 작다
var pebbles: Array[MeshInstance3D] = []


## 다음 발사가 화염구나 관통 화살이면 모으기를 붙인다. 모으는 중이면 true.
static func begin(actor: MercenaryActor3D, lead: float) -> bool:
	var m := actor._model3d
	if m.has_node(^"SkillGather"):
		return true
	if lead > LEAD or ElementSkills3D.PRO.legacy or m.get("weapon_hand") == null:
		return false
	var def := CHAIN.next_skill(actor, lead)
	var is_water := SHOT.is_water(def) or SHOT.is_spray(def)
	var is_fire: bool = is_water or def.get("kind") == "proj_aoe" and def.get("element") == "fire"
	var is_stone := SHOT.is_stone(def)
	var is_aimed := SHOT.is_aimed(def)
	var shaped := "blade" if SHOT.is_blade(def) or SHOT.is_gust(def) else ("lance" if SHOT.is_lance(def) else "")
	if shaped == "" and not is_fire and not is_stone and not is_aimed and not SHOT.is_snipe(def) and not (def.get("kind") == "line" and def.get("arrows", false)):
		return false
	var g := new()
	g.name = &"SkillGather"
	g.model = m
	g.fire = is_fire
	g.water = is_water
	g.stone = is_stone
	g.small = is_aimed
	g.shape = shaped
	m.add_child(g)
	return true


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if fire:
		mesh = FIREBALL.ball_mesh()
		if water:
			material_override = FIREBALL.water_material()
		set_instance_shader_parameter(&"tail", 0.0)
	elif stone:
		ElementSkills3D._ensure_crystal()
		mesh = ElementSkills3D._rock_mesh
		material_override = ElementSkills3D._rock_mat
		for i in 5:
			pebbles.append(SHOT.rock(self, global_position))
	elif shape == "blade":
		mesh = SHOT.SWEEP._band(200.0)
		material_override = SHOT.material("gale")
		set_instance_shader_parameter(&"front", 1.3)
		set_instance_shader_parameter(&"trail", 2.2)
	elif shape == "lance":
		mesh = QuadMesh.new()
		material_override = SHOT.material("lance")
		set_instance_shader_parameter(&"front", 1.0)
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
	if stone:   # 흩어진 조각이 돌면서 모여들고 가운데 돌이 자란다
		var tip := Contact.tip(model) + view.z * 0.4
		SHOT.place(self, tip, p * 4.0, SHOT.STONE * lerpf(0.15, 1.0, p * p))
		for i in pebbles.size():
			var a := TAU * i / pebbles.size() + p * 5.0
			SHOT.place(pebbles[i], tip + (view.x * cos(a) + view.y * sin(a)) * lerpf(1.7, 0.3, p * p) - view.y * (1.0 - p) * 0.7, p * 9.0 + i, lerpf(0.5, 0.3, p))
		return
	if shape == "blade":   # 지팡이 끝에서 빨라지며 돈다
		var spin := view.rotated(view.z, p * p * 11.0) * Basis(Vector3.RIGHT, 1.2)
		global_transform = Transform3D(spin.scaled(Vector3.ONE * lerpf(0.5, 1.7, p)), Contact.tip(model) + view.z * 0.8)
		set_instance_shader_parameter(&"heat", p)
		return
	if shape == "lance":
		var tip := Contact.tip(model) + view.z * 0.8
		var way := view.x
		var actor := model.get_parent().get_parent() as MercenaryActor3D
		if actor != null and is_instance_valid(actor._target):
			way = Contact.impact(actor._target) - tip
			way = (way - view.z * way.dot(view.z)).normalized()
		var long := lerpf(0.8, 4.6, p * p)
		global_transform = Transform3D(Basis(way * long, view.z.cross(way) * lerpf(0.6, 1.7, p), view.z), tip - way * long * 0.1)
		return
	var size := FIREBALL.SIZE * lerpf(0.25, 1.35 if water else 1.05, p) if fire else (2.6 if small else 3.6)
	global_transform = Transform3D(view.scaled(Vector3.ONE * size), Contact.tip(model) + view.z * 0.8)
	if fire:
		set_instance_shader_parameter(&"now", (1.0 - p) * -LEAD)
		set_instance_shader_parameter(&"power", smoothstep(0.0, 0.4, p))
	else:   # 터지는 빛살을 거꾸로 돌리면 바깥에서 화살촉으로 조여든다
		set_instance_shader_parameter(&"t", lerpf(0.75, 0.12, p))
