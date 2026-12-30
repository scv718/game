extends Control
class_name VillageSupplyUI

const HerbalPreview := preload("res://scripts/herbal_model_preview.gd")
var _herbal_preview: HerbalPreview

signal action_completed(kind: String, result: Dictionary)

const EconomyScript := preload("res://scripts/village_economy.gd")
const CookingScript := preload("res://scripts/cooking_production.gd")
const MealWorkbench := preload("res://scripts/meal_workbench.gd")
const PotionScript := preload("res://scripts/potion_craft_service.gd")
const ItemIcons := preload("res://scripts/item_icons.gd")
const Kit := preload("res://scripts/window_kit.gd")
## 시설별 진입 구역: ""(전체) / grocery(식료품점) / "cooking"(주방) / "alchemy"(연금술 공방) / "trade"(교역소)
const SECTION_TITLES := {"": "마을 물자 관리", "grocery": "식재료", "cooking": "오늘의 요리", "alchemy": "연금술 길드", "trade": "시장 물건"}
const RESOURCE_NAMES := {"gold": "골드", "wood": "목재", "stone": "석재", "crop": "곡물", "meat": "고기", "carrot": "당근", "apple": "사과", "herb": "약초", "mooncap": "달빛버섯", "arcane_dust": "비전 가루", "ghost_essence": "유령 정수", "runebloom": "룬꽃", "mana_crystal": "마력 결정"}

const FOOD_IDS := ["crop", "meat", "carrot", "apple", "herb", "mooncap"]

## 2026-12-23 방 안으로: 왼쪽 판에서 물건을 고르고 오른쪽 판에서 재료를 보고 만든다. 전체 보기("")는 넓은 판 하나.
var k := 1.0
var _shelf: VBoxContainer
var _shelf_scroll: ScrollContainer
var _menu: PanelContainer      # 왼쪽 판
var _counter: PanelContainer   # 오른쪽 판
var _item_label: Label
var _picked := ""
var _guild_modes: HBoxContainer
var _mode_buttons := {}
var _guild_mode := "제조"

## 2026-11-19 효과별 분류(사용자: "음식·연금술은 더 넣을 거라 분류가 필요"). 품목이 늘어도 분류 탭 하나에 몇 개씩만 보인다.
## 분류는 데이터에서 자동으로 정한다: 정의에 "category"가 있으면 그것, 없으면 효과·등급·버프로 고른다.
## 분류 순서(구역별). 여기 없는 분류는 뒤에 붙는다.
const CATEGORY_ORDER := {
	"alchemy": ["회복", "강화", "투척", "특수"],
	"cooking": ["간식", "식사", "연회"],
	"trade": ["식재료", "약재", "자재", "룬 재료"],
	"grocery": ["식재료", "약재"],
}
const RESOURCE_CATEGORIES := {"wood": "자재", "stone": "자재", "crop": "식재료", "meat": "식재료", "carrot": "식재료",
	"apple": "식재료", "herb": "약재", "mooncap": "약재", "arcane_dust": "약재", "ghost_essence": "약재", "runebloom": "룬 재료", "mana_crystal": "룬 재료"}
var _category_bar: HBoxContainer
var _category := ""

var _resources: Node = null
var _economy: RefCounted
var _cooking: Node
var _meal_workbench: VBoxContainer
var _meal_footer: VBoxContainer
var _potions: RefCounted
var _stock_label: RichTextLabel
var _purse_label: Label   # 오늘 시장이 더 살 수 있는 돈
var _feedback_label: Label
var _trade_list: VBoxContainer
var _trade_hint: Label
var _close_button: Button
var _recipe_rows: Dictionary = {}
var _alternative := {}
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
		_set_section(_section)
		_refresh()
	return true


