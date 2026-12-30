extends RefCounted

const ROOT := "res://herbal_art/"

static func icon_path(id: String) -> String:
	var path := ROOT + "icons/" + id + ".res"
	return path if ResourceLoader.exists(path, "Texture2D") else ""


static func model_for(id: String) -> PackedScene:
	var path := ROOT + "models/" + id + ".res"
	return load(path) as PackedScene if ResourceLoader.exists(path, "PackedScene") else null
