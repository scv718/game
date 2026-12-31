extends Control

## 밤 준비 창(2026-12-31 새 배치). 위는 성벽과 성문 앞에 넣을 것 넷, 아래는 부대 방패를 고르고 요리를 눌러 나눠 주는 식사.
## 셈과 거래는 night_prep_3d.gd가 하고 여기는 보이고 누르기만 한다.

const Kit := preload("res://scripts/window_kit.gd")
const Frame := preload("res://scripts/shop_frame.gd")
const Icons := preload("res://scripts/item_icons.gd")
const Prep := preload("res://scripts/night_prep_3d.gd")
const Rations := preload("res://scripts/night_rations.gd")
const Field := preload("res://scripts/night_field_3d.gd")
const Self := preload("res://scripts/night_prep_ui.gd")
const Meals := preload("res://scripts/meal_catalog.gd")
const Ink := preload("res://ui/field_hud/ink.gd")
const Badges := preload("res://ui/field_hud/badges.gd")
const WALL := preload("res://ui/build/gate.png")
const PICTURES := {"ammo": preload("res://ui/prep/ammo.png"), "charge": preload("res://ui/prep/charge.png"),
	"trap": preload("res://ui/prep/trap.png"), "oil": preload("res://ui/prep/oil.png")}
const GROUP := "night_prep_ui"
const NAMES := {"wood": "목재", "stone": "석재", "herb": "약초", "arcane_dust": "비전 가루"}
const SIZE := Vector2(1020, 668)
const EVERYONE := ""

var k := 1.0
var _prep: Node
var _window := Frame.new()
var _rail := HBoxContainer.new()   # 윗변 오른쪽: 어제처럼, 저절로 채우기
var _dishes: ScrollContainer
var _who := EVERYONE               # 지금 요리를 줄 부대
var _note := ""
var _dirty := false
var _composition := {}
var _composition_poll := 0.0


static func open_in(tree: SceneTree) -> Control:
	var ui: Control = tree.get_first_node_in_group(GROUP)
	if ui == null:
		ui = Self.new()
		var board := tree.get_first_node_in_group("recruitment_ui")   # 가게 안(ShopInteriorUI)과 같은 자리
		(board.get_parent() if board != null else tree.current_scene).add_child(ui)
	ui.open()
	return ui


static func is_open_in(tree: SceneTree) -> bool:
	var ui: Control = tree.get_first_node_in_group(GROUP)
	return ui != null and ui.visible


func _ready() -> void:
	name = "NightPrepUI"
	add_to_group(GROUP)
	add_to_group("blocks_world_input")
	set_meta("own_theme", true)
	z_index = 60
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.035, 0.05, 0.45)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	add_child(_window)
	_window.setup(close)
	_window.set_title("밤 준비")
	_window.add_child(_rail)
	_rail.minimum_size_changed.connect(_place_rail.call_deferred)
	_prep = Prep.service(get_tree())
	_prep.changed.connect(_mark)
	get_node("/root/VillageResources").changed.connect(_mark.unbind(2))
	get_node("/root/GameTime").phase_changed.connect(_on_phase_changed)
	resized.connect(_mark)


func open() -> void:
	_note = ""
	_who = EVERYONE
	visible = true
	_build()


func close() -> void:
	visible = false


func is_open() -> bool:
	return visible


func _on_phase_changed(phase: int, _day: int) -> void:
	if phase == GameTime.Phase.NIGHT:   # 해가 지면 확정
		close()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _mark() -> void:
	_dirty = true


func _process(delta: float) -> void:
	if not visible:
		return
	_composition_poll += delta
	if _composition_poll >= 0.5:
		_composition_poll = 0.0
		_dirty = _dirty or _prep.ration_groups() != _composition
	if _dirty:
		_build()


