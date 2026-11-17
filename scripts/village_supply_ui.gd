extends Control
class_name VillageSupplyUI

signal action_completed(kind: String, result: Dictionary)

const EconomyScript := preload("res://scripts/village_economy.gd")
const CookingScript := preload("res://scripts/cooking_production.gd")
const PotionScript := preload("res://scripts/potion_craft_service.gd")
const ItemIcons := preload("res://scripts/item_icons.gd")
## 시설별 진입 구역: ""(전체, 식료품점) / "cooking"(주방) / "alchemy"(연금술 공방) / "trade"(교역소)
const SECTION_TITLES := {"": "마을 물자 관리", "cooking": "주방 · 요리", "alchemy": "연금술 길드 · 포션 제조", "trade": "시장 · 자원 거래"}
const RESOURCE_NAMES := {"gold": "골드", "wood": "목재", "stone": "석재", "crop": "곡물", "meat": "고기", "carrot": "당근", "apple": "사과", "herb": "약초", "mooncap": "달빛버섯", "arcane_dust": "비전 가루", "ghost_essence": "유령 정수"}

var _resources: Node = null
var _economy: RefCounted
var _cooking: Node
var _potions: RefCounted
var _stock_label: RichTextLabel
var _feedback_label: Label
var _trade_list: VBoxContainer
var _trade_hint: Label
var _close_button: Button
var _recipe_rows: Dictionary = {}
var _potion_rows: Dictionary = {}
var _guild_row = null
var _shop_rows: Array = []
var _trade_rows: Dictionary = {}
var _title: Label
var _tabs: TabContainer
var _section := ""
var _action_busy := false
var _request_number := 0


func configure(source: Node, prices: Dictionary = {}) -> bool:
	if not is_instance_valid(source) or not source.has_method("apply_transaction") or not source.has_signal("changed"):
		return false
	for method in ["get_amount", "get_capacity", "has"]:
		if not source.has_method(method):
			return false
	var economy := EconomyScript.new(source)
	if not economy.set_trade_prices(prices):
		return false
	_disconnect_source()
	_resources = source
	_economy = economy
	_potions = PotionScript.new(source)
	if is_node_ready():
		_cooking.set_resource_source(source)
		_connect_source()
		_build_trade_rows()
		_refresh()
	return true


func _ready() -> void:
	theme = preload("res://scripts/command_theme.gd").create()
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_to_group("village_supply_ui")
	if _economy == null:
		_resources = get_node_or_null("/root/VillageResources")
		_economy = EconomyScript.new(_resources)
		_potions = PotionScript.new(_resources)
	if not is_instance_valid(_resources):
		_resources = null
		_economy.resources = null
		_potions.resources = null
	_cooking = CookingScript.new()
	_cooking.set_enabled(false)
	add_child(_cooking)
	_cooking.set_resource_source(_resources)
	_build_ui()
	_connect_source()
	_refresh()
	if _resources == null:
		_feedback_label.text = "물자 정보를 불러올 수 없습니다."
	hide()


func _exit_tree() -> void:
	_disconnect_source()


func _build_ui() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.035, 0.05, 0.8)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("17151f")
	style.border_color = Color("b89b65")
	style.set_border_width_all(1)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	margin.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	var heading := HBoxContainer.new()
	content.add_child(heading)
	_title = Label.new()
	_title.text = SECTION_TITLES[""]
	_title.add_theme_font_size_override("font_size", 22)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_title)
	_close_button = Button.new()
	_close_button.text = "닫기"
	_close_button.pressed.connect(close)
	heading.add_child(_close_button)
	_stock_label = RichTextLabel.new()
	_stock_label.bbcode_enabled = true
	_stock_label.fit_content = true
	_stock_label.scroll_active = false
	_stock_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_stock_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_stock_label)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(tabs)
	_tabs = tabs
	var production := _tab_list(tabs, "제작")
	for recipe_id in CookingRecipes.get_all_recipe_ids():
		var recipe := CookingRecipes.get_recipe(recipe_id)
		var row := _action_row(production, recipe.output, _recipe_name(recipe_id, recipe.display_name), "요리", _on_cook.bind(recipe_id))
		_recipe_rows[recipe_id] = row
	# 2026-11-17 연금술 길드: 레벨과 업그레이드(올릴 때마다 만들 수 있는 포션·효과가 늘어난다).
	_guild_row = _action_row(production, "", AlchemyGuild3D.NAME, "업그레이드", _on_guild_upgrade)
	_guild_row.button.name = "AlchemyGuildUpgrade"
	for potion_id in PotionData.get_all_ids():
		var potion := PotionData.get_definition(potion_id)
		_potion_rows[potion_id] = _action_row(production, potion_id, potion.display_name, "제조", _on_potion.bind(potion_id))
	# 2026-11-17 연금술 길드 상점: 레벨이 오르면 거래 목록이 늘어난다(재료 사기 · 물약 팔기).
	for i in AlchemyGuild3D.SHOP.size():
		var entry: Dictionary = AlchemyGuild3D.SHOP[i]
		var direction := "buy" if int(entry.buy) > 0 else "sell"
		var row := _action_row(production, str(entry.id).trim_prefix("potion:"), AlchemyGuild3D.shop_name(str(entry.id)), "구매" if direction == "buy" else "판매", _on_guild_shop.bind(i, direction))
		row["direction"] = direction
		row.button.name = "GuildShop_%s_%s" % [direction, str(entry.id).trim_prefix("potion:")]
		_shop_rows.append(row)
	_trade_list = _tab_list(tabs, "거래")
	_build_trade_rows()
	_feedback_label = Label.new()
	_feedback_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_feedback_label.text = "제작할 물자를 선택하세요."
	content.add_child(_feedback_label)


