extends HBoxContainer

## 주방 창 안쪽: 위 둥근 접시 둘에 재료를 올리면 오른쪽 양피지에 나올 요리가 보인다.

const Meals := preload("res://scripts/meal_catalog.gd")
const Kit := preload("res://scripts/window_kit.gd")
const Icons := preload("res://scripts/item_icons.gd")

var _cooking: Node
var _frame: Control
var _pair := ["crop", "meat"]
var _turn := 0   # 다음에 누른 재료가 올라갈 접시
var _quantity := SpinBox.new()   # 값만 들고 있다. 화면에는 Kit.stepper가 보인다
var _plates: Array[Button] = []
var _names: Array[Label] = []
var _cards := {}
var _history: HBoxContainer
var _dish: VBoxContainer
var _cost: HBoxContainer
var _feedback: Label
var _message := ""
var _cook_button: Button


func setup(cooking: Node, frame: Control) -> void:
	_cooking = cooking
	_frame = frame
	name = "MealWorkbench"
	_quantity.name = "MealQuantity"
	_quantity.min_value = 1
	_quantity.max_value = 10
	_quantity.hide()
	_quantity.value_changed.connect(func(_value):
		_message = ""
		refresh())
	add_child(_quantity)
	build()


## 배율이 바뀌면 다시 만든다.
func build() -> void:
	for child in get_children():
		if child != _quantity:
			remove_child(child)
			child.queue_free()
	var k: float = _frame.k
	add_theme_constant_override("separation", roundi(14 * k))
	var columns: Array = _frame.columns(self)
	columns[0].get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
	_build_table(columns[0], k)
	_dish = _frame.paper(columns[1])
	Kit.stepper(columns[1], _quantity, "그릇", k)
	_cost = HBoxContainer.new()
	_cost.alignment = BoxContainer.ALIGNMENT_CENTER
	_cost.add_theme_constant_override("separation", roundi(14 * k))
	columns[1].add_child(_cost)
	_cook_button = _frame.primary(columns[1], "", _cook)
	_cook_button.name = "MakeMeal"
	_feedback = _frame.middle(Kit.label(columns[1], "", "Small"))
	refresh()


func _build_table(left: VBoxContainer, k: float) -> void:
	var table := HBoxContainer.new()
	table.alignment = BoxContainer.ALIGNMENT_CENTER
	table.add_theme_constant_override("separation", roundi(22 * k))
	left.add_child(table)
	_plates.clear()
	_names.clear()
	for i in 2:
		if i == 1:
			Kit.label(table, "+", "Title").size_flags_vertical = SIZE_SHRINK_CENTER
		var stand := VBoxContainer.new()
		stand.add_theme_constant_override("separation", roundi(3 * k))
		table.add_child(stand)
		var plate := Button.new()
		plate.name = "Plate%d" % i
		plate.theme_type_variation = "Plate"
		plate.toggle_mode = true
		plate.focus_mode = FOCUS_NONE
		plate.custom_minimum_size = Vector2.ONE * 92 * k
		plate.tooltip_text = "누르면 이 접시의 재료를 바꿉니다"
		plate.pressed.connect(func():
			_turn = i
			refresh())
		stand.add_child(plate)
		var art := Kit.picture(plate, null, Vector2.ZERO)
		art.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, roundi(17 * k))
		plate.set_meta("art", art)
		_plates.append(plate)
		_names.append(_frame.middle(Kit.label(stand, "")))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	for side in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(side, roundi(8 * k))
	left.add_child(grid)
	_cards.clear()
	for id in Meals.INGREDIENTS:
		var item: Dictionary = Meals.INGREDIENTS[id]
		var card: Button = _frame.card(grid, Icons.texture_for(id), str(item.name))
		card.name = "Ingredient_" + id
		card.size_flags_vertical = SIZE_EXPAND_FILL
		card.tooltip_text = Meals.EFFECT_LABELS[item.effect] % roundi(100 * item.value)
		card.pressed.connect(func():
			_pair[_turn] = id
			_turn = 1 - _turn
			_message = ""
			refresh())
		_cards[id] = card
	var strip := Kit.board(left, "Card")
	strip.custom_minimum_size.y = 126 * k
	var made := VBoxContainer.new()
	strip.add_child(made)
	Kit.label(made, "만들어 본 요리", "Head").add_theme_font_size_override("font_size", maxi(12, roundi(14 * k)))
	var roll := ScrollContainer.new()
	roll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.size_flags_vertical = SIZE_EXPAND_FILL
	made.add_child(roll)
	_history = HBoxContainer.new()
	_history.name = "MealHistory"
	_history.add_theme_constant_override("separation", roundi(10 * k))
	roll.add_child(_history)