func _ready() -> void:
	set_meta("own_theme", true)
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
	shade.name = "Shade"
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.color = Color(0.025, 0.035, 0.05, 0.8)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_menu = Kit.board(self)
	_menu.name = "MenuBoard"
	var menu := VBoxContainer.new()
	_menu.add_child(menu)
	_title = Kit.label(menu, SECTION_TITLES[""], "Head")
	_guild_modes = HBoxContainer.new()
	menu.add_child(_guild_modes)
	for mode in ["제조", "물약 판매", "길드 성장"]:
		var button := Button.new()
		button.text = mode
		button.toggle_mode = true
		button.pressed.connect(_set_guild_mode.bind(mode))
		_guild_modes.add_child(button)
		_mode_buttons[mode] = button
	_category_bar = HBoxContainer.new()
	_category_bar.name = "CategoryBar"
	menu.add_child(_category_bar)
	_shelf_scroll = ScrollContainer.new()
	_shelf_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu.add_child(_shelf_scroll)
	_shelf = VBoxContainer.new()
	_shelf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shelf_scroll.add_child(_shelf)
	_counter = Kit.board(self)
	_counter.name = "ItemBoard"
	var content := VBoxContainer.new()
	_counter.add_child(content)
	var heading := HBoxContainer.new()
	content.add_child(heading)
	_item_label = Kit.label(heading, "", "Title", true)
	_close_button = Kit.close_button(heading, "Esc", close)
	_close_button.focus_mode = Control.FOCUS_ALL
	_close_button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_stock_label = RichTextLabel.new()
	_stock_label.bbcode_enabled = true
	_stock_label.fit_content = true
	_stock_label.scroll_active = false
	_stock_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_stock_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_stock_label)
	_purse_label = Kit.label(content, "", "Accent")
	_purse_label.name = "MarketPurse"
	_herbal_preview = HerbalPreview.new()
	content.add_child(_herbal_preview)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(tabs)
	_tabs = tabs
	var production := _tab_list(tabs, "제작")
	_meal_workbench = MealWorkbench.new()
	production.add_child(_meal_workbench)
	_meal_footer = VBoxContainer.new()
	content.add_child(_meal_footer)
	_meal_workbench.setup(_cooking, _meal_footer)
	_meal_workbench.hide()
	_meal_footer.hide()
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
		if not PotionData.alternate(potion_id).is_empty():
			var switch := CheckButton.new()
			switch.text = "대체식"
			for key in ["font_pressed_color", "font_hover_pressed_color"]:
				switch.add_theme_color_override(key, Color("321d0f"))
			switch.name = "Alternative_" + potion_id
			switch.toggled.connect(_toggle_formula.bind(potion_id))
			_potion_rows[potion_id].box.add_child(switch)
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
	resized.connect(_fit_counter)
	_fit_counter()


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
	var row := BoxContainer.new()   # 가게에서는 아래로, 전체 보기에서는 옆으로 늘어놓는다
	card.add_child(row)
	var head := HBoxContainer.new()
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(head)
	ItemIcons.add_icon(head, item_id, 64)
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(label)
	var button := Button.new()
	button.text = action
	button.theme_type_variation = "Primary"
	button.custom_minimum_size = Vector2(100, 42)
	button.pressed.connect(handler)
	row.add_child(button)
	return {"label": label, "button": button, "row": card, "box": row}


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
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		heading.add_child(label)
		var actions := HBoxContainer.new()
		row.add_child(actions)
		var quantity := SpinBox.new()
		quantity.min_value = 1
		quantity.max_value = 999
		quantity.step = 1
		quantity.value = 1
		quantity.name = "Quantity"
		quantity.tooltip_text = "거래 수량"
		quantity.suffix = "개"
		quantity.custom_minimum_size.x = 100
		heading.add_child(quantity)
		var buy := Button.new()
		buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buy.pressed.connect(_on_trade.bind(resource_id, "buy"))
		actions.add_child(buy)
		var sell := Button.new()
		sell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sell.pressed.connect(_on_trade.bind(resource_id, "sell"))
		actions.add_child(sell)
		var limit := Kit.label(row, "", "Bad", true)
		limit.visible = false
		_trade_rows[resource_id] = {"row": row, "label": label, "limit": limit, "quantity": quantity, "buy": buy, "sell": sell}
		quantity.value_changed.connect(_on_quantity_changed)
	_trade_hint.visible = _trade_rows.is_empty()


