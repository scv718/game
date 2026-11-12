extends RefCounted

const DIRECTORY := "res://ui/icons/items/"

static func texture_for(id: String) -> Texture2D:
	var path := DIRECTORY + id + ".png"
	if ResourceLoader.exists(path, "Texture2D"):
		return load(path) as Texture2D
	return null

static func inline_icon(id: String) -> String:
	var path := DIRECTORY + id + ".png"
	if ResourceLoader.exists(path, "Texture2D"):
		return "[img=20x20]" + path + "[/img] "
	return ""

static func add_icon(parent: Control, id: String, size: int) -> void:
	var texture := texture_for(id)
	if texture == null:
		return
	var icon := TextureRect.new()
	icon.texture = texture
	icon.custom_minimum_size = Vector2(size, size)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