func refresh() -> void:
	if _dish == null:
		return
	var resources: Node = _cooking.get_resource_source()
	if not is_instance_valid(resources):
		_cook_button.disabled = true
		return
	var k: float = _frame.k
	for i in 2:
		_plates[i].set_pressed_no_signal(i == _turn)
		_plates[i].get_meta("art").texture = Icons.texture_for(_pair[i])
		_names[i].text = Meals.INGREDIENTS[_pair[i]].name
	for id in _cards:
		_cards[id].set_pressed_no_signal(id in _pair)
		var have: int = resources.get_amount(id)
		_frame.note(_cards[id], "%d개" % have, have > 0)
	Kit.clear(_history)
	var known: Array[String] = resources.known_meals()
	known.reverse()
	for id in known:
		var again := Button.new()
		again.name = "Known_" + id
		again.theme_type_variation = "Tile"
		again.focus_mode = FOCUS_NONE
		again.custom_minimum_size = Vector2.ONE * 58 * k
		again.tooltip_text = "%s\n%s" % [Meals.meal_name(id), Meals.describe(id)]
		var art := Kit.picture(again, Icons.texture_for(id), Vector2.ZERO)
		art.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, roundi(7 * k))
		again.pressed.connect(func():
			_pair = Array(Meals.pair(id))
			_message = ""
			refresh.call_deferred())
		_history.add_child(again)
	if known.is_empty():
		Kit.label(_history, "아직 만들어 본 요리가 없습니다", "Small")
	var preview: Dictionary = _cooking.combo_preview(_pair[0], _pair[1], int(_quantity.value))
	var id: String = preview.id
	Kit.clear(_dish)
	_frame.socket(_dish, Icons.texture_for(id), 92)
	_frame.middle(Kit.label(_dish, Meals.meal_name(id), "Head", true))
	var effects: Dictionary = Meals.effects(id)
	for effect in effects:
		var words: String = Meals.EFFECT_LABELS[effect] % roundi(100 * effects[effect])
		var cut := words.length()
		for i in words.length():
			if words[i] in "+−0123456789":
				cut = i
				break
		_frame.fact(_dish, words.left(cut).strip_edges(), words.substr(cut), "GOOD")
	_frame.fact(_dish, "포만감", str(Meals.nutrition(id)))
	_frame.fact(_dish, "만들어 둔 것", "%d그릇" % int(preview.stock))
	Kit.clear(_cost)
	_frame.costs(_cost, preview.cost)
	var short := int(preview.bowls) > int(preview.limit)
	_cook_button.text = "%d그릇 만들기" % int(preview.bowls)
	_cook_button.disabled = short
	_feedback.text = _message if _message != "" else "재료나 보관 공간이 모자랍니다" if short else "재료로 %d그릇까지" % int(preview.limit)
	_feedback.theme_type_variation = "Bad" if short else "Good" if _message != "" else "Small"


func _cook() -> void:
	var result: Dictionary = _cooking.craft_combo(_pair[0], _pair[1], int(_quantity.value))
	_message = "%s %d그릇을 만들었습니다" % [Meals.meal_name(result.output), result.amount] if result.success else ""
	refresh()