func _refresh() -> void:
	var available := is_instance_valid(_resources)
	if _section == "cooking":
		_meal_workbench.refresh()
	var stocks: Array[String] = []
	for resource_id in RESOURCE_NAMES:
		if _section != "" and resource_id != "gold":
			continue
		stocks.append("%s%s %d" % [ItemIcons.inline_icon(resource_id), RESOURCE_NAMES[resource_id], _resources.get_amount(resource_id) if available else 0])
	_stock_label.text = " · ".join(stocks)
	_stock_label.visible = _section != "cooking" and not (_section == "alchemy" and _guild_mode == "제조")
	var market := get_tree().get_first_node_in_group("village_services") if is_inside_tree() else null
	var purse: int = market.market_left() if market != null else -1   # -1 = 한도 없음
	_purse_label.visible = purse >= 0 and (_section != "cooking" and (_section != "alchemy" or _guild_mode == "물약 판매"))
	if purse >= 0:
		_purse_label.text = "시장 매입 잔액  %d / %d골드" % [purse, market.market_total()]
		_purse_label.tooltip_text = "오늘 시장이 물건을 사는 데 쓸 수 있는 금액입니다."
	for recipe_id in _recipe_rows:
		var recipe := CookingRecipes.get_recipe(recipe_id)
		var cooked_stock: int = _resources.get_amount(recipe.output) if available else 0
		_recipe_rows[recipe_id].label.text = _describe("%s ×%d" % [_recipe_name(recipe_id, recipe.display_name), recipe.output_amount], cooked_stock, recipe.inputs, _recipe_effect(recipe))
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
		if _alternative.get(potion_id, false):
			potion.ingredients = PotionData.alternate(potion_id)
		var stock: int = _potions.get_stock(potion_id)
		var locked := AlchemyGuild3D.potion_block(tree, potion_id) if tree != null else ""
		if locked != "":
			_potion_rows[potion_id].label.text = "%s — 잠김 · %s" % [potion.display_name, locked]
			_potion_rows[potion_id].button.disabled = true
			continue
		_potion_rows[potion_id].label.text = _describe(potion.display_name, stock, potion.ingredients, potion.description)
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
		var stock: int = _resources.get_amount(resource_id) if available else 0
		var title: String = RESOURCE_NAMES.get(resource_id, PotionData.HERBS.get(resource_id, resource_id))
		row.label.text = "%s  ·  보유 %d" % [title, stock] if _section == "" else "보유 %d개" % stock
		if resource_id in PotionData.MARKET_HERBS and available:
			row.label.text += " · 오늘 4종 합계 %d/4개 남음" % PotionCraftService.market_remaining(_resources)
		var issues: Array[String] = []
		for direction in ["buy", "sell"]:
			var buying: bool = direction == "buy"
			var price: int = _economy.get_resource_price(resource_id, direction)
			var valid := available and price > 0 and quantity <= int(_resources.MAX_AMOUNT) / price
			var total := price * quantity if valid else 0
			var verb := "구매" if buying else "판매"
			var problem := _trade_reason(resource_id, quantity, buying, price, total, purse)
			var button: Button = row[direction]
			button.disabled = _action_busy or not problem.is_empty()
			button.text = "%s  %d골드" % [verb, total] if valid else verb + " 불가"
			button.tooltip_text = problem if not problem.is_empty() else "%s %d개 · 개당 %d골드" % [title, quantity, price]
			if valid and not problem.is_empty() and (_section != "" or not buying and purse >= 0 and total > purse):
				issues.append("%s  %s" % [verb, problem])
		row.limit.visible = not issues.is_empty()
		row.limit.text = "\n".join(issues)
	_refresh_shelf()