func _build() -> void:
	_dirty = false
	k = Kit.scale_for(size)
	theme = Kit.theme(Kit.ROOM, k)
	_composition = _prep.ration_groups()
	if not _composition.has(_who):
		_who = EVERYONE
	var rolled := _dishes.scroll_vertical if is_instance_valid(_dishes) else 0
	_window.k = k
	var side := SIZE if _roomy() else SIZE + Vector2(0, 84)
	_window.size = (side * k).min(size - Vector2(40, 90) * k).round()
	_window.position = ((size - _window.size) * 0.5 + Vector2(0, 14 * k)).round()
	_window.set_wallet(NAMES.keys())
	_fill_rail()
	Kit.clear(_window.body)
	var all := _column(_window.body, 12)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", roundi(22 * k))
	all.add_child(top)
	var wall := _pair(top, "성벽", "자원을 넣으면 오늘 밤만 강해집니다")
	_supply(wall, "ammo", "바리스타 탄", "대", "%s초마다 쏘던 것을\n%s초마다 쏩니다" % [str(Ballista3D.INTERVAL).trim_suffix(".0"), str(Prep.AMMO_INTERVAL).trim_suffix(".0")], "돌 성벽 위에 바리스타를 지으면\n넣을 수 있습니다")
	_supply(wall, "charge", "마력탑 충전", "채", "마법 피해가 %d배가 됩니다" % int(Prep.CHARGE_POWER), "마법사가 오른 마력탑이 있으면\n넣을 수 있습니다")
	var gate := _pair(top, "성문 앞", "함정과 기름 중 하나만" if _prep.separate_rations() else "함정, 기름, 부대 식사 중 하나만")
	_pick(gate, "trap", "밟은 적에게 피해 %d.\n살아남으면 느려집니다" % Field.TRAP_DAMAGE)
	_pick(gate, "oil", "적이 몰려오면 %d초 동안 탑니다.\n1초마다 피해 %d" % [Field.OIL_SECONDS, Field.OIL_DAMAGE])
	var low := HBoxContainer.new()
	low.size_flags_vertical = SIZE_EXPAND_FILL
	low.add_theme_constant_override("separation", roundi(14 * k))
	all.add_child(low)
	_meals(low)
	_summary(low)
	_dishes.set_deferred("scroll_vertical", rolled)


func _column(parent: Node, gap: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(gap * k))
	parent.add_child(column)
	return column


func _fill_rail() -> void:
	Kit.clear(_rail)
	if _prep.has_last():
		_button(_rail, "RepeatButton", "어제처럼", _repeat).tooltip_text = "어제 넣은 것 가운데 아직 안 넣은 것을 한꺼번에 넣습니다"
	_button(_rail, "AutoButton", "저절로 채우기 " + ("켜짐" if _prep.auto else "꺼짐"), _toggle_auto).tooltip_text = "해가 질 때 지난번과 같은 준비를 넣습니다. 아직 고른 적이 없으면 탄과 충전만 넣습니다. 언제든 끌 수 있습니다"
	if OS.get_cmdline_user_args().has("--food-review"):
		_button(_rail, "FoodReviewPolicy", "검수 " + ("B · 식사 별도" if _prep.separate_rations() else "A · 기존 택일"), _toggle_food_policy)
	_place_rail.call_deferred()


## 지갑 왼쪽에 붙인다.
func _place_rail() -> void:
	_rail.reset_size()
	var purse: Control = _window._wallet
	_rail.position = Vector2(purse.position.x - _rail.size.x - 10 * k, purse.position.y + (purse.size.y - _rail.size.y) * 0.5).round()


# ── 위: 그림 카드 넷 ─────────────────────────────────────────

func _pair(parent: Node, title: String, words: String) -> HBoxContainer:
	var column := _column(parent, 6)
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	var head := HBoxContainer.new()
	column.add_child(head)
	Kit.label(head, title, "Head")
	Kit.label(head, words, "Small").size_flags_vertical = SIZE_SHRINK_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(10 * k))
	row.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(row)
	return row


## 카드 한 장. 단추를 넣을 아래 줄을 돌려준다.
func _card(parent: Node, id: String, kind: String, title: String, state: String, words: String, done: bool, ready: bool, cost: Dictionary) -> HBoxContainer:
	var card := Kit.board(parent, "CardOn" if done else "Card")
	card.name = id
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	var column := _column(card, 5)
	var art := Kit.picture(column, PICTURES[kind], Vector2(0, 118 * k))
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.modulate = Color.WHITE if ready else Color(0.62, 0.6, 0.64)
	var head := HBoxContainer.new()
	column.add_child(head)
	var name_label := Kit.label(head, title, "Head")
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", maxi(12, roundi(16 * k)))
	Kit.label(head, state, "Good" if done else "Small")
	var text := Kit.label(column, words, "Small", true)
	text.size_flags_vertical = SIZE_EXPAND_FILL
	var foot := HBoxContainer.new()
	foot.custom_minimum_size.y = 40 * k
	column.add_child(foot)
	var price := HBoxContainer.new()
	price.size_flags_horizontal = SIZE_EXPAND_FILL
	foot.add_child(price)
	_window.costs(price, cost)
	return foot