func _tab_list(tabs: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 16)
	scroll.add_child(list)
	return list


func _action_row(parent: VBoxContainer, item_id: String, title: String, action: String, handler: Callable) -> Dictionary:
	var card := PanelContainer.new()
	parent.add_child(card)
	var row := HBoxContainer.new()
	card.add_child(row)
	ItemIcons.add_icon(row, item_id, 40)
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	var button := Button.new()
	button.text = action
	button.custom_minimum_size = Vector2(100, 42)
	button.pressed.connect(handler)
	row.add_child(button)
	return {"label": label, "button": button, "row": card}


func _build_trade_rows() -> void:
	for child in _trade_list.get_children():
		_trade_list.remove_child(child)
		child.queue_free()
	_trade_rows.clear()
	_trade_hint = Label.new()
	_trade_hint.text = "거래할 수 있는 상품이 없습니다."
	_trade_list.add_child(_trade_hint)
	for resource_id in _economy.get_trade_prices():
		var row := VBoxContainer.new()
		_trade_list.add_child(row)
		var heading := HBoxContainer.new()
		row.add_child(heading)
		ItemIcons.add_icon(heading, resource_id, 28)
		var label := Label.new()
		heading.add_child(label)
		var actions := HBoxContainer.new()
		row.add_child(actions)
		var quantity := SpinBox.new()
		quantity.min_value = 1
		quantity.max_value = 999
		quantity.step = 1
		quantity.value = 1
		quantity.custom_minimum_size.x = 100
		actions.add_child(quantity)
		var buy := Button.new()
		buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buy.pressed.connect(_on_trade.bind(resource_id, "buy"))
		actions.add_child(buy)
		var sell := Button.new()
		sell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sell.pressed.connect(_on_trade.bind(resource_id, "sell"))
		actions.add_child(sell)
		_trade_rows[resource_id] = {"label": label, "quantity": quantity, "buy": buy, "sell": sell}
		quantity.value_changed.connect(_on_quantity_changed)
	_trade_hint.visible = _trade_rows.is_empty()