func _trade_reason(id: String, count: int, buying: bool, price: int, total: int, purse: int) -> String:
	if not is_instance_valid(_resources):
		return "물자 정보를 불러올 수 없습니다"
	if buying and id in PotionData.MARKET_HERBS and count > PotionCraftService.market_remaining(_resources):
		return "오늘 약초 %d개 남음" % PotionCraftService.market_remaining(_resources)
	if price <= 0:
		return "거래 가격이 없습니다"
	if total <= 0:
		return "수량을 줄여 주세요"
	var debit := "gold" if buying else id
	var credit := id if buying else "gold"
	var spend := total if buying else count
	var gain := count if buying else total
	var missing: int = spend - _resources.get_amount(debit)
	if missing > 0:
		return "%d골드 부족" % missing if buying else "재고 %d개 부족" % missing
	if not buying and purse >= 0 and total > purse:
		return "오늘은 %d개까지 판매 가능" % (purse / price) if purse >= price else "오늘 시장 매입 마감"
	if not _can_exchange({debit: spend}, {credit: gain}):
		return "보관 공간 부족" if buying else "골드 보관 한도 초과"
	return ""


## 가게에서는 이름이 판 위에 있으니 효과·재료를 줄로 나누고, 전체 보기에서는 한 줄로 적는다.
func _describe(title: String, stock: int, inputs: Dictionary, effect: String) -> String:
	if _section == "":
		return "%s (보유 %d) — %s%s" % [title, stock, _requirements(inputs), " · " + effect if effect != "" else ""]
	return "%s보유 %d\n%s" % [effect + "\n" if effect != "" else "", stock, _requirements(inputs, "\n")]


static func _recipe_effect(recipe: RecipeData) -> String:
	return "포만감 %d, 밤 준비로 먹으면 공격력 %d%% 오름" % [int(recipe.efficiency), roundi(DungeonManager.food_attack_bonus(int(recipe.efficiency)) * 100)]


## 왼쪽 판의 물건마다 지금 할 수 있는지 한 줄로 적는다.
func _refresh_shelf() -> void:
	for b in _shelf.get_children():
		if not b.name.begins_with("Product_"):
			continue
		var state := _state_of(str(b.name).trim_prefix("Product_"))
		b.text = "%s\n%s" % [b.get_meta("title"), state[0]]
		var dim := Color(Kit.ROOM.DISABLED_TEXT)
		if state[1]:
			b.remove_theme_color_override("font_color")
			b.remove_theme_color_override("icon_normal_color")
		else:
			b.add_theme_color_override("font_color", dim)
			b.add_theme_color_override("icon_normal_color", Color(0.6, 0.55, 0.5))


## [한 줄 상태, 지금 할 수 있는가]
func _state_of(id: String) -> Array:
	var owned := func(key: String) -> int: return _resources.get_amount(key) if is_instance_valid(_resources) else 0
	if _section in ["trade", "grocery"]:
		return ["보유 %d" % owned.call(id), true]
	var inputs := {}
	var ready := false
	if _section == "cooking":
		inputs = CookingRecipes.get_recipe(id).inputs
		ready = not _recipe_rows[id].button.disabled
	elif _guild_mode == "제조":
		var locked := AlchemyGuild3D.potion_block(get_tree(), id) if is_inside_tree() else ""
		if locked != "":
			return [locked, false]
		inputs = PotionData.alternate(id) if _alternative.get(id, false) else PotionData.get_definition(id).ingredients
		ready = not _potion_rows[id].button.disabled
	else:
		var button: Button = _shop_rows[int(id)].button
		var entry: Dictionary = AlchemyGuild3D.SHOP[int(id)]
		return [button.tooltip_text if button.disabled and button.tooltip_text != "" else "골드 %d, 보유 %d" % [int(entry[_shop_rows[int(id)].direction]), owned.call(str(entry.id))], not button.disabled]
	for key in inputs:
		var gap: int = int(inputs[key]) - owned.call(key)
		if gap > 0:
			return ["%s %d 부족" % [RESOURCE_NAMES.get(key, PotionData.HERBS.get(key, key)), gap], false]
	return ["만들 수 있음" if ready else "보관 공간 부족", ready]


