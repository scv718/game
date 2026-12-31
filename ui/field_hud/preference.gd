extends RefCounted

## 조작, 저장 슬롯과 분리된 사용자의 화면 크기.
const PATH := "user://field_hud.cfg"
const STEPS := [85, 100, 115, 130]


static func percent() -> int:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		var n := int(cfg.get_value("display", "size", 100))
		if STEPS.has(n):
			return n
	return 100


static func add_row(column: Node, index: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "FieldHUDScale"
	row.add_theme_constant_override("separation", 8)
	var label := Label.new()
	label.name = "ScaleLabel"
	label.custom_minimum_size.x = 120
	row.add_child(label)
	var group := ButtonGroup.new()
	var current := percent()
	for n in STEPS:
		var b := Button.new()
		b.name = "Size%d" % n
		b.text = "%d%%" % n
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.button_group = group
		b.button_pressed = current == n
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_choose.bind(column, n))
		row.add_child(b)
	column.add_child(row)
	column.move_child(row, index)
	return row


static func localize(row: HBoxContainer, korean: bool) -> void:
	if not is_instance_valid(row):
		return
	row.get_node("ScaleLabel").text = "UI 크기" if korean else "HUD scale"
	var hint := "마을과 전투 HUD의 크기입니다. 작은 화면에서는 최소 크기를 유지합니다." if korean else "Scale the town and battle HUD. On small displays the scale stays at 85% or above."
	for b in row.get_children():
		if b is Button:
			b.tooltip_text = hint


static func _choose(column: Node, n: int) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "size", n)
	if cfg.save(PATH) != OK:
		push_warning("마을·전투 HUD 크기를 저장하지 못했습니다.")
	column.get_tree().call_group("field_huds", "set_percent", n)
