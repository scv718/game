extends StyleBox

## 창 재질(2026-12-31): 나무판·틀·단추·양피지·물건 칸·깃발 탭. 그림은 res://ui/timber (1단위 = 3px)이고,
## 화면 크기에 맞춰 한 번 줄여 둔 것을 9칸으로 나눠 그린다. s = 1단위의 화면 px(1080p에서 1.5).

const Self := preload("res://scripts/timber.gd")
const ROOT := "res://ui/timber/"
const UNIT := 3.0
const MARGIN := {"board": 17.5, "card": 6.0, "plaque": 5.0, "plaque_on": 5.0, "socket": 4.0, "socket_on": 4.0, "paper": 14.0, "slip": 12.0, "round": 0.0, "round_on": 0.0, "plate": 0.0, "plate_on": 0.0}
const HOLLOW := ["board", "card", "plaque", "plaque_on"]

static var _cache := {}
static var _shade: GradientTexture2D

var id := "board"
var s := 1.5
var tint := Color.WHITE
var drop := 0.0   # 그림자 크기(px)
var _held: Array = []   # 그린 그림을 다음 그리기까지 붙든다


static func box(kind: String, unit: float, pad := 0.0, pad_y := -1.0) -> StyleBox:
	var out := Self.new()
	out.id = kind
	out.s = unit
	out.content_margin_left = pad
	out.content_margin_right = pad
	out.content_margin_top = pad if pad_y < 0.0 else pad_y
	out.content_margin_bottom = pad if pad_y < 0.0 else pad_y
	return out


static func texture(kind: String, unit: float) -> Texture2D:
	var key := "%s@%.2f" % [kind, unit]
	if not _cache.has(key):
		if _cache.size() > 160:   # 창 크기를 계속 바꿀 때 쌓이지 않게
			_cache.clear()
		var image := (load(ROOT + kind + ".png") as Texture2D).get_image()
		var side := (Vector2(image.get_size()) * unit / UNIT).round().max(Vector2.ONE)
		image.resize(int(side.x), int(side.y), Image.INTERPOLATE_LANCZOS)
		_cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]


func _draw(item: RID, rect: Rect2) -> void:
	_held.clear()
	paint(item, rect, id, s, tint, drop, _held)


static func paint(item: RID, rect: Rect2, kind: String, unit: float, color := Color.WHITE, shadow := 0.0, held: Array = []) -> void:
	if rect.size.x < 2.0 or rect.size.y < 2.0:
		return
	rect = Rect2(rect.position.round(), rect.size.round())
	if shadow > 0.0:
		var cast := StyleBoxFlat.new()
		cast.bg_color = Color(0.02, 0.02, 0.05, 0.6)
		cast.shadow_color = Color(0.02, 0.02, 0.05, 0.5)
		cast.shadow_size = roundi(shadow)
		cast.shadow_offset = Vector2(0, shadow * 0.45)
		cast.set_corner_radius_all(roundi(3 * unit))
		cast.draw(item, rect.grow(-1))
	if kind in HOLLOW:
		var plank := texture("plank", unit)
		var inside := rect.grow(-2.0 * unit)
		RenderingServer.canvas_item_add_texture_rect(item, inside, plank.get_rid(), true, color)
		RenderingServer.canvas_item_add_texture_rect(item, inside, _fade().get_rid(), false)
		held.append(plank)
	if MARGIN.get(kind, 6.0) == 0.0:   # 둥근 것은 통째로 줄이고 늘린다
		unit = UNIT * rect.size.x / (load(ROOT + kind + ".png") as Texture2D).get_width()
	var face := texture(kind, unit)
	held.append(face)
	var m := float(MARGIN.get(kind, 6.0)) * unit
	m = minf(m, minf(rect.size.x, rect.size.y) * 0.5)
	RenderingServer.canvas_item_add_nine_patch(item, rect, Rect2(Vector2.ZERO, face.get_size()), face.get_rid(), Vector2(m, m), Vector2(m, m),
		RenderingServer.NINE_PATCH_STRETCH, RenderingServer.NINE_PATCH_STRETCH, true, color)


static func _fade() -> Texture2D:
	if _shade == null:
		var ramp := Gradient.new()
		ramp.colors = PackedColorArray([Color(0.35, 0.2, 0.1, 0.10), Color(0.02, 0.01, 0.03, 0.30)])
		_shade = GradientTexture2D.new()
		_shade.gradient = ramp
		_shade.fill_to = Vector2(0, 1)
		_shade.width = 8
		_shade.height = 128
	return _shade