func _requirements(inputs: Dictionary, joiner := " · ") -> String:
	var result: Array[String] = []
	for resource_id in inputs:
		var owned: int = _resources.get_amount(resource_id) if is_instance_valid(_resources) else 0
		var gap: int = maxi(0, int(inputs[resource_id]) - owned)
		var shortage := " [color=#ff9d8c](%d 부족)[/color]" % gap if gap > 0 else ""
		result.append("%s%s %d/%d%s" % [ItemIcons.inline_icon(resource_id), RESOURCE_NAMES.get(resource_id, PotionData.HERBS.get(resource_id, resource_id)), owned, inputs[resource_id], shortage])
	return joiner.join(result)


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
		SoundBank.play(self, "ui_confirm")
		_feedback_label.text = "%s Lv.%d · %s" % [AlchemyGuild3D.NAME, AlchemyGuild3D.level_of(guild), AlchemyGuild3D.EFFECTS.get(AlchemyGuild3D.level_of(guild), "")]
	_refresh()


func _toggle_formula(enabled: bool, id: String) -> void:
	_alternative[id] = enabled
	_refresh()


func _on_potion(potion_id: String) -> void:
	if _action_busy:
		return
	_action_busy = true
	var result: Dictionary = _potions.craft(potion_id, _alternative.get(potion_id, false))
	_finish("potion", result, "용병 상세에서 치유 포션을 장착하세요." if potion_id == "healing_potion" else "포션을 만들었습니다.")


func _on_trade(resource_id: String, direction: String) -> void:
	if _action_busy or Runes3D.market_block(get_tree(), resource_id) != "":
		return
	_action_busy = true
	_request_number += 1
	var request_id := "supply:%d:%d" % [get_instance_id(), _request_number]
	var quantity := int(_trade_rows[resource_id].quantity.value)
	var result: Dictionary = _economy.buy_resource(request_id, resource_id, quantity) if direction == "buy" else _economy.sell_resource(request_id, resource_id, quantity)
	_finish(direction, result, "%s %d개 %s" % [RESOURCE_NAMES.get(resource_id, PotionData.HERBS.get(resource_id, resource_id)), quantity, "구매 완료" if direction == "buy" else "판매 완료"])


func _finish(kind: String, result: Dictionary, success_message: String) -> void:
	var ok := bool(result.get("ok", result.get("success", false)))
	var reason := String(result.get("code", result.get("reason", "")))
	var messages := {"capacity_exceeded": "보관 공간이 부족합니다.", "insufficient_stock": "보유 물자가 부족합니다.", "insufficient_ingredient": "재료가 부족합니다.", "insufficient_ingredients": "재료가 부족합니다.", "unpriced_resource": "거래 가격이 없습니다.", "market_closed": "오늘 시장이 더 살 돈이 없습니다.", "busy": "다른 처리가 끝난 뒤 다시 시도해 주세요."}
	_feedback_label.text = success_message if ok else String(messages.get(reason, "요청을 처리할 수 없습니다."))
	_feedback_label.theme_type_variation = "Good" if ok else "Bad"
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
	if is_instance_valid(_resources):
		_feedback_label.text = ""
	_refresh()
	if _section != "":
		_place.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	open_section("")


## 시설 클릭 진입: 해당 시설이 다루는 행·탭만 보인다(주방=요리, 연금술 공방=포션, 교역소=거래).
func open_section(section: String, only_modes: Array = []) -> void:
	_set_section(section)
	# 2026-11-20 가게 내부: 연금술 길드 작업대(플라스크) = 제조만, 점원 = 물약 판매·길드 성장만.
	for mode in _mode_buttons:
		_mode_buttons[mode].visible = only_modes.is_empty() or only_modes.has(mode)
	if not only_modes.is_empty() and _section == "alchemy":
		_set_guild_mode(str(only_modes[0]))
	var shop := ShopInteriorUI.find(get_tree())
	$Shade.visible = shop == null or not shop.visible
	_show_panel()


func get_section() -> String:
	return _section