func _refresh() -> void:
	var available := is_instance_valid(_resources)
	var stocks: Array[String] = []
	for resource_id in RESOURCE_NAMES:
		stocks.append("%s%s %d" % [ItemIcons.inline_icon(resource_id), RESOURCE_NAMES[resource_id], _resources.get_amount(resource_id) if available else 0])
	_stock_label.text = " · ".join(stocks)
	for recipe_id in _recipe_rows:
		var recipe := CookingRecipes.get_recipe(recipe_id)
		var cooked_stock: int = _resources.get_amount(recipe.output) if available else 0
		_recipe_rows[recipe_id].label.text = "%s ×%d (보유 %d) — %s" % [_recipe_name(recipe_id, recipe.display_name), recipe.output_amount, cooked_stock, _requirements(recipe.inputs)]
		_recipe_rows[recipe_id].button.disabled = _action_busy or not _can_exchange(recipe.inputs, {recipe.output: recipe.output_amount})
	var tree := get_tree() if is_inside_tree() else null
	var guild := AlchemyGuild3D.find(tree)
	if _guild_row != null:
		var level := AlchemyGuild3D.level_of(guild) if guild != null else 1
		var cost := AlchemyGuild3D.next_cost(guild) if guild != null else {}
		var next_text := "최고 레벨" if cost.is_empty() else "Lv.%d: %s — %s" % [level + 1, AlchemyGuild3D.EFFECTS.get(level + 1, ""), _requirements(cost)]
		_guild_row.label.text = "%s Lv.%d (효과 ×%.2f) · %s" % [AlchemyGuild3D.NAME, level, AlchemyGuild3D.effect_mult(tree), next_text]
		_guild_row.button.disabled = _action_busy or guild == null or AlchemyGuild3D.upgrade_block(guild) != ""
		_guild_row.button.tooltip_text = AlchemyGuild3D.upgrade_block(guild) if guild != null else "연금술 길드가 없습니다"
	for potion_id in _potion_rows:
		var potion := PotionData.get_definition(potion_id)
		var stock: int = _potions.get_stock(potion_id)
		var locked := AlchemyGuild3D.potion_block(tree, potion_id) if tree != null else ""
		if locked != "":
			_potion_rows[potion_id].label.text = "%s — 잠김 · %s" % [potion.display_name, locked]
			_potion_rows[potion_id].button.disabled = true
			continue
		_potion_rows[potion_id].label.text = "%s (보유 %d) — %s · %s" % [potion.display_name, stock, _requirements(potion.ingredients), potion.description]
		_potion_rows[potion_id].button.disabled = _action_busy or not _can_exchange(potion.ingredients, {_potions.stock_key(potion_id): 1})
	for i in _shop_rows.size():
		var entry: Dictionary = AlchemyGuild3D.SHOP[i]
		var srow: Dictionary = _shop_rows[i]
		var dir: String = srow.direction
		var price := int(entry[dir])
		var have: int = _resources.get_amount(str(entry.id)) if available else 0
		var sblock := AlchemyGuild3D.shop_block(tree, entry, dir) if tree != null else "상점 없음"
		var verb := "사기" if dir == "buy" else "팔기"
		if guild != null and AlchemyGuild3D.level_of(guild) < int(entry.level):
			srow.label.text = "상점 · %s %s — 잠김 · %s" % [AlchemyGuild3D.shop_name(str(entry.id)), verb, sblock]
		else:
			srow.label.text = "상점 · %s %s — 1개 골드 %d (보유 %d)" % [AlchemyGuild3D.shop_name(str(entry.id)), verb, price, have]
		srow.button.disabled = _action_busy or sblock != ""
		srow.button.tooltip_text = sblock
	for resource_id in _trade_rows:
		var row: Dictionary = _trade_rows[resource_id]
		var quantity := int(row.quantity.value)
		row.label.text = "%s (보유 %d)" % [RESOURCE_NAMES.get(resource_id, resource_id), _resources.get_amount(resource_id) if available else 0]
		for direction in ["buy", "sell"]:
			var price: int = _economy.get_resource_price(resource_id, direction)
			var valid_total := available and price > 0 and quantity <= int(_resources.MAX_AMOUNT) / price
			var total := price * quantity if valid_total else 0
			var debits := {"gold": total} if direction == "buy" else {resource_id: quantity}
			var credits := {resource_id: quantity} if direction == "buy" else {"gold": total}
			row[direction].disabled = _action_busy or not valid_total or not _can_exchange(debits, credits)
			var caption := "구매" if direction == "buy" else "판매"
			row[direction].text = "%s %d 골드" % [caption, total] if valid_total else caption + " 불가"


func _requirements(inputs: Dictionary) -> String:
	var result: Array[String] = []
	for resource_id in inputs:
		result.append("%s%s %d/%d" % [ItemIcons.inline_icon(resource_id), RESOURCE_NAMES.get(resource_id, resource_id), _resources.get_amount(resource_id) if is_instance_valid(_resources) else 0, inputs[resource_id]])
	return " · ".join(result)

func _recipe_name(recipe_id: String, fallback: String) -> String:
	if GameSettings.locale == "ko":
		return {"cooked_meat": "구운 고기", "hearty_stew": "든든한 스튜", "carrot_soup": "당근 수프", "apple_pie": "사과 파이", "mooncap_stew": "달빛버섯 스튜"}.get(recipe_id, fallback)
	return fallback


func _can_exchange(debits: Dictionary, credits: Dictionary) -> bool:
	if not is_instance_valid(_resources):
		return false
	for resource_id in debits:
		if not _resources.has(resource_id, int(debits[resource_id])):
			return false
	for resource_id in credits:
		var current: int = _resources.get_amount(resource_id) - int(debits.get(resource_id, 0))
		var amount: int = credits[resource_id]
		var capacity: int = _resources.get_capacity(resource_id)
		if amount > int(_resources.MAX_AMOUNT) - current or (capacity >= 0 and current + amount > capacity):
			return false
	return true


func _on_cook(recipe_id: String) -> void:
	if _action_busy:
		return
	_action_busy = true
	var result: Dictionary = _cooking.craft_recipe(recipe_id)
	_finish("cooking", result, "음식을 만들었습니다.")


func _on_guild_shop(index: int, direction: String) -> void:
	var entry: Dictionary = AlchemyGuild3D.SHOP[index]
	if AlchemyGuild3D.shop_trade(get_tree(), entry, direction):
		_feedback_label.text = "%s 1개를 %s." % [AlchemyGuild3D.shop_name(str(entry.id)), "샀습니다" if direction == "buy" else "팔았습니다"]
	_refresh()


