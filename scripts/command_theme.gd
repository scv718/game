extends RefCounted

const GOLD := Color("b89b65")
const INK := Color("17151f")
const TEXT := Color("ded8cb")

static func box(fill: Color, edge: Color, margin: int = 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_content_margin_all(margin)
	style.anti_aliasing = false
	return style

static func create() -> Theme:
	var result := Theme.new()
	result.default_font_size = 14
	result.set_color("font_color", "Label", TEXT)
	result.set_color("font_color", "Button", TEXT)
	result.set_color("font_hover_color", "Button", Color("f4dfac"))
	result.set_color("font_disabled_color", "Button", Color("77717c"))
	result.set_stylebox("panel", "PanelContainer", box(Color(0.075, 0.065, 0.095, 0.96), Color("5d503d")))
	result.set_stylebox("panel", "Panel", box(Color(0.075, 0.065, 0.095, 0.96), Color("5d503d")))
	result.set_stylebox("normal", "Button", box(Color("23202a"), Color("49404a"), 6))
	result.set_stylebox("hover", "Button", box(Color("39303b"), GOLD, 6))
	result.set_stylebox("pressed", "Button", box(Color("453a32"), GOLD, 6))
	result.set_stylebox("focus", "Button", box(Color.TRANSPARENT, GOLD, 6))
	result.set_stylebox("disabled", "Button", box(Color("1d1a23"), Color("302b35"), 6))
	result.set_stylebox("background", "ProgressBar", box(Color("29232d"), Color("453b45"), 0))
	result.set_stylebox("fill", "ProgressBar", box(Color("668553"), Color("829765"), 0))
	result.set_stylebox("panel", "PopupPanel", box(INK, GOLD))
	result.set_stylebox("panel", "TooltipPanel", box(INK, GOLD))
	result.set_color("font_color", "TooltipLabel", TEXT)
	result.set_constant("separation", "HBoxContainer", 8)
	result.set_constant("separation", "VBoxContainer", 6)
	return result
