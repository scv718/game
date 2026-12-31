extends Button

## 장식은 입력을 받지 않는다. 실제 포인터·키보드·접근성 입력은 Button이 맡는다.
const Paint := preload("res://ui/field_hud/ink.gd")
var active := false
var shift := false
var press_pos := Vector2.ZERO
var help := ""
var data := {}
var _draw_face: Callable


func _init(parent: Control, tag: String, xy: Vector2, span: Vector2, paint: Callable,
		action := Callable()) -> void:
	name = tag
	position = xy.round()
	size = span
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if action.is_valid() else Control.CURSOR_ARROW
	mouse_force_pass_scroll_events = false
	var blank := StyleBoxEmpty.new()
	for style in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(style, blank)
	_draw_face = paint
	if action.is_valid():
		pressed.connect(action)
	parent.add_child(self)


func describe(s: String, details := "") -> void:
	if accessibility_name != s:
		accessibility_name = s
	help = details


func set_on(lit: bool) -> void:
	if active != lit:
		active = lit
		queue_redraw()


func suffix(on := false) -> String:
	if disabled:
		return "_disabled"
	if button_pressed:
		return "_pressed"
	if is_hovered():
		return "_hover"
	return "_on" if on else ""


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		shift = event.shift_pressed
		if event.pressed:
			press_pos = event.position


func _draw() -> void:
	if _draw_face.is_valid():
		_draw_face.call(self)