func _on_guild_upgrade() -> void:
	var guild := AlchemyGuild3D.find(get_tree())
	if guild != null and AlchemyGuild3D.upgrade(guild):
		_feedback_label.text = "%s Lv.%d · %s" % [AlchemyGuild3D.NAME, AlchemyGuild3D.level_of(guild), AlchemyGuild3D.EFFECTS.get(AlchemyGuild3D.level_of(guild), "")]
	_refresh()


func _on_potion(potion_id: String) -> void:
	if _action_busy:
		return
	_action_busy = true
	var result: Dictionary = _potions.craft(potion_id)
	_finish("potion", result, "포션을 만들었습니다.")


func _on_trade(resource_id: String, direction: String) -> void:
	if _action_busy:
		return
	_action_busy = true
	_request_number += 1
	var request_id := "supply:%d:%d" % [get_instance_id(), _request_number]
	var quantity := int(_trade_rows[resource_id].quantity.value)
	var result: Dictionary = _economy.buy_resource(request_id, resource_id, quantity) if direction == "buy" else _economy.sell_resource(request_id, resource_id, quantity)
	_finish(direction, result, "구매했습니다." if direction == "buy" else "판매했습니다.")


func _finish(kind: String, result: Dictionary, success_message: String) -> void:
	var ok := bool(result.get("ok", result.get("success", false)))
	var reason := String(result.get("code", result.get("reason", "")))
	var messages := {"capacity_exceeded": "보관 공간이 부족합니다.", "insufficient_stock": "보유 물자가 부족합니다.", "insufficient_ingredient": "재료가 부족합니다.", "insufficient_ingredients": "재료가 부족합니다.", "unpriced_resource": "거래 가격이 없습니다.", "busy": "다른 처리가 끝난 뒤 다시 시도해 주세요."}
	_feedback_label.text = success_message if ok else String(messages.get(reason, "요청을 처리할 수 없습니다."))
	action_completed.emit(kind, result.duplicate(true))
	_action_busy = false
	_refresh()


func _connect_source() -> void:
	if is_instance_valid(_resources):
		_resources.changed.connect(_on_stock_changed)
		_resources.tree_exiting.connect(_on_source_exiting)
		if _resources.has_signal("capacity_changed"):
			_resources.capacity_changed.connect(_on_stock_changed)


func _disconnect_source() -> void:
	if not is_instance_valid(_resources):
		return
	if _resources.changed.is_connected(_on_stock_changed):
		_resources.changed.disconnect(_on_stock_changed)
	if _resources.tree_exiting.is_connected(_on_source_exiting):
		_resources.tree_exiting.disconnect(_on_source_exiting)
	if _resources.has_signal("capacity_changed") and _resources.capacity_changed.is_connected(_on_stock_changed):
		_resources.capacity_changed.disconnect(_on_stock_changed)


func _on_source_exiting() -> void:
	_disconnect_source()
	_resources = null
	_economy.resources = null
	_potions.resources = null
	_cooking.set_resource_source(null)
	_feedback_label.text = "물자 정보를 불러올 수 없습니다."
	_refresh()


func _on_stock_changed(_resource_id: String, _amount: int) -> void:
	_refresh()


func _on_quantity_changed(_value: float) -> void:
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	_set_section("")
	_show_panel()


## 시설 클릭 진입: 해당 시설이 다루는 행·탭만 보인다(주방=요리, 연금술 공방=포션, 교역소=거래).
func open_section(section: String) -> void:
	_set_section(section)
	_show_panel()


func get_section() -> String:
	return _section


func _set_section(section: String) -> void:
	_section = section if SECTION_TITLES.has(section) else ""
	_title.text = SECTION_TITLES[_section]
	for row in _recipe_rows.values():
		(row["row"] as Control).visible = _section in ["", "cooking"]
	for row in _potion_rows.values():
		(row["row"] as Control).visible = _section in ["", "alchemy"]
	if _guild_row != null:
		(_guild_row["row"] as Control).visible = _section == "alchemy"
	for row in _shop_rows:
		(row["row"] as Control).visible = _section == "alchemy"
	_tabs.set_tab_hidden(0, _section == "trade")
	_tabs.set_tab_hidden(1, _section in ["cooking", "alchemy"])
	_tabs.current_tab = 1 if _section == "trade" else 0
	if is_instance_valid(_resources):
		_feedback_label.text = "사고팔 자원과 수량을 고르세요." if _section == "trade" else "제작할 물자를 선택하세요."


func _show_panel() -> void:
	_refresh()
	show()
	_close_button.grab_focus()


func close() -> void:
	hide()
