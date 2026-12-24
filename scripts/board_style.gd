extends StyleBox

## 시간판 HUD(2026-12-22)의 나무판. 낮에는 갈색, 밤에는 남보라로 같은 판이 바뀐다.
## 글꼴·초상·작은 버튼 모양처럼 HUD 조각들이 함께 쓰는 것도 여기 둔다.

const Self := preload("res://scripts/board_style.gd")
const BODY: Font = preload("res://ui/fonts/IBMPlexSansKR-Medium.ttf")
const HEAD_FILE: Font = preload("res://ui/fonts/Hahmlet.ttf")
const WOOD := {
	false: {"d": Color("2a1810"), "m": Color("6b4226"), "l": Color("96633a"), "h": Color("c08a52"), "b": Color("e0b45c")},
	true: {"d": Color("0f1018"), "m": Color("2f3244"), "l": Color("474b62"), "h": Color("6d7290"), "b": Color("b48cf0")},
}
const BONE := Color("f5ecd8")
const TORCH := Color("ffd27a")
const GHOST := Color("86e6d6")
const GOOD := Color("c9e8a4")
const BAD := Color("ff9d8c")
const DARK_TEXT := Color("23140b")
const RAID := {"d": Color("2a0d12"), "m": Color("6d2029"), "h": Color("a84450")}
const GRADES := {"common": Color("b9ad98"), "rare": Color("6fa8dc"), "unique": Color("a87fe0"), "epic": Color("e0793f"), "legendary": Color("e8615a")}

static var night := false
static var _head: FontVariation
static var _grain := {}
static var _faces := {}   # 직접 그리는 휘장이 다음 다시 그리기까지 그림을 붙들고 있어야 한다
static var _boxes: Array[WeakRef] = []

## 판 무늬 없이 한 색으로 칠한다(정보 창). 알파가 0이면 나뭇결.
var plain := Color.TRANSPARENT
var raid := false
## 위 판에 매단 것처럼 고리 두 개를 그린다.
var pins := false
var line := 3.0
## 0보다 크면 천장에서 내려온 밧줄 두 가닥의 길이(건물 안에 매단 판).
var rope := 0.0


static func wood(pad: float, thick := 3.0) -> StyleBox:
	var box := Self.new()
	box.line = maxf(2.0, roundf(thick))
	box.content_margin_left = pad
	box.content_margin_right = pad
	box.content_margin_top = pad + box.line
	box.content_margin_bottom = pad
	_boxes.append(weakref(box))
	return box


## 낮밤이 바뀌면 이미 붙어 있는 판을 모두 다시 그린다.
static func set_night(value: bool) -> void:
	night = value
	_boxes = _boxes.filter(func(ref): return ref.get_ref() != null)
	for ref in _boxes:
		ref.get_ref().emit_changed()


static func tone(key: String) -> Color:
	return WOOD[night][key]


static func head() -> Font:
	if _head == null:
		_head = FontVariation.new()
		_head.base_font = HEAD_FILE
		_head.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600}
	return _head


static func flat(color: Color, pad := 4.0, edge := Color.TRANSPARENT, width := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_content_margin_all(pad)
	box.anti_aliasing = false
	return box


## 3D로 찍은 얼굴이 있으면 그것, 없으면 도트 시트의 얼굴.
static func portrait(look: String) -> Texture2D:
	if not _faces.has(look):
		_faces[look] = _load_portrait(look)
	return _faces[look]


static func _load_portrait(look: String) -> Texture2D:
	var path := "res://ui/portraits/%s.png" % look
	var atlas := AtlasTexture.new()
	if ResourceLoader.exists(path):
		atlas.atlas = load(path)
		atlas.region = Rect2(26, 14, 140, 140)   # 192칸 그림에서 얼굴만
		return atlas
	if not ResourceLoader.exists(MercSprite3D.sheet_path(look)):
		return null
	atlas.atlas = load(MercSprite3D.sheet_path(look))
	atlas.region = MercSprite3D.portrait_region(atlas.atlas)
	return atlas


static func _texture() -> ImageTexture:
	if _grain.has(night):
		return _grain[night]
	var tones: Dictionary = WOOD[night]
	var image := Image.create(96, 34, false, Image.FORMAT_RGBA8)
	image.fill(tones.m)
	for y in [0, 17]:
		image.fill_rect(Rect2i(0, y, 96, 1), tones.l)
		image.fill_rect(Rect2i(0, y + 16, 96, 1), tones.m.lerp(tones.d, 0.6))
		for i in 16:
			var x: int = (i * 37 + y * 5) % 96
			image.fill_rect(Rect2i(x, y + 2 + i * 5 % 13, 5 + i * 5 % 11, 1), tones.m.lerp(tones.l, 0.27) if i % 2 else tones.m.lerp(tones.d, 0.2))
	image.resize(288, 102, Image.INTERPOLATE_NEAREST)
	_grain[night] = ImageTexture.create_from_image(image)
	return _grain[night]


func _draw(item: RID, rect: Rect2) -> void:
	var tones: Dictionary = RAID if raid else WOOD[night]
	var fill := func(area: Rect2, color: Color): RenderingServer.canvas_item_add_rect(item, area, color)
	if rope > 0.0:
		for x in [rect.position.x + rect.size.x * 0.12, rect.end.x - rect.size.x * 0.12]:
			fill.call(Rect2(x - line, rect.position.y - rope, line * 2, rope), tone("d"))
			fill.call(Rect2(x - line / 2, rect.position.y - rope, line, rope), tone("h"))
	fill.call(Rect2(rect.position + Vector2(0, line + 1), rect.size), Color(0, 0, 0, 0.32))
	fill.call(rect, tones.d)
	var inside := rect.grow(-line)
	if raid:
		fill.call(inside, tones.m)
	elif plain.a > 0.0:
		fill.call(inside, Color("282b3a") if night else plain)
	else:
		RenderingServer.canvas_item_add_texture_rect(item, inside, _texture().get_rid(), true)
	fill.call(Rect2(inside.position, Vector2(inside.size.x, line)), tones.h)
	if pins:
		var brass := tone("b")
		for x in [rect.position.x + 22.0, rect.end.x - 25.0]:
			fill.call(Rect2(x - 1, rect.position.y - 11, 5, 15), tone("d"))
			fill.call(Rect2(x, rect.position.y - 10, 3, 13), brass)
