extends StaticBody3D
class_name TorchPost3D

## 횃불대(2026-11-23 사용자: 야간전에는 횃불이 있어야 한다).
## - 낮에 목재 TownBuilder3D.COSTS["torch"]로 짓는다. 밤에 둘레 LIGHT_RADIUS를 밝힌다(NightLight3D).
##   불빛 안의 적은 또렷이 보이고 아군 궁수·마법사가 제 사거리로 쏜다.
## - 체력 HP. 일반 공성 탐색에는 들지 않고, 암살자가 일부러 꺼뜨리러 온다(EnemyActor3D._snuff_target).
##   꺼지면(체력 0) 불빛이 사라지고 쓰러진 모양이 된다. 낮에 클릭해 다시 세운다(SiegeTarget3D 수리).

const GROUP := "torch_posts_3d"
const MODEL := preload("res://assets/production/lowpoly_env/torch.glb")
const MODEL_SCALE := 2.2
const LIGHT_RADIUS := 10.0
const LIGHT_HEIGHT := 4.4
const ENERGY := 4.2
const HP := 60
const FIRE := Color(1.0, 0.64, 0.34)
const REBUILD := {"wood": 3}
const REPAIR_WOOD := 4

var _light: OmniLight3D
var _flicker := 0.0
var _flame: MeshInstance3D


func _ready() -> void:
	name = "TorchPost"
	add_to_group(GROUP)
	collision_layer = CollisionLayers3D.BUILDING
	collision_mask = 0
	set_meta(SiegeTarget3D.META_MAX, HP)
	set_meta("footprint", Vector2(1.2, 1.2))
	if get_node_or_null("Model") == null:
		var model := MODEL.instantiate() as Node3D
		model.name = "Model"
		model.scale = Vector3.ONE * MODEL_SCALE
		add_child(model)
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if get_node_or_null("Shape") == null:
		var shape := CylinderShape3D.new()
		shape.radius = 0.45
		shape.height = 3.0
		var cs := CollisionShape3D.new()
		cs.name = "Shape"
		cs.shape = shape
		cs.position = Vector3(0, 1.5, 0)
		add_child(cs)
	_light = OmniLight3D.new()
	_light.name = "Light"
	_light.position = Vector3(0, LIGHT_HEIGHT, 0)
	_light.light_color = FIRE
	_light.light_energy = ENERGY
	_light.omni_range = LIGHT_RADIUS + 2.0
	_light.omni_attenuation = 1.1
	_light.shadow_enabled = false
	add_child(_light)
	NightLight3D.register(_light, LIGHT_RADIUS)
	# 위에서 내려다봐도 보이게 불꽃(빛을 받지 않는 주황 공)을 얹는다. 꺼지면 숨는다.
	_flame = MeshInstance3D.new()
	_flame.name = "Flame"
	var ball := SphereMesh.new()
	ball.radius = 0.75
	ball.height = 1.5
	ball.radial_segments = 8
	ball.rings = 4
	_flame.mesh = ball
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.72, 0.3)
	_flame.material_override = mat
	_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flame.position = Vector3(0, LIGHT_HEIGHT - 0.4, 0)
	add_child(_flame)
	# 바닥 돌 받침(위에서 횃불대 자리가 읽히게).
	var base := MeshInstance3D.new()
	base.name = "Base"
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.15
	disc.height = 0.35
	disc.radial_segments = 10
	base.mesh = disc
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.36, 0.33, 0.3)
	base.material_override = stone
	base.position = Vector3(0, 0.17, 0)
	add_child(base)
	_flicker = randf() * TAU
	_refresh()


func _process(delta: float) -> void:
	_refresh()
	if _light.visible:
		_flicker += delta * 9.0
		_light.light_energy = ENERGY + sin(_flicker) * 0.3 + sin(_flicker * 2.3) * 0.15
		_flame.scale = Vector3.ONE * (1.0 + sin(_flicker * 1.7) * 0.08)


## 밤이고 서 있으면 불을 켠다.
func _refresh() -> void:
	var on := not is_snuffed() and NightLight3D.is_night(get_tree())
	if _light.visible != on:
		_light.visible = on
	_flame.visible = not is_snuffed()


func is_snuffed() -> bool:
	return SiegeTarget3D.is_destroyed(self)


## 지금 타고 있는가(꺼진 직후 프레임에도 바로 맞게 상태로 판단한다).
func is_burning() -> bool:
	return _light != null and not is_snuffed() and NightLight3D.is_night(get_tree())
