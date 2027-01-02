extends Node3D

const DIRECTORY := "res://assets/production/damage_states/"
const GATE_RUINS := preload("res://assets/production/damage_states/gate_0.glb")

var role := ""
var damage_state := 100
var integrity := 1.0
var _model: Node3D
var _original: Node3D
var _owner: Node3D
var _replace_standing := false

func configure(source: Node3D, family: String, replace_standing: bool = false) -> void:
	_owner = source
	role = family
	_replace_standing = replace_standing
	_original = source.get_node_or_null("Visual")
	name = "DamagePresentation"
	_update_model()

func set_integrity(value: float) -> void:
	integrity = clampf(value, 0.0, 1.0)
	var next := 0 if integrity <= 0.0 else (30 if integrity <= 0.3 else (70 if integrity <= 0.7 else 100))
	if next != damage_state:
		damage_state = next
		_update_model()
	_update_visibility()

func _update_model() -> void:
	if is_instance_valid(_model):
		remove_child(_model)
		_model.queue_free()
	_model = null
	var path := "%s%s_%d.glb" % [DIRECTORY, role, damage_state]
	var item := "%s_%d" % [role, damage_state]
	var replaced := damage_state < 100 or _replace_standing
	if replaced and CityArt3D.mesh("builds", item) != null:
		var body := MeshInstance3D.new()
		body.name = item + "_Mesh"
		_model = Node3D.new()
		_model.add_child(body)
		add_child(_model)
		CityArt3D.dress(_model, item)
	elif replaced and ResourceLoader.exists(path):
		var scene: PackedScene = GATE_RUINS if role == "gate" and damage_state == 0 else load(path)
		_model = scene.instantiate() as Node3D
		add_child(_model)
		BuildingDressing3D._toon_no_shadow(_model)
	if role == "gate" and _model != null:
		var frame := _owner.get_node_or_null("Visual/BodyMesh") as MeshInstance3D
		if frame != null and frame.mesh != null:
			var dimensions := frame.mesh.get_aabb().size
			if dimensions.z > dimensions.x:
				_model.rotation.y = PI / 2
				_model.scale = Vector3(dimensions.z / 6.0, dimensions.y / 4.0, dimensions.x / 2.0)
			else:
				_model.scale = Vector3(dimensions.x / 6.0, dimensions.y / 4.0, dimensions.z / 2.0)
	_update_visibility()

func _update_visibility() -> void:
	var open_gate: bool = role == "gate" and _owner.has_method("is_open") and _owner.is_open()
	if is_instance_valid(_original):
		_original.visible = not is_instance_valid(_model)
	if is_instance_valid(_model):
		_model.visible = not open_gate or damage_state == 0

static func attach(source: Node3D, family: String, replace_standing: bool = false) -> Node3D:
	var existing := source.get_node_or_null("DamagePresentation")
	if existing != null:
		return existing
	var presentation := load("res://scripts/building_damage_visual_3d.gd").new() as Node3D
	source.add_child(presentation)
	presentation.configure(source, family, replace_standing)
	return presentation