func _set_section(section: String) -> void:
	_section = section if SECTION_TITLES.has(section) else ""
	_title.text = SECTION_TITLES[_section]
	_item_label.text = _title.text
	_guild_mode = "제조"
	_menu.visible = _section != "" and _section != "cooking"
	_meal_workbench.visible = _section == "cooking"
	_meal_footer.visible = _section == "cooking"
	_feedback_label.visible = _section != "cooking"
	_tabs.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	for row in _recipe_rows.values() + _potion_rows.values() + _shop_rows + [_guild_row]:
		row.box.vertical = _section != ""
	_guild_modes.visible = _section == "alchemy"
	_tabs.tabs_visible = _section == ""
	var trading := _section in ["trade", "grocery"]
	_tabs.set_tab_hidden(0, trading)
	_tabs.set_tab_hidden(1, not trading and _section != "")
	_tabs.current_tab = 1 if trading else 0
	# 가게 창은 고른 상품 한 줄만 보이므로 스크롤 없이 내용만큼 늘린다(쓸데없는 스크롤바 방지).
	for scroll in _tabs.get_children():
		(scroll as ScrollContainer).vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if _section in ["", "cooking"] else ScrollContainer.SCROLL_MODE_DISABLED
	_category = ""
	_build_shelf()
	if is_instance_valid(_resources):
		_feedback_label.text = ""


func _fit_counter() -> void:
	k = Kit.scale_for(size)
	theme = Kit.theme(Kit.ROOM, k)
	# 위의 간판과 돈주머니 위로 밧줄이 지나가지 않게 한다.
	Kit.hang(_menu, k, 32 * k)
	Kit.hang(_counter, k, 12 * k)
	for button in _shelf.get_children():
		_size_product(button)
	_place.call_deferred()


## 가게에서는 두 판을 방 양쪽에 매달고, 전체 보기는 가운데 판 하나.
func _place() -> void:
	_counter.size = Vector2.ZERO
	if _section == "cooking":
		_counter.size = (size - Vector2(40, 40)).min(Vector2(530, 740) * k)
		_counter.position = Vector2(size.x - _counter.size.x - 24 * k, (size.y - _counter.size.y) / 2)
		return
	if _section == "":
		_counter.size = (size - Vector2(40, 40)).min(Vector2(1010, 640) * k)
		_counter.position = (size - _counter.size) / 2
		return
	var wide := minf(440 * k, size.x * 0.46)
	_counter.size = Vector2(wide, 0)
	_counter.position = Vector2(size.x - _counter.size.x - 28 * k, 26 * k)
	var start := 116 * k
	var tall := size.y - start - 28 * k
	_shelf_scroll.custom_minimum_size.y = 0
	var rest := _menu.get_combined_minimum_size().y
	_shelf_scroll.custom_minimum_size.y = maxf(60 * k, minf(_shelf.get_combined_minimum_size().y, tall - rest))
	_menu.size = Vector2(minf(372 * k, size.x * 0.42), 0)
	_menu.position = Vector2(28 * k, start)
	# 줄바꿈하는 글은 폭이 정해진 다음 프레임에야 제 높이를 안다. 그대로 두면 판이 화면 아래로 길게 남는다
	await get_tree().process_frame
	if _section != "":
		_counter.size.y = 0
		_counter.position.x = size.x - _counter.size.x - 28 * k


func _size_product(button: Button) -> void:
	button.custom_minimum_size = Vector2(0, 66 * k)
	button.add_theme_constant_override("icon_max_width", roundi(44 * k))
	button.add_theme_constant_override("h_separation", roundi(12 * k))


func _set_guild_mode(mode: String) -> void:
	_guild_mode = mode
	_category = ""
	_feedback_label.text = ""
	_build_shelf()
	_refresh()


func _set_category(category: String) -> void:
	_category = category
	_build_shelf()
	_refresh()


