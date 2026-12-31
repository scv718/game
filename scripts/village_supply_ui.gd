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

const Frame := preload("res://scripts/shop_frame.gd")
const FRAME_TITLES := {"grocery": "식료품점", "cooking": "주방", "alchemy": "연금술 길드", "trade": "시장"}
## 2026-12-31 가게에서는 창 틀(shop_frame) 하나에 왼쪽 물건 칸, 오른쪽 양피지를 둔다. 전체 보기("")는 줄로 늘어놓은 넓은 판 하나.
var k := 1.0
var _shelf := GridContainer.new()
var _shelf_scroll: ScrollContainer
var _menu: Frame               # 가게 창
var _page: VBoxContainer       # 가게 창 안쪽
var _paper: VBoxContainer      # 고른 물건을 적은 양피지
var _strip: VBoxContainer      # 물건 칸 아래 띠(재료·가진 것·시장 돈)
var _cost_row: HBoxContainer
var _act: Button
var _foot: Label
var _batch := SpinBox.new()    # 한 번에 만들거나 팔 물약 수
var _buying := true
var _side_tabs := {}           # 사기·팔기
var _counter: PanelContainer   # 전체 보기 판
var _window_close: Button
var _item_label: Label
var _picked := ""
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
var _category_bar := HBoxContainer.new()
var _category := ""

var _resources: Node = null
var _economy: RefCounted
var _cooking: Node
var _meal_workbench: HBoxContainer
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
	_menu = Frame.new()
	_menu.name = "MenuBoard"
	add_child(_menu)
	_menu.setup(close)
	_menu.close_button.focus_mode = Control.FOCUS_ALL
	for mode in ["제조", "물약 판매", "길드 성장"]:
		_mode_buttons[mode] = _menu.add_tab({"제조": "만들기", "물약 판매": "물약 팔기", "길드 성장": "길드 키우기"}[mode], _set_guild_mode.bind(mode))
	for side in ["사기", "팔기"]:
		_side_tabs[side] = _menu.add_tab(side, _set_side.bind(side == "사기"))
	_page = VBoxContainer.new()
	_menu.body.add_child(_page)
	_batch.min_value = 1
	_batch.max_value = 20
	_batch.hide()
	_batch.value_changed.connect(_on_quantity_changed)
	add_child(_batch)
	_counter = Kit.board(self)
	_counter.name = "ItemBoard"
	var content := VBoxContainer.new()
	_counter.add_child(content)
	var heading := HBoxContainer.new()
	content.add_child(heading)
	_item_label = Kit.label(heading, "", "Title", true)
	_window_close = Kit.close_button(heading, "Esc", close)
	_window_close.focus_mode = Control.FOCUS_ALL
	_window_close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_close_button = _window_close
	_stock_label = RichTextLabel.new()
	_stock_label.bbcode_enabled = true
	_stock_label.fit_content = true
	_stock_label.scroll_active = false
	_stock_label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
	_menu.body.add_child(_meal_workbench)
	_meal_workbench.setup(_cooking, _menu)
	_meal_workbench.hide()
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
	var row := HBoxContainer.new()
	card.add_child(row)
	var head := HBoxContainer.new()
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(head)
	ItemIcons.add_icon(head, item_id, 64)
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
	if _section != "":
		_menu.refresh_wallet()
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


func _describe(title: String, stock: int, inputs: Dictionary, effect: String) -> String:
	return "%s (보유 %d) — %s%s" % [title, stock, _requirements(inputs), " · " + effect if effect != "" else ""]


static func _recipe_effect(recipe: RecipeData) -> String:
	return "포만감 %d, 밤 준비로 먹으면 공격력 %d%% 오름" % [int(recipe.efficiency), roundi(DungeonManager.food_attack_bonus(int(recipe.efficiency)) * 100)]


## 물건 카드마다 값이나 가진 수, 지금 할 수 없으면 이유를 적는다.
func _refresh_shelf() -> void:
	if _paper == null:
		return
	for b in _shelf.get_children():
		if b.name.begins_with("Product_"):
			var state := _state_of(str(b.name).trim_prefix("Product_"))
			_menu.note(b, state[0], state[1], state[2])
	_fill_side()