func _supply(parent: Node, kind: String, title: String, counter: String, effect: String, missing: String) -> void:
	var total: int = _prep.total_of(kind)
	var filled: int = mini(_prep.count_of(kind), total)
	var rest := total - filled
	var unit: Dictionary = _prep.unit_cost(kind)
	var cost := {}
	for id in unit:
		if rest > 0:
			cost[id] = unit[id] * rest
	var foot := _card(parent, kind.capitalize() + "Row", kind, title, "%d / %d%s" % [filled, total, counter] if total > 0 else "", effect if total > 0 else missing, total > 0 and rest == 0, total > 0, cost)
	if _prep.is_set(kind):
		_button(foot, "CancelButton", "취소", _cancel.bind(kind))
	if rest > 0:
		var gap: Dictionary = _prep.missing(unit)
		var fill := _button(foot, "FillButton", "채우기" if gap.is_empty() else NAMES[gap.keys()[0]] + " 부족", _fill.bind(kind, title, counter), true)
		fill.disabled = not gap.is_empty()


func _pick(parent: Node, pick: String, effect: String) -> void:
	var chosen: bool = _prep.current_pick() == pick
	var foes: int = _prep.foes()
	var cost: Dictionary = {} if chosen else _prep.pick_cost(pick) if foes > 0 else {}
	var state := "준비됨" if chosen else "%d개" % int(cost.wood) if cost.has("wood") else ""
	var foot := _card(parent, pick.capitalize() + "Card", pick, Prep.PICKS[pick], state, effect, chosen, foes > 0, cost)
	if chosen:
		_button(foot, "CancelButton", "취소", _cancel.bind("pick"))
		return
	var gap: Dictionary = _prep.missing(cost)
	var choose := _button(foot, "ChooseButton", "고르기" if gap.is_empty() else NAMES[gap.keys()[0]] + " 부족", _choose.bind(pick), true)
	choose.disabled = foes == 0 or not gap.is_empty()
	if _prep.rations_active() and not _prep.separate_rations():
		choose.tooltip_text = "고르면 오늘 밤 부대 식사는 쉽니다"


func _fill(kind: String, title: String, counter: String) -> void:
	_note = ""
	_prep.fill(kind)
	var left: int = _prep.total_of(kind) - _prep.count_of(kind)
	if left > 0:
		_note = "자원이 모자라 %s %d%s는 못 채웠습니다" % [title, left, counter]
	_done()


func _cancel(kind: String) -> void:
	_note = "" if _prep.cancel(kind) else "보관 공간이 모자라 돌려받을 수 없습니다"
	_done()


func _choose(pick: String) -> void:
	_note = "" if _prep.choose(pick) else "지금은 고를 수 없습니다"
	_done()


func _repeat() -> void:
	_note = _prep.repeat_last()
	_done()


func _toggle_auto() -> void:
	_prep.auto = not _prep.auto
	_note = ""
	_done()


func _toggle_food_policy() -> void:
	_prep.set_separate_rations(not _prep.separate_rations())
	_build()


func _done() -> void:
	SoundBank.play(self, "ui_confirm" if _note == "" else "ui_error")
	_build()


# ── 아래: 부대 식사 ──────────────────────────────────────────

func _meals(parent: Node) -> void:
	var active: bool = _prep.rations_active()
	var card := Kit.board(parent, "CardOn" if active else "Card")
	card.name = "Meals"
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	var column := _column(card, 8)
	var head := HBoxContainer.new()
	column.add_child(head)
	Kit.label(head, "부대 식사", "Head")
	var hint := Kit.label(head, "부대를 고르고 요리를 누르세요. %d명마다 한 그릇" % Prep.PEOPLE_PER_BOWL, "Small")
	hint.size_flags_horizontal = SIZE_EXPAND_FILL
	hint.size_flags_vertical = SIZE_SHRINK_CENTER
	if active:
		Kit.label(head, "준비됨", "Good")
	var short := {}
	for row in _prep.ration_preview().rows:
		short[row.group] = int(row.short) > 0
	if short.has(_who) and short.values().has(true):
		_button(head, "Priority", "이 부대부터 먹이기", _prep.prioritize_ration.bind(_who)).tooltip_text = "그릇이 모자랄 때 이 부대에 먼저 줍니다"
	_button(head, "KitchenButton", "주방", _to_kitchen)
	var crests := _flow(column, 6)
	_crest(crests, EVERYONE, "모두", 0, null, "", false)
	for group in _composition:
		var info: Dictionary = _composition[group]
		_crest(crests, group, info.name, info.people, _badge(group), _prep.ration_plan(group), short.get(group, false))
	_dishes = ScrollContainer.new()
	_dishes.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_dishes.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(_dishes)
	var shelf := _flow(_dishes, 6)
	shelf.size_flags_horizontal = SIZE_EXPAND_FILL
	var store := get_node("/root/VillageResources")
	var foods: Array = store.food_ids().filter(func(id): return Meals.is_meal(id) and store.get_food(id) > 0)
	for food in _planned():   # 다 떨어진 요리도 배정돼 있으면 보여서 바꿀 수 있게
		if food not in foods:
			foods.append(food)
	for food in foods:
		_dish(shelf, food, store.get_food(food))
	if foods.is_empty():
		Kit.label(shelf, "만들어 둔 요리가 없습니다. 주방에서 먼저 만드세요.", "Small")