## 포션 분류: 정의의 "category" → 효과 종류(회복·강화) → 특수.
static func potion_category(potion_id: String) -> String:
	var def: Dictionary = PotionData.DEFINITIONS.get(potion_id, {})
	if def.has("category"):
		return str(def.category)
	match int(def.get("effect_type", PotionData.EffectType.NONE)):
		PotionData.EffectType.HEAL:
			return "회복"
		PotionData.EffectType.ATTACK_BUFF, PotionData.EffectType.ARMOR_BUFF:
			return "강화"
	return "특수"


## 요리 분류: 정의의 "category" → 전투 버프가 있으면 연회(부대) → 희귀 이상은 식사 → 간식.
static func recipe_category(recipe_id: String) -> String:
	var def: Dictionary = CookingRecipes.RECIPE_DEFS.get(recipe_id, {})
	if def.has("category"):
		return str(def.category)
	if not (def.get("buff", {}) as Dictionary).is_empty():
		return "연회"
	return "식사" if int(def.get("tier", RecipeData.Tier.COMMON)) >= RecipeData.Tier.RARE else "간식"


## 누구에게 쓰는지: 포션은 정예 한 명, 버프 요리는 부대. 그 밖은 빈 문자열.
static func target_of(section: String, id: String) -> String:
	if section == "alchemy":
		return "정예"
	if section == "cooking" and recipe_category(id) == "연회":
		return "부대"
	return ""


## 지금 구역의 상품 전체: id → [아이콘 id, 이름, 분류, 대상, 등급(별 수)].
func _products() -> Dictionary:
	var products := {}
	match _section:
		"grocery", "trade":
			for id in _trade_rows:
				if (_section == "trade" or id in FOOD_IDS) and Runes3D.market_block(get_tree(), id) == "":
					products[id] = [id, RESOURCE_NAMES.get(id, PotionData.HERBS.get(id, id)), "약초" if id in PotionData.MARKET_HERBS else str(RESOURCE_CATEGORIES.get(id, "기타")), "", 1]
		"alchemy":
			if _guild_mode == "제조":
				for id in _potion_rows:
					products[id] = [id, PotionData.get_definition(id).display_name, potion_category(id), "지도" if id == PotionData.TRAVEL else "정예", PotionData.required_guild_level(id)]
			elif _guild_mode == "물약 판매":
				for i in _shop_rows.size():
					var id := str(AlchemyGuild3D.SHOP[i].id)
					var potion := id.trim_prefix("potion:")
					products[str(i)] = [potion, AlchemyGuild3D.shop_name(id), potion_category(potion), "", int(AlchemyGuild3D.SHOP[i].level)]
	return products


## 상품이 있는 분류만, 정해 둔 순서대로.
func _categories(products: Dictionary) -> Array:
	var found: Array = []
	for p in products.values():
		if not found.has(p[2]):
			found.append(p[2])
	var order: Array = CATEGORY_ORDER.get(_section, [])
	found.sort_custom(func(a, b):
		var ia := order.find(a) if order.has(a) else 99
		var ib := order.find(b) if order.has(b) else 99
		return ia < ib if ia != ib else str(a) < str(b))
	return found