## [카드 아래 한 줄, 지금 할 수 있는가, 값이면 그 물자 id]
func _state_of(id: String) -> Array:
	if _section in ["trade", "grocery"]:
		var price: int = _economy.get_resource_price(id, "buy" if _buying else "sell")
		return [str(price), true, "gold"] if price > 0 else ["거래하지 않음", false, ""]
	if _guild_mode == "물약 판매":
		var entry: Dictionary = AlchemyGuild3D.SHOP[int(id)]
		if AlchemyGuild3D.level_of(AlchemyGuild3D.find(get_tree())) < int(entry.level):
			return ["길드 레벨 %d" % int(entry.level), false, ""]
		return [str(entry[_shop_rows[int(id)].direction]), true, "gold"]
	var locked := AlchemyGuild3D.potion_block(get_tree(), id) if is_inside_tree() else ""
	if locked != "":
		return ["길드 레벨 %d" % PotionData.required_guild_level(id), false, ""]
	return ["가진 것 %d" % _potions.get_stock(id), true, ""]


func _amount_of(id: String) -> int:
	return _resources.get_amount(id) if is_instance_valid(_resources) else 0


static func _name_of(id: String) -> String:
	return RESOURCE_NAMES.get(id, PotionData.HERBS.get(id, id))


## 고른 물건을 오른쪽 양피지에 적고 단추를 맞춘다.
func _fill_side() -> void:
	if _paper == null or _section in ["", "cooking"] or _guild_mode == "길드 성장":
		return
	Kit.clear(_paper)
	Kit.clear(_cost_row)
	Kit.clear(_strip)
	var product: Array = _products().get(_picked, [])
	_act.visible = not product.is_empty()
	if product.is_empty():
		Kit.label(_paper, "거래할 수 있는 상품이 없습니다.", "", true)
		return
	_menu.socket(_paper, ItemIcons.texture_for(product[0]), 92)
	_menu.middle(Kit.label(_paper, product[1], "Head", true))
	var block := ""
	var foot := ""
	if _section in ["trade", "grocery"]:
		var direction := "buy" if _buying else "sell"
		var count := int(_trade_rows[_picked].quantity.value)
		var price: int = _economy.get_resource_price(_picked, direction)
		var have := _amount_of(_picked)
		var after := have + (count if _buying else -count)
		var market := get_tree().get_first_node_in_group("village_services")
		_menu.fact(_paper, "가진 것", str(have))
		_menu.fact(_paper, "하나에", "%d골드" % price)
		_menu.fact(_paper, "사고 나면" if _buying else "팔고 나면", str(maxi(0, after)), "GOOD" if _buying else "BAD")
		if _buying and _picked in PotionData.MARKET_HERBS and is_instance_valid(_resources):
			_menu.fact(_paper, "오늘 남은 약초", "%d / 4" % PotionCraftService.market_remaining(_resources))
		_menu.costs(_cost_row, {"gold": price * count}) if _buying else Kit.price(_cost_row, "gold", price * count, k)
		block = _trade_reason(_picked, count, _buying, price, price * count, market.market_left() if market != null else -1)
		_act.text = "%d개 %s" % [count, "사기" if _buying else "팔기"]
		foot = "%s 골드 %d" % ["남는" if _buying else "받은 뒤", _amount_of("gold") + price * count * (-1 if _buying else 1)]
		_show_owned() if _buying else _show_purse()
	elif _guild_mode == "제조":
		var potion := PotionData.get_definition(_picked)
		var inputs: Dictionary = PotionData.alternate(_picked) if _alternative.get(_picked, false) else potion.ingredients
		var count := int(_batch.value)
		_menu.rule(_paper)
		Kit.label(_paper, potion.description, "", true)
		_menu.fact(_paper, "가진 것", "%d병" % _potions.get_stock(_picked))
		var total := {}
		for id in inputs:
			total[id] = int(inputs[id]) * count
			if block == "" and _amount_of(id) < total[id]:
				block = "%s %d개 부족" % [_name_of(id), total[id] - _amount_of(id)]
		if block == "" and not _can_exchange(total, {_potions.stock_key(_picked): count}):
			block = "보관 공간 부족"
		var locked := AlchemyGuild3D.potion_block(get_tree(), _picked)
		block = locked if locked != "" else block
		_menu.costs(_cost_row, total)
		_act.text = "%d병 만들기" % count
		foot = "만든 물약은 용병 창에서 나눠 줍니다"
		_show_ingredients(inputs)
	else:
		var row: Dictionary = _shop_rows[int(_picked)]
		var entry: Dictionary = AlchemyGuild3D.SHOP[int(_picked)]
		var selling: bool = row.direction == "sell"
		var count := int(_batch.value)
		var have := _amount_of(str(entry.id))
		var price := int(entry[row.direction])
		_menu.fact(_paper, "가진 것", "%d병" % have)
		_menu.fact(_paper, "하나에", "%d골드" % price)
		_menu.fact(_paper, "팔고 나면" if selling else "사고 나면", "%d병" % maxi(0, have + (-count if selling else count)), "BAD" if selling else "GOOD")
		Kit.price(_cost_row, "gold", price * count, k)
		block = AlchemyGuild3D.shop_block(get_tree(), entry, row.direction)
		if block == "" and selling and have < count:
			block = "%d병 부족" % (count - have)
		_act.text = "%d병 %s" % [count, "팔기" if selling else "사기"]
		foot = "받은 뒤 골드 %d" % (_amount_of("gold") + price * count) if selling else ""
		_show_purse()
	_act.disabled = _action_busy or block != ""
	var said := _feedback_label.text
	_foot.text = block if block != "" and said == "" else said if said != "" else foot
	_foot.theme_type_variation = "Bad" if block != "" and said == "" else String(_feedback_label.theme_type_variation) if said != "" else "Small"


