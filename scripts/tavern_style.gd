extends RefCounted

## 실내와 고용 게시판이 함께 쓰는 서체·직업 문장·색.
const Kit := preload("res://scripts/window_kit.gd")
const INK := Color("171316")
const PAPER := Color("fff2d7")
const GOLD := Color("edc585")
const SOFT := Color("cebfac")
const RIM := Color("9d794c")
const CLASS_ICONS := ["blade", "bow", "magic", "axe", "spear", "daggers", "herb"]
const LINES := {
	"mug": "M4 8v12q0 1 1 1h11q1 0 1-1V8m0 2h2q4 0 3 4l-1 3h-4M5 8Q1 7 3 4q1-2 4-1 4-4 7 0 5-1 4 3 0 2-2 2H5m3 3v7m5-7v7",
	"blade": "M6 18 19 5M3 21l4-4m-4-5 9 9M6 14 17 3l5-1-1 5-11 11z",
	"bow": "M3 3q13 1 16 16L3 3zm-1 19L22 2m-6 0h6v6M7 17l-4-1m4 1 1 4",
	"magic": "M3 21 14 10m-3-4 6-4 5 1v6l-5 5-6-2zM15 8l2 1 2-3M3 3v6m-3-3h6m13 10v7m-3-3h6",
	"axe": "M4 21 19 2m-8 3q4 3 9 4l2 6q-4 4-9 4 2-5-1-8L8 8z",
	"spear": "M3 21 15 9m-5 0 4-5 8-2-3 8-4 3zM7 10l7 7",
	"daggers": "M4 3l5 2 9 12-2 2L5 9zM8 17l-3 4m11-4 4 4m-8-3 7-6M5 12l6 6m1-9 4-5 5-2-2 7-4 4",
	"herb": "M12 22V8m0 5C2 13 2 6 2 4q10 0 10 9zm0 4q0-11 10-11-1 11-10 11zM10 4h4m-2-2v4",
	"coin": "M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0zM12 6l4 6-4 6-4-6z",
	"people": "M12 7a4 4 0 1 1-8 0 4 4 0 1 1 8 0zM1 21q0-7 7-7t7 7H1zm14-17q7 2 1 8m1 3q5 0 5 6h-4",
	"board": "M5 3h14v18H5zM3 5h18m-12 5h6m-6 4h6m-6 4h3",
	"door": "M12 4H4v16h8M8 12h14m-6-6 6 6-6 6",
	"heart": "M12 21C-7 10 6-2 12 7c6-9 19 3 0 14z",
	"time": "M5 3h14M5 21h14M7 3v3q0 3 5 6-5 3-5 6v3m10-18v3q0 3-5 6 5 3 5 6v3",
	"range": "M12 4a8 8 0 1 1 0 16 8 8 0 1 1 0-16zm0-3v7m0 8v7M1 12h7m8 0h7",
	"close": "M5 5l14 14M5 19 19 5",
	"back": "M15 4l-8 8 8 8",
	"next": "M9 4l8 8-8 8",
}
static var _icons := {}


static func typeface(bold := false) -> Font:
	return Kit.Style.head() if bold else Kit.Style.BODY


static func symbol(key: String) -> Texture2D:
	if not _icons.has(key):
		var svg := '<svg width="24" height="24" viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path d="%s" fill="none" stroke="#fff" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>' % LINES[key]
		var image := Image.new()
		image.load_svg_from_string(svg, 3.0)
		image.generate_mipmaps()
		_icons[key] = ImageTexture.create_from_image(image)
	return _icons[key]


static func box(fill: Color, edge := Color.TRANSPARENT, pad := 0, radius := 3) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1 if edge.a > 0.0 else 0)
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(pad)
	return style


static func label(parent: Node, text: String, px: int, ink := PAPER, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", typeface(bold))
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", ink)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


static func icon(parent: Node, key: String, px: int, ink := GOLD) -> TextureRect:
	var image := TextureRect.new()
	image.texture = symbol(key)
	image.modulate = ink
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2.ONE * px
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(image)
	return image
