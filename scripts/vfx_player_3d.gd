class_name VfxPlayer3D
extends Sprite3D

const EFFECTS := {
	"hit_spark": {"dir": "hit_spark", "file": "shared-hit-spark"},
	"heal": {"dir": "heal", "file": "shared-heal-pillar"},
	"crescent_slash": {"dir": "crescent_slash", "file": "shared-crescent-slash"},
	"fireball_explosion": {"dir": "fireball_explosion", "file": "shared-fireball-explosion"},
	"critical_burst": {"dir": "critical_burst", "file": "shared-critical-burst"},
	"buff_aura": {"dir": "buff_aura", "file": "shared-buff-aura"},
	"debuff_effect": {"dir": "debuff_effect", "file": "shared-debuff-effect"},
	"frost_nova": {"dir": "frost_nova", "file": "shared-frost-nova"},
	"barrier": {"dir": "barrier", "file": "shared-barrier"},
	"ground_slam": {"dir": "ground_slam", "file": "shared-ground-slam"},
	"piercing_thrust": {"dir": "piercing_thrust", "file": "shared-piercing-thrust"},
	"arrow_rain": {"dir": "arrow_rain", "file": "shared-arrow-rain"},
}
const PIXEL_SIZE := 0.125

var effect_name := ""
var _frames: Array[Rect2] = []
var _durations: Array[float] = []
var _frame_index := 0
var _timer := 0.0
var _loops_left := 1


static func play(id: String, world_pos: Vector3, parent: Node, loops: int = 1) -> VfxPlayer3D:
	if not EFFECTS.has(id) or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var player := new()
	player.effect_name = id
	if not player._setup(EFFECTS[id], loops):
		player.free()
		return null
	parent.add_child(player)
	player.global_position = world_pos
	player.add_to_group("vfx_players_3d")
	return player


func _setup(info: Dictionary, loops: int) -> bool:
	var base := "res://assets/vfx/common_effects/%s/%s" % [info["dir"], info["file"]]
	if not FileAccess.file_exists(base + ".json"):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
	if not parsed is Dictionary or not parsed.get("frames") is Array or parsed["frames"].is_empty():
		return false
	if ResourceLoader.exists(base + ".png"):
		texture = load(base + ".png") as Texture2D
	if texture == null:
		var image := Image.load_from_file(base + ".png")
		if image == null or image.is_empty():
			return false
		texture = ImageTexture.create_from_image(image)
	for item in parsed["frames"]:
		var rect: Dictionary = item.get("frame", {})
		var region := Rect2(rect.get("x", 0), rect.get("y", 0), rect.get("w", 0), rect.get("h", 0))
		var duration := float(item.get("duration", 0)) / 1000.0
		if region.size.x <= 0 or region.size.y <= 0 or duration <= 0 or not Rect2(Vector2.ZERO, texture.get_size()).encloses(region):
			return false
		_frames.append(region)
		_durations.append(duration)
	var meta: Dictionary = parsed.get("meta", {})
	var anchor: Dictionary = meta.get("anchor", {"x": _frames[0].size.x * 0.5, "y": _frames[0].size.y * 0.5})
	centered = false
	offset = Vector2(-float(anchor["x"]), float(anchor["y"]) - _frames[0].size.y)
	pixel_size = PIXEL_SIZE
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	shaded = false
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	region_enabled = true
	region_rect = _frames[0]
	_loops_left = maxi(1, loops)
	return true


func _process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	_timer += delta
	while _timer >= _durations[_frame_index]:
		_timer -= _durations[_frame_index]
		_frame_index += 1
		if _frame_index >= _frames.size():
			_loops_left -= 1
			if _loops_left <= 0:
				queue_free()
				return
			_frame_index = 0
		region_rect = _frames[_frame_index]