func _strip_title(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	_strip.add_child(row)
	var head := Kit.label(row, text, "Head")
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_theme_font_size_override("font_size", maxi(12, roundi(14 * k)))
	return row


func _show_owned() -> void:
	_strip_title("지금 가진 것")
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", roundi(14 * k))
	flow.add_theme_constant_override("v_separation", roundi(2 * k))
	_strip.add_child(flow)
	var products := _products()
	for id in products:
		if _amount_of(id) == 0 and products.size() > 12:
			continue
		Kit.price(flow, id, _amount_of(id), k, 15).tooltip_text = products[id][1]


func _show_purse() -> void:
	var market := get_tree().get_first_node_in_group("village_services")
	if market == null or market.market_left() < 0:
		_show_owned()
		return
	var row := _strip_title("오늘 마을이 더 사 줄 수 있는 돈")
	Kit.label(row, "%d / %d" % [market.market_left(), market.market_total()], "Num")
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12 * k
	bar.max_value = maxi(1, market.market_total())
	bar.value = market.market_left()
	bar.add_theme_stylebox_override("fill", Kit.Style.flat(Color("d69a35"), 0, Color("0d0e18"), 1))
	_strip.add_child(bar)
	Kit.label(_strip, "시장, 식료품점, 연금술 길드가 함께 씁니다. 아침마다 다시 찹니다.", "Small", true)


func _show_ingredients(inputs: Dictionary) -> void:
	var head := _strip_title("한 병에 들어가는 재료")
	if not PotionData.alternate(_picked).is_empty():
		var swap := Button.new()
		swap.name = "SwapFormula"
		swap.text = "다른 재료로"
		swap.toggle_mode = true
		swap.focus_mode = Control.FOCUS_NONE
		swap.set_pressed_no_signal(_alternative.get(_picked, false))
		swap.toggled.connect(func(on: bool): _toggle_formula.call_deferred(on, _picked))
		head.add_child(swap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(16 * k))
	_strip.add_child(row)
	for id in inputs:
		var item := HBoxContainer.new()
		row.add_child(item)
		_menu.socket(item, ItemIcons.texture_for(id), 40)
		var words := VBoxContainer.new()
		words.alignment = BoxContainer.ALIGNMENT_CENTER
		words.add_theme_constant_override("separation", 0)
		item.add_child(words)
		Kit.label(words, "%s %d개" % [_name_of(id), int(inputs[id])])
		Kit.label(words, "가진 것 %d" % _amount_of(id), "Small" if _amount_of(id) >= int(inputs[id]) else "Bad")


## 가게 창 안쪽을 지금 구역에 맞게 다시 만든다.
func _build_page() -> void:
	_paper = null
	Kit.clear(_page)
	_page.visible = _section not in ["", "cooking"]
	if not _page.visible:
		return
	if _section == "alchemy" and _guild_mode == "길드 성장":
		_build_growth()
		return
	var columns := _menu.columns(_page)
	columns[0].get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	_category_bar = HBoxContainer.new()
	_category_bar.name = "CategoryBar"
	_category_bar.add_theme_constant_override("separation", roundi(6 * k))
	columns[0].add_child(_category_bar)
	_shelf_scroll = ScrollContainer.new()
	_shelf_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_shelf_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_shelf_scroll.resized.connect(_size_products)
	columns[0].add_child(_shelf_scroll)
	_shelf = GridContainer.new()
	_shelf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["h_separation", "v_separation"]:
		_shelf.add_theme_constant_override(side, roundi(8 * k))
	_shelf_scroll.add_child(_shelf)
	var strip := Kit.board(columns[0], "Card")
	strip.custom_minimum_size.y = 118 * k
	_strip = VBoxContainer.new()
	strip.add_child(_strip)
	_paper = _menu.paper(columns[1])
	var amount := VBoxContainer.new()
	amount.name = "Amount"
	columns[1].add_child(amount)
	_cost_row = HBoxContainer.new()
	_cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cost_row.add_theme_constant_override("separation", roundi(14 * k))
	columns[1].add_child(_cost_row)
	_act = _menu.primary(columns[1], "", _act_pressed)
	_act.name = "ShopAction"
	_foot = _menu.middle(Kit.label(columns[1], "", "Small"))
	_foot.clip_text = true


func _build_growth() -> void:
	var guild := AlchemyGuild3D.find(get_tree())
	var rows := [["레벨 1", "치유 포션과 상태를 풀어 주는 물약", 1]]
	for level in AlchemyGuild3D.EFFECTS:
		rows.append(["레벨 %d" % level, AlchemyGuild3D.EFFECTS[level], level])
	_menu.growth(_page, "길드 키우기", "더 좋은 물약을 만들고 팔 수 있습니다.", rows, AlchemyGuild3D.level_of(guild) if guild != null else 1,
		AlchemyGuild3D.next_cost(guild) if guild != null else {}, AlchemyGuild3D.upgrade_block(guild) if guild != null else "연금술 길드가 없습니다", _on_guild_upgrade, "GuildGrow")
	_page.get_child(0).size_flags_vertical = Control.SIZE_EXPAND_FILL


func _act_pressed() -> void:
	if _section in ["trade", "grocery"]:
		_on_trade(_picked, "buy" if _buying else "sell")
	elif _guild_mode == "제조":
		_on_potion(_picked, int(_batch.value))
	else:
		_on_guild_shop(int(_picked), _shop_rows[int(_picked)].direction, int(_batch.value))


func _set_side(buying: bool) -> void:
	_buying = buying
	_feedback_label.text = ""
	_dress()
	_refresh()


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


func _on_guild_shop(index: int, direction: String, count := 1) -> void:
	var entry: Dictionary = AlchemyGuild3D.SHOP[index]
	var done := 0
	while done < count and AlchemyGuild3D.shop_trade(get_tree(), entry, direction):
		done += 1
	if done > 0:
		_feedback_label.text = "%s %d개를 %s." % [AlchemyGuild3D.shop_name(str(entry.id)), done, "샀습니다" if direction == "buy" else "팔았습니다"]
		_feedback_label.theme_type_variation = "Good"
	_refresh()


func _on_guild_upgrade() -> void:
	var guild := AlchemyGuild3D.find(get_tree())
	if guild != null and AlchemyGuild3D.upgrade(guild):
		SoundBank.play(self, "ui_confirm")
		_feedback_label.text = "%s Lv.%d · %s" % [AlchemyGuild3D.NAME, AlchemyGuild3D.level_of(guild), AlchemyGuild3D.EFFECTS.get(AlchemyGuild3D.level_of(guild), "")]
	if _section == "alchemy" and _guild_mode == "길드 성장":
		_build_page()
	_refresh()


func _toggle_formula(enabled: bool, id: String) -> void:
	_alternative[id] = enabled
	_refresh()


func _on_potion(potion_id: String, count := 1) -> void:
	if _action_busy:
		return
	_action_busy = true
	var result: Dictionary = _potions.craft(potion_id, _alternative.get(potion_id, false))
	var ok := func(r: Dictionary) -> bool: return bool(r.get("ok", r.get("success", false)))
	var made := int(ok.call(result))
	while made > 0 and made < count and ok.call(_potions.craft(potion_id, _alternative.get(potion_id, false))):
		made += 1
	_finish("potion", result, "%s %d병을 만들었습니다." % [PotionData.get_definition(potion_id).display_name, made])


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
	if _section == "alchemy":
		for mode in _mode_buttons:
			_mode_buttons[mode].visible = only_modes.is_empty() or only_modes.has(mode)
		_set_guild_mode(str(only_modes[0]) if not only_modes.is_empty() else "제조")
	var shop := ShopInteriorUI.find(get_tree())
	$Shade.visible = shop == null or not shop.visible
	_show_panel()


func get_section() -> String:
	return _section


func _set_section(section: String) -> void:
	_section = section if SECTION_TITLES.has(section) else ""
	_title_text()
	_guild_mode = "제조"
	_buying = true
	_menu.visible = _section != ""
	_counter.visible = _section == ""
	_close_button = _window_close if _section == "" else _menu.close_button
	_meal_workbench.visible = _section == "cooking"
	_category = ""
	_dress()
	_build_page()
	_build_shelf()
	if is_instance_valid(_resources):
		_feedback_label.text = ""
	_place.call_deferred()


func _title_text() -> void:
	_item_label.text = SECTION_TITLES[_section]
	_menu.set_title(FRAME_TITLES.get(_section, ""))


## 이름판·깃발 탭·지갑을 지금 구역에 맞춘다.
func _dress() -> void:
	var trading := _section in ["trade", "grocery"]
	var making: bool = _section == "alchemy" and not _mode_buttons["길드 성장"].visible
	_menu.tabs.visible = trading or _section == "alchemy" and not making
	for side in _side_tabs:
		_side_tabs[side].visible = trading
	if trading:
		for mode in _mode_buttons:
			_mode_buttons[mode].visible = false
	_menu.choose_tab(_side_tabs["사기" if _buying else "팔기"] if trading else _mode_buttons[_guild_mode])
	if _section == "alchemy":
		_menu.set_title("조합 플라스크" if making else "길드 점원")
	_menu.set_wallet(["gold", "herb"] if making else ["gold", "herb", "stone"] if _section == "alchemy" and _guild_mode == "길드 성장" else ["crop", "meat"] if _section == "cooking" else ["gold"])


func _fit_counter() -> void:
	k = Kit.scale_for(size)
	theme = Kit.theme(Kit.ROOM, k)
	Kit.hang(_counter, k, 12 * k)
	_menu.place(size, k)
	_meal_workbench.build()
	_build_page()
	_build_shelf()
	_refresh()
	_place.call_deferred()


func _place() -> void:
	_menu.place(size, k)
	_counter.size = Vector2.ZERO
	_counter.size = (size - Vector2(40, 40)).min(Vector2(1010, 640) * k)
	_counter.position = (size - _counter.size) / 2


## 카드가 칸을 꽉 채우게 줄 수에 맞춰 키운다. 세 줄이 넘으면 굴린다.
func _size_products() -> void:
	if _paper == null:
		return
	var count := _shelf.get_child_count()
	if count == 0:
		return
	_shelf.columns = 2 if count <= 4 else 3 if count <= 6 else 4
	var rows := clampi(ceili(float(count) / _shelf.columns), 2, 3)
	var gap := 8 * k
	var tall := maxf(96 * k, floorf((_shelf_scroll.size.y - gap * (rows - 1)) / rows))
	for b in _shelf.get_children():
		b.custom_minimum_size.y = tall


func _set_guild_mode(mode: String) -> void:
	_guild_mode = mode
	_category = ""
	_feedback_label.text = ""
	_batch.set_value_no_signal(1)
	_dress()
	_build_page()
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
	if _paper == null:   # 물건 칸이 없는 쪽(전체 보기·주방·길드 성장)
		_pick_product("")
		return
	Kit.clear(_shelf)
	Kit.clear(_category_bar)
	var all := _products()
	var categories := _categories(all)
	if not categories.has(_category):
		_category = ""
	# 분류가 둘 이상일 때만 분류 줄을 보인다. 빈 이름 = 모두.
	_category_bar.visible = categories.size() > 1
	for category in [""] + categories:
		var tab := Button.new()
		tab.name = "Category_" + str(category)
		tab.text = str(category) if category != "" else "모두"
		tab.toggle_mode = true
		tab.focus_mode = Control.FOCUS_NONE
		tab.set_pressed_no_signal(category == _category)
		tab.pressed.connect(_set_category.bind(str(category)))
		_category_bar.add_child(tab)
	var shown := []
	var order := all.keys()
	order.sort_custom(func(a, b): return categories.find(all[a][2]) * 100 + all.keys().find(a) < categories.find(all[b][2]) * 100 + all.keys().find(b))
	for id in order:
		if _category != "" and all[id][2] != _category:
			continue
		var p: Array = all[id]
		shown.append(id)
		var button: Button = _menu.card(_shelf, ItemIcons.texture_for(p[0]), str(p[1]).trim_suffix("의 물약").trim_suffix(" 물약").trim_suffix(" 포션"))
		button.name = "Product_" + str(id)
		button.tooltip_text = "%s\n대상: %s" % [p[1], p[3]] if str(p[3]) != "" else str(p[1])
		button.pressed.connect(_pick_product.bind(str(id)))
	# 아직 팔지 않는 룬 재료는 잠긴 칸으로 보여 조건을 알린다(Runes3D.market_block).
	if _section == "trade" and _category in ["", "룬 재료"]:
		for id in Runes3D.MATERIALS:
			var block := Runes3D.market_block(get_tree(), id)
			if block == "" or not _trade_rows.has(id):
				continue
			var locked: Button = _menu.card(_shelf, ItemIcons.texture_for(id), Runes3D.name_of(id))
			locked.name = "Locked_" + id
			locked.tooltip_text = block
			locked.disabled = true
			_menu.note(locked, block, false)
	_size_products()
	_pick_product(_picked if _picked in shown else str(shown[0]) if not shown.is_empty() else "")
	_refresh_shelf()


func _pick_product(id: String) -> void:
	_picked = id
	var product: Array = _products().get(id, [])
	_herbal_preview.set_item(str(product[0]).trim_prefix("potion:") if not product.is_empty() else "")
	if is_instance_valid(_resources) and _feedback_label != null:
		_feedback_label.text = ""
	if _paper != null:
		for button in _shelf.get_children():
			button.set_pressed_no_signal(button.name == "Product_" + id)
		var amount: Node = _act.get_parent().get_node("Amount")
		Kit.clear(amount)
		if id != "":
			var trading := _section in ["trade", "grocery"]
			Kit.stepper(amount, _trade_rows[id].quantity if trading else _batch, "개" if trading else "병", k)
	for key in _trade_rows:
		_trade_rows[key].row.visible = Runes3D.market_block(get_tree(), key) == ""
	_trade_hint.visible = _trade_rows.is_empty()
	_fill_side()


func _show_panel() -> void:
	var shop := ShopInteriorUI.find(get_tree())
	var in_room := shop != null and shop.visible and _section != ""
	if in_room:
		shop.show_tags(false)
	var leave := in_room and shop.kind in ShopInteriorUI.COUNTER_ONLY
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