func _flow(parent: Node, gap: float) -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", roundi(gap * k))
	flow.add_theme_constant_override("v_separation", roundi(gap * k))
	parent.add_child(flow)
	return flow


func _tile(parent: Node, id: String, side: Vector2, on: bool, action: Callable) -> Array:
	var b := Button.new()
	b.name = id
	b.theme_type_variation = "Tile"
	b.toggle_mode = true
	b.button_pressed = on
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size = side * k
	b.pressed.connect(action)
	parent.add_child(b)
	var column := _column(b, 1)
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, roundi(6 * k))
	return [b, column]


## 부대 한 칸: 방패 아래에 배정된 요리와 인원.
func _crest(parent: Node, group: String, title: String, people: int, badge: Texture2D, food: String, short: bool) -> void:
	var roomy := _roomy()
	var made := _tile(parent, "Ration_" + group.replace(":", "_") if group != EVERYONE else "AllRations", Vector2(72, 88) if roomy else Vector2(62, 74), _who == group, _aim.bind(group))
	made[0].tooltip_text = title if food == "" else "%s: %s" % [title, Meals.meal_name(food)]
	if badge == null:
		_window.middle(Kit.label(made[1], title, "Head"))
		return
	Kit.picture(made[1], badge, Vector2(0, (48 if roomy else 36) * k))
	var line := HBoxContainer.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", roundi(2 * k))
	line.custom_minimum_size.y = 24 * k
	made[1].add_child(line)
	if food != "":
		Kit.picture(line, Icons.texture_for(food), Vector2.ONE * 24 * k)
	Kit.label(line, "%d명" % people, "Bad" if short else "Small").add_theme_font_size_override("font_size", maxi(12, roundi(12.5 * k)))


## 부대 방패가 큰 칸으로 한 줄에 다 들어가는지. 아니면 칸을 줄이고 창을 키운다.
func _roomy() -> bool:
	return _composition.size() < 8


func _badge(group: String) -> Texture2D:
	if group == Rations.WALL:
		return WALL
	var squads := get_tree().get_first_node_in_group("squad_roster_3d")
	if squads != null:
		for i in squads.squads.size():
			if str(squads.squads[i].id) == group:
				return Ink.art(Badges.crest(i + 1, false))
	for merc in get_node("/root/MercenaryRoster").get_alive():   # 부대 없이 싸우는 용병은 첫 사람의 얼굴로
		if Rations.group_id(merc, squads) == group:
			return Kit.Style.portrait(Kit.look_of(get_tree(), merc.id))
	return WALL


func _dish(parent: Node, food: String, count: int) -> void:
	var made := _tile(parent, "Dish_" + food, Vector2(103, 72), _dish_of(_who) == food, _serve.bind(food))
	made[0].tooltip_text = "%s: %s" % [Meals.meal_name(food), Meals.describe(food)]
	var line := HBoxContainer.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	made[1].add_child(line)
	Kit.picture(line, Icons.texture_for(food), Vector2.ONE * 34 * k)
	Kit.label(line, str(count), "Num")
	var title: Label = _window.middle(Kit.label(made[1], Meals.meal_name(food)))
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_size_override("font_size", maxi(12, roundi(12 * k)))


func _planned() -> Array:
	var foods := []
	for group in _composition:
		var food: String = _prep.ration_plan(group)
		if food != "" and food not in foods:
			foods.append(food)
	return foods


