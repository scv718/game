extends RefCounted

const DIRECTORY := "res://ui/icons/items/"

static func texture_for(id: String) -> Texture2D:
	var path := _icon_path(id)
	return load(path) as Texture2D if not path.is_empty() else null

static func inline_icon(id: String) -> String:
	var path := _icon_path(id)
	return "" if path.is_empty() else "[img=20x20]" + path + "[/img] "


static func _icon_path(id: String) -> String:
	for extension in [".png", ".svg"]:
		var path: String = DIRECTORY + id + extension
		if ResourceLoader.exists(path, "Texture2D"):
			return path
	if id.begins_with("rune_") and id != "rune_steam":
		return _icon_path("rune_steam")
	return DIRECTORY + "meal.png" if id.begins_with("meal_") else ""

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
