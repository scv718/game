extends RefCounted

const DIRECTORY := "res://assets/production/map_rework/"
static var _textures: Dictionary = {}

static func texture_for(id: String) -> Texture2D:
	if not _textures.has(id):
		var path := DIRECTORY + id + ".png"
		_textures[id] = load(path) if ResourceLoader.exists(path, "Texture2D") else null
	return _textures[id] as Texture2D

static func add_sprite(parent: Node3D, id: String, at: Vector3, size: Vector2,
		billboard := true, yaw := 0.0) -> MeshInstance3D:
	var texture := texture_for(id)
	if texture == null:
		return null
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	if billboard:
		material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		material.billboard_keep_scale = true
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = material
	if billboard:
		quad.center_offset = Vector3(0.0, size.y * 0.43, 0.0)
	var node := MeshInstance3D.new()
	node.name = id.to_pascal_case()
	node.mesh = quad
	node.position = at
	node.rotation = Vector3(0.0 if billboard else -PI / 2, yaw, 0.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
