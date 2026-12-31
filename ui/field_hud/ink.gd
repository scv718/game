extends RefCounted

## 1080p가 원화의 단위이고, 그림 파일은 그 2배 크기다(큰 화면에서도 또렷하게). 목판과 양피지는 자르거나 늘이지 않는다.
const Style := preload("res://scripts/board_style.gd")
const SHADOW := preload("res://ui/field_hud/silhouette.gdshader")
const ROOT := "res://ui/field_hud/art/"
const CREAM := Color("fff1d5")
const DIM := Color("c6c7d5")
const INK := Color("3a2016")
const BROWN := Color("8a4d1c")
const RUST := Color("9c2f24")
const EDGE := Color("fff0b8")
const BLACK := Color("0d0e18")
const FOCUS := Color("fff0b8")
static var _textures: Dictionary = {}
static var _fonts: Dictionary = {}
static var _shadow: ShaderMaterial


static func art(id: String) -> Texture2D:
	if not _textures.has(id):
		_textures[id] = load(ROOT + id + ".png")
	return _textures[id]


static func art_size(id: String) -> Vector2:
	return art(id).get_size() * 0.5


static func cast_shadow(parent: Control, id: String, at := Vector2.ZERO) -> TextureRect:
	if _shadow == null:
		_shadow = ShaderMaterial.new()
		_shadow.shader = SHADOW
	var mask := TextureRect.new()
	mask.name = "Silhouette"
	mask.show_behind_parent = true
	mask.texture = art(id)
	mask.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mask.size = art_size(id)
	mask.material = _shadow
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mask.position = at
	parent.add_child(mask)
	return mask


static func font(weight: int) -> Font:
	if not _fonts.has(weight):
		var face := FontVariation.new()
		face.base_font = Style.BODY if weight == 0 else Style.HEAD_FILE
		face.fallbacks = [Style.BODY]
		if weight == 0:
			face.variation_embolden = 0.22
		else:
			face.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		_fonts[weight] = face
	return _fonts[weight]


static func width(s: String, px := 14, weight := 0) -> float:
	return font(weight).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## 긴 실제 이름과 저장 데이터는 말줄임하고 전체 표기는 호버에서 제공한다.
static func fit(s: String, room: float, px := 14, weight := 0) -> String:
	if room <= 0 or width(s, px, weight) <= room:
		return s
	var cut := s.length()
	while cut > 0 and width(s.left(cut) + "…", px, weight) > room:
		cut -= 1
	return s.left(cut) + "…"


## 수직 가운데를 기준으로 쓴다. align = -1, 0, 1 순으로 왼쪽, 가운데, 오른쪽.
static func label(c: CanvasItem, xy: Vector2, s: String, px := 14, color := CREAM, weight := 0,
		align := 0, rim := 0, room := 0.0) -> void:
	if s.is_empty():
		return
	var face := font(weight)
	var shown := fit(s, room, px, weight)
	var x := xy.x - (align + 1) * 0.5 * width(shown, px, weight)
	var y := xy.y + (face.get_ascent(px) - face.get_descent(px)) * 0.5
	var origin := Vector2(x, y).round()
	if rim > 0:
		c.draw_string_outline(face, origin, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, px, rim * 2, Color("08070cfa"))
	c.draw_string(face, origin, shown, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


static func stamp(c: CanvasItem, id: String, xy := Vector2.ZERO, tint := Color.WHITE) -> void:
	c.draw_texture_rect(art(id), Rect2(xy.round(), art_size(id)), false, tint)


static func center(c: CanvasItem, id: String, at: Vector2, tint := Color.WHITE) -> void:
	var side := art_size(id)
	c.draw_texture_rect(art(id), Rect2((at - side * 0.5).round(), side), false, tint)


static func image(c: CanvasItem, icon: Texture2D, xy: Vector2, span: float, tint := Color.WHITE) -> void:
	if icon == null:
		return
	var size := icon.get_size()
	size *= span / maxf(size.x, size.y)
	c.draw_texture_rect(icon, Rect2((xy - size * 0.5).round(), size.round()), false, tint)


static func short_count(n: int) -> String:
	# 4자리까지는 전액을 적는다. 큰 수는 한글 단위를 온전히 남기고 재고 도움말에서 전액을 보인다.
	if n < 10000:
		return str(n)
	var names := ["만", "백만", "천만", "억", "백억", "천억", "조", "백조", "천조", "경"]
	var units := [10000, 1000000, 10000000, 100000000, 10000000000, 100000000000, 1000000000000,
			100000000000000, 1000000000000000, 10000000000000000]
	for i in range(units.size() - 1, -1, -1):
		if n >= units[i]:
			return str(n / int(units[i])) + names[i]
	return str(n)


static func duration(seconds: float) -> String:
	var whole := maxi(0, floori(seconds))
	return "%d:%02d" % [whole / 60, whole % 60]