## 이 부대가 먹을 요리. "모두"는 다 같은 요리일 때만.
func _dish_of(group: String) -> String:
	if group != EVERYONE:
		return _prep.ration_plan(group)
	var foods := {}
	for id in _composition:
		foods[_prep.ration_plan(id)] = true
	return foods.keys()[0] if foods.size() == 1 else ""


func _aim(group: String) -> void:
	_who = group
	_build()


## 누른 요리를 고른 부대에 준다. 이미 그 요리면 거둔다.
func _serve(food: String) -> void:
	var give := "" if _dish_of(_who) == food else food
	_note = ""
	if _who == EVERYONE:
		_prep.set_all_ration_plans(give)
	else:
		_prep.set_ration_plan(_who, give)
	_done()


## 오른쪽 쪽지: 고른 부대의 식사와 오늘 밤 셈, 아래에 예약 단추.
func _summary(parent: Node) -> void:
	var column := _column(parent, 10)
	column.custom_minimum_size.x = 264 * k
	var text: VBoxContainer = _window.paper(column)
	text.add_theme_constant_override("separation", roundi(4 * k))
	var foes: int = _prep.foes()
	var active: bool = _prep.rations_active()
	var prepaid: bool = _prep.current_pick() == "meal"
	var food: String = _prep.current_food() if prepaid else _dish_of(_who)
	var planned := _planned()
	Kit.label(text, "모든 부대" if _who == EVERYONE or prepaid else str(_composition[_who].name), "Head")
	if food != "":
		Kit.label(text, Meals.meal_name(food))
		Kit.label(text, Meals.describe(food).replace(" · ", "\n"), "Small", true)
	else:
		Kit.label(text, "부대마다 다른 요리를 먹습니다" if _who == EVERYONE and not planned.is_empty() else "아직 고른 요리가 없습니다", "Small", true)
	var needed := 0
	var lacking := 0
	for row in _prep.ration_preview().rows:
		needed += int(row.needed)
		lacking += int(row.short)
	if lacking > 0:
		_window.fact(text, "모자란 그릇", str(lacking), "BAD")
	elif needed > 0:
		_window.fact(text, "낼 그릇", str(needed))
	var eaters := get_node("/root/PopulationConsumption")
	var need: int = eaters.get_population_count() * 2
	var stock: int = eaters.available_nutrition()
	_window.fact(text, "내일 아침 식량", "%d / %d" % [stock, need], "BAD" if stock < need else "")
	var warning := _warning(foes)
	var note := Kit.label(text, warning if warning != "" else "해 지기 전에 취소하면 모두 돌려받습니다", "Bad" if warning != "" else "Small", true)
	note.name = "Note"
	note.visible = warning != "" or food == ""
	var pick: String = _prep.current_pick()
	var words := "식사 예약 취소" if active else "요리를 고르세요" if planned.is_empty() else "식사 예약"
	if prepaid:
		words = "이전 식사 취소"
	elif not active and not planned.is_empty() and pick != "" and not _prep.separate_rations():
		words = "%s 대신 식사" % Prep.PICKS[pick]
	var go: Button = _window.primary(column, words, _cancel.bind("pick") if prepaid else _toggle_meals)
	go.name = "CancelPrepaidMeal" if prepaid else "MealToggle"
	go.custom_minimum_size.y = 50 * k
	if active or prepaid:   # 붉은 단추는 넣을 때만
		go.theme_type_variation = ""
	go.disabled = not prepaid and not active and (foes <= 0 or planned.is_empty())


func _warning(foes: int) -> String:
	if _note != "":
		return _note
	var shortages: Array[String] = []
	for pid in PotionData.combat_ids():
		var free := MercenaryPotionService.village_balance(get_tree(), pid)
		if free < 0:
			shortages.append("%s %d병" % [PotionData.get_definition(pid).display_name, -free])
	if not shortages.is_empty():
		return "장착한 포션 부족: " + ", ".join(shortages)
	return "오늘 밤은 습격이 없습니다" if foes == 0 else ""


func _toggle_meals() -> void:
	_note = "" if _prep.request_rations(not _prep.rations_active()) else "지금은 배급을 예약할 수 없습니다"
	_done()


func _to_kitchen() -> void:
	close()
	ShopInteriorUI.open_in(get_tree(), "svc_kitchen")


func _button(parent: Node, id: String, text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.name = id
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if primary:
		b.theme_type_variation = "Primary"
		b.add_theme_font_size_override("font_size", maxi(12, roundi(15 * k)))
	b.pressed.connect(action)
	parent.add_child(b)
	return b