func _build_shelf() -> void:
	for child in _shelf.get_children():
		_shelf.remove_child(child)
		child.queue_free()
	for child in _category_bar.get_children():
		_category_bar.remove_child(child)
		child.queue_free()
	var all := _products()
	var categories := _categories(all)
	if not categories.has(_category):
		_category = str(categories[0]) if not categories.is_empty() else ""
	# 분류가 둘 이상일 때만 분류 줄을 보인다.
	_category_bar.visible = categories.size() > 1
	for category in categories:
		var tab := Button.new()
		tab.name = "Category_" + str(category)
		tab.text = str(category)
		tab.toggle_mode = true
		tab.focus_mode = Control.FOCUS_NONE
		tab.set_pressed_no_signal(category == _category)
		tab.pressed.connect(_set_category.bind(str(category)))
		_category_bar.add_child(tab)
	var products := {}
	for id in all:
		if all[id][2] == _category:
			products[id] = all[id]
	for id in products:
		var p: Array = products[id]
		var button := Button.new()
		button.name = "Product_" + str(id)
		button.icon = ItemIcons.texture_for(p[0])
		var stars := " " + "★".repeat(clampi(int(p[4]), 1, 5)) if _section in ["alchemy", "cooking"] else ""
		button.set_meta("title", str(p[1]) + stars)
		button.tooltip_text = "대상: %s" % p[3] if str(p[3]) != "" else ""
		button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		button.expand_icon = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_size_product(button)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_pick_product.bind(str(id)))
		_shelf.add_child(button)
	# 아직 팔지 않는 룬 재료는 잠긴 칸으로 보여 조건을 알린다(Runes3D.market_block).
	if _section == "trade" and _category == "룬 재료":
		for id in Runes3D.MATERIALS:
			var block := Runes3D.market_block(get_tree(), id)
			if block == "" or not _trade_rows.has(id):
				continue
			var locked := Button.new()
			locked.name = "Locked_" + id
			locked.icon = ItemIcons.texture_for(id)
			locked.text = "%s\n%s" % [Runes3D.name_of(id), block]
			locked.tooltip_text = block
			locked.disabled = true
			locked.expand_icon = true
			locked.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			locked.alignment = HORIZONTAL_ALIGNMENT_LEFT
			locked.clip_text = true
			_size_product(locked)
			locked.focus_mode = Control.FOCUS_NONE
			_shelf.add_child(locked)
	_shelf_scroll.visible = _shelf.get_child_count() > 0
	_refresh_shelf()
	_pick_product(str(products.keys()[0]) if not products.is_empty() else "")


func _pick_product(id: String) -> void:
	_picked = id
	var preview_id := ""
	if _section in ["alchemy", "trade", "grocery"] and not id.is_empty():
		var product: Array = _products().get(id, [])
		if not product.is_empty():
			preview_id = str(product[0]).trim_prefix("potion:")
	_herbal_preview.set_item(preview_id)
	if _section != "":
		_item_label.text = str(_products()[id][1]) if id != "" else AlchemyGuild3D.NAME if _section == "alchemy" else _title.text
	if is_instance_valid(_resources) and _feedback_label != null:
		_feedback_label.text = ""
	for button in _shelf.get_children():
		button.set_pressed_no_signal(button.name == "Product_" + id)
	for mode in _mode_buttons:
		_mode_buttons[mode].set_pressed_no_signal(mode == _guild_mode)
	for key in _recipe_rows:
		_recipe_rows[key].row.visible = _section == ""
	for key in _potion_rows:
		_potion_rows[key].row.visible = _section == "" or (_section == "alchemy" and _guild_mode == "제조" and key == id)
	_guild_row.row.visible = _section == "alchemy" and _guild_mode == "길드 성장"
	for i in _shop_rows.size():
		_shop_rows[i].row.visible = _section == "alchemy" and _guild_mode == "물약 판매" and str(i) == id
	for key in _trade_rows:
		_trade_rows[key].row.visible = (_section == "" or (_section in ["trade", "grocery"] and key == id)) and Runes3D.market_block(get_tree(), key) == ""
	_trade_hint.visible = _trade_rows.is_empty() or (_section == "grocery" and id == "")
	_place.call_deferred()


func _show_panel() -> void:
	var shop := ShopInteriorUI.find(get_tree())
	var in_room := shop != null and shop.visible and _section != ""
	if in_room:
		shop.show_tags(false)
	var leave := in_room and shop.kind in ShopInteriorUI.COUNTER_ONLY
	_close_button.text = "나가기" if leave else "닫기" if in_room else "×"
	_close_button.tooltip_text = "마을로 나가기 (Esc)" if leave else "닫기 (Esc)"
	_refresh()
	show()
	_close_button.grab_focus()


func close() -> void:
	hide()
	# 점원만 있는 가게(주방·시장·식료품점)는 이 판이 가게의 전부라 함께 나간다.
	var shop := ShopInteriorUI.find(get_tree())
	if shop != null and shop.visible:
		if shop.kind in ShopInteriorUI.COUNTER_ONLY:
			shop.close()
		else:
			shop.close_panel()
			shop.show_tags(true)
