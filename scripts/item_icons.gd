extends RefCounted

const HerbalArt := preload("res://scripts/herbal_art.gd")
const DIRECTORY := "res://ui/icons/items/"
const Meals := preload("res://scripts/meal_catalog.gd")
static var _meal_icons := {}

static func texture_for(id: String) -> Texture2D:
	if Meals.is_meal(id):
		var baked := "res://food_assets/icons/" + id + ".png"
		if _meal_icons.has(id):
			return _meal_icons[id]
		if FileAccess.file_exists(baked):
			var source := Image.load_from_file(baked)
			if source != null and not source.is_empty():
				var texture := ImageTexture.create_from_image(source)
				_meal_icons[id] = texture
				return texture
	var path := _icon_path(id)
	return load(path) as Texture2D if not path.is_empty() else null

static func inline_icon(id: String) -> String:
	var path := _icon_path(id)
	return "" if path.is_empty() else "[img=20x20]" + path + "[/img] "


static func _icon_path(id: String) -> String:
	var raw := id.trim_prefix("potion:")
	var herbal := HerbalArt.icon_path(raw)
	if not herbal.is_empty():
		return herbal
	for extension in [".png", ".svg"]:
		var path: String = DIRECTORY + raw + extension
		if ResourceLoader.exists(path, "Texture2D"):
			return path
	if PotionData.is_known(raw):
		match PotionData.DEFINITIONS[raw].category:
			"방어":
				return DIRECTORY + "iron_skin_tonic.png"
			"강화":
				return DIRECTORY + "strength_draught.png"
		return DIRECTORY + "healing_potion.png"
	if raw.begins_with("herb_"):
		return _icon_path("herb")
	var legacy := Meals.legacy_icon(id)
	if not legacy.is_empty():
		return DIRECTORY + legacy + ".png"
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
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
