extends VBoxContainer

const Meals := preload("res://scripts/meal_catalog.gd")
const Kit := preload("res://scripts/window_kit.gd")
const Icons := preload("res://scripts/item_icons.gd")
const FoodModel := preload("res://scripts/meal_model_preview.gd")

var _cooking: Node
var _history: OptionButton
var _first: OptionButton
var _second: OptionButton
var _quantity: SpinBox
var _preview: Label
var _cost: Label
var _feedback: Label
var _cook_button: Button
var _icon: TextureRect
var _model_preview: SubViewportContainer
var _show_ingredient: OptionButton
var _show_dish: Button
var _seen_history: Array[String] = []


func setup(cooking: Node, footer: VBoxContainer) -> void:
	_cooking = cooking
	name = "MealWorkbench"
	add_theme_constant_override("separation", 12)
	Kit.label(self, "두 재료 조리", "Head")
	_history = OptionButton.new()
	_history.name = "MealHistory"
	_history.item_selected.connect(_use_history)
	add_child(_history)
	_first = _ingredient_picker("첫 재료", "crop")
	_second = _ingredient_picker("둘째 재료", "meat")
	var amount := HFlowContainer.new()
	add_child(amount)
	Kit.label(amount, "조리 횟수", "Small")
	_quantity = SpinBox.new()
	_quantity.name = "MealQuantity"
	_quantity.min_value = 1
	_quantity.max_value = 10
	_quantity.value_changed.connect(func(_value): refresh())
	amount.add_child(_quantity)
	for number in [1, 5, 10]:
		var quick := Button.new()
		quick.text = "%d회" % number
		quick.pressed.connect(func(): _quantity.value = number)
		amount.add_child(quick)
	var dish := HBoxContainer.new()
	add_child(dish)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(44, 44)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dish.add_child(_icon)
	_preview = Kit.label(dish, "", "Head", true)
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_model_preview = FoodModel.new()
	dish.add_child(_model_preview)
	_show_dish = Button.new()
	_show_dish.text = "요리 외형 보기"
	_show_dish.pressed.connect(func():
		_show_ingredient = null
		refresh()
	)
	add_child(_show_dish)
	_cost = Kit.label(self, "", "Small", true)
	_cook_button = Button.new()
	_cook_button.name = "MakeMeal"
	_cook_button.theme_type_variation = "Primary"
	_cook_button.pressed.connect(_cook)
	footer.add_child(_cook_button)
	_feedback = Kit.label(footer, "", "Small", true)
	refresh()


func _ingredient_picker(title: String, selected: String) -> OptionButton:
	var row := HBoxContainer.new()
	add_child(row)
	Kit.label(row, title, "Small")
	var choice := OptionButton.new()
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for id in Meals.INGREDIENTS:
		var item: Dictionary = Meals.INGREDIENTS[id]
		choice.add_icon_item(Icons.texture_for(id), str(item.name))
		var index := choice.item_count - 1
		choice.set_item_metadata(index, id)
		choice.set_item_tooltip(index, Meals.EFFECT_LABELS[item.effect] % roundi(100 * item.value))
		if id == selected:
			choice.select(index)
	choice.item_selected.connect(func(_index): refresh())
	row.add_child(choice)
	var show_model := Button.new()
	show_model.text = "보기"
	show_model.tooltip_text = title + "의 3D 외형"
	show_model.pressed.connect(func():
		_show_ingredient = choice
		refresh()
	)
	row.add_child(show_model)
	return choice


func _use_history(index: int) -> void:
	var pair := Meals.pair(str(_history.get_item_metadata(index)))
	if pair.is_empty():
		return
	var ids := Meals.INGREDIENTS.keys()
	_first.select(ids.find(pair[0]))
	_second.select(ids.find(pair[1]))
	refresh()


func refresh() -> void:
	var resources: Node = _cooking.get_resource_source()
	if not is_instance_valid(resources):
		_cook_button.disabled = true
		return
	var history: Array[String] = resources.known_meals()
	if history != _seen_history or _history.item_count == 0:
		_seen_history = history
		_history.clear()
		_history.add_item("만든 조합 다시 고르기" if not history.is_empty() else "조리 기록 없음")
		_history.set_item_metadata(0, "")
		for id in history:
			_history.add_icon_item(Icons.texture_for(id), Meals.meal_name(id))
			_history.set_item_metadata(_history.item_count - 1, id)
		_history.select(0)
		_history.disabled = history.is_empty()
	for choice in [_first, _second]:
		for index in choice.item_count:
			var ingredient: String = choice.get_item_metadata(index)
			choice.set_item_text(index, "%s · %d개" % [Meals.INGREDIENTS[ingredient].name, resources.get_amount(ingredient)])
	var preview: Dictionary = _cooking.combo_preview(str(_first.get_selected_metadata()), str(_second.get_selected_metadata()), int(_quantity.value))
	var id: String = preview.id
	_icon.texture = Icons.texture_for(id)
	var shown := str(_show_ingredient.get_selected_metadata()) if is_instance_valid(_show_ingredient) else id
	_model_preview.show_meal(shown)
	_show_dish.visible = is_instance_valid(_show_ingredient)
	_preview.text = "%s\n%s\n포만감 %d / 그릇" % [Meals.meal_name(id), Meals.describe(id), Meals.nutrition(id)]
	var parts: PackedStringArray = []
	for ingredient in preview.cost:
		parts.append("%s %d개" % [Meals.INGREDIENTS[ingredient].name, preview.cost[ingredient]])
	_cost.text = "%s\n최대 %d회 · 창고에 %d그릇" % [" · ".join(parts), preview.limit, preview.stock]
	_cook_button.text = "%d그릇 조리" % int(preview.bowls)
	_cook_button.disabled = int(preview.bowls) > int(preview.limit)


func _cook() -> void:
	var result: Dictionary = _cooking.craft_combo(str(_first.get_selected_metadata()), str(_second.get_selected_metadata()), int(_quantity.value))
	_feedback.text = "재료나 보관 공간이 부족합니다."
	if result.success:
		_feedback.text = "%s %d그릇을 만들었습니다." % [Meals.meal_name(result.output), result.amount]
	refresh()
