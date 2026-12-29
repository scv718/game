extends PanelContainer

## 기존 건설 카탈로그를 두 열로 편집한다. 비용과 배치 판정은 HUD와 건설 도구가 담당한다.
const Style := preload("res://scripts/board_style.gd")
const Icons := preload("res://scripts/item_icons.gd")
const INK := Color("2d211a")
const EDGE := Color("96734a")
const RULE := Color("674d34")

var _hud: Control
var _k: float
var _column: VBoxContainer
var _items: Array[Button] = []
var _hint: Label
var _key := ""
var _row_count := 0
var _fitted_height := -1


func _init(hud: Control, unit: float) -> void:
	_hud = hud
	_k = unit
	name = "BuildTray"
	var box := Style.flat(INK, 10 * _k, EDGE, 2)
	box.shadow_size = roundi(8 * _k)
	box.shadow_color = Color(0, 0, 0, 0.35)
	add_theme_stylebox_override("panel", box)
	_column = VBoxContainer.new()
	_column.add_theme_constant_override("separation", roundi(3 * _k))
	add_child(_column)
	hide()


func refresh() -> void:
	var placement := get_tree().get_first_node_in_group("building_placement")
	var catalog: Array = placement.get_building_catalog()
	var groups := [[], []]
	var states := []
	for entry in catalog:
		var asset: String = entry.asset_name
		if asset == "move":
			continue
		groups[int(entry.category == "Defense")].append(asset)
		states.append([asset, _hud.build_reason(asset)])
	var compact := get_viewport_rect().size.y < 600
	var key := str([states, compact])
	if _key == key:
		return
	_key = key
	_items.clear()
	_row_count = 0
	_fitted_height = -1
	_hud.management_buttons.assign([_hud.build_button])
	for old in _column.get_children():
		_column.remove_child(old)
		old.queue_free()
	groups[0].append("move")
	for i in groups.size():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", roundi(10 * _k))
		_column.add_child(row)
		var title: Label = _hud._say("마을과 생산" if i == 0 else "방어 시설", row, 17, Style.TORCH, true)
		title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var rule := ColorRect.new()
		rule.color = RULE
		rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rule.custom_minimum_size.y = 1
		row.add_child(rule)
		if i == 0:
			var close: Button = _hud._button("닫기", row, _hud.toggle_build)
			close.name = "CloseCatalog"
			close.custom_minimum_size.x = 46 * _k
			close.tooltip_text = "건설 닫기 (B / Esc)"
			_hud._dress(close, StyleBoxEmpty.new(), 14, false, Color("d4bc99"))
		var grid := GridContainer.new()
		grid.columns = 3 if compact and i == 1 else 2
		grid.add_theme_constant_override("h_separation", roundi(5 * _k))
		grid.add_theme_constant_override("v_separation", roundi(2 * _k))
		_column.add_child(grid)
		_row_count += ceili(float(groups[i].size()) / grid.columns)
		for asset in groups[i]:
			_entry(asset, grid)
	_hint = _hud._say("", _column, 14, Style.BONE)
	_hint.clip_text = true
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_stylebox_override("normal", Style.flat(Color("211711"), 5 * _k))
	_describe()


func _entry(asset: String, grid: GridContainer) -> void:
	var move := asset == "move"
	var title: String = "건물 이동" if move else _hud._title_of(asset)
	var cost: Dictionary = {} if move else _hud._cost_of(asset)
	var reason: String = "" if move else _hud.build_reason(asset)
	var picture: Texture2D = _hud._icon("dock_move") if move else (Icons.texture_for("arcane_dust") if asset in ["gravity_orb", "rupture_orb"] else load("res://ui/build/%s.png" % asset))
	var action: Callable = _hud.begin_move if move else _hud._pick_build.bind(asset)
	var b: Button = _hud._button("", grid, action)
	b.name = "Dock_move" if move else "Build_" + asset
	var price := "G" if move else ("석재 1로 4칸" if asset == "road_stone" else TownBuilder3D.cost_text(cost))
	var desc: String = "옮길 건물을 선택하세요." if move else BuildingPlacement3D.CATALOG_HINTS.get(asset, "지을 자리를 선택하세요.")
	b.tooltip_text = "%s  ·  %s\n%s" % [title, price, reason if reason != "" else desc]
	b.set_meta("label", b.tooltip_text)
	b.set_meta("asset", asset)
	b.custom_minimum_size = Vector2(roundi(216 * _k), 0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_hud._dress(b, Style.flat(Color("3a2b21"), 0), 15)
	b.add_theme_stylebox_override("hover", Style.flat(Color("5b422b"), 0, Color("bd935c"), 1))
	b.add_theme_stylebox_override("pressed", Style.flat(Color("241910"), 0, Style.TORCH, 1))
	b.mouse_entered.connect(_describe.bind(reason if reason != "" else desc, reason != ""))
	b.mouse_exited.connect(_describe)
	b.draw.connect(_draw_entry.bind(b, picture, title, cost, reason))
	_hud.management_buttons.append(b)
	_items.append(b)


func _describe(text := "", blocked := false) -> void:
	_hint.text = text if text != "" else "건물을 고른 뒤 마을에 놓으세요."
	_hint.add_theme_color_override("font_color", Style.BAD if blocked else Color("dfcbab"))


func fit(height: float) -> void:
	var available := floori(height)
	if _fitted_height == available or _items.is_empty():
		return
	_fitted_height = available
	for b in _items:
		b.custom_minimum_size.y = 0
	_hint.show()
	var room := available - get_combined_minimum_size().y
	if room / _row_count < 49 * _k:
		_hint.hide()
		room = available - get_combined_minimum_size().y
	var row_h := clampi(floori(room / _row_count), 34, roundi(70 * _k))
	for b in _items:
		b.custom_minimum_size.y = row_h
	reset_size()


func _draw_entry(b: Button, picture: Texture2D, title: String, cost: Dictionary, reason: String) -> void:
	var asset: String = b.get_meta("asset")
	var move := asset == "move"
	var locked := reason != "" and not reason.ends_with("부족")
	var h := b.size.y
	var margin := roundf(5 * _k)
	var art_w := roundf(minf(72 * _k, (h - margin * 2) * 1.62))
	var art_h := roundf(art_w / 1.62)
	var frame := Rect2(margin, floorf((h - art_h) / 2), art_w, art_h)
	if move or asset in ["gravity_orb", "rupture_orb"]:
		var icon := minf(art_h, 32 * _k)
		b.draw_texture_rect(picture, Rect2(frame.get_center() - Vector2.ONE * icon / 2, Vector2.ONE * icon), false)
	else:
		b.draw_rect(frame.grow(1), RULE)
		b.draw_texture_rect(picture, frame, false, Color("998e82") if locked else Color.WHITE)
	var x := roundf(frame.end.x + 10 * _k)
	var line := floorf(h * 0.5 - 2 * _k)
	var width := b.size.x - x - margin
	var size: int = _hud.fs(16)
	var ink := Style.TORCH if b.is_hovered() else (Color("d1c1ac") if locked else Style.BONE)
	b.draw_string(Style.head(), Vector2(x, line), title, HORIZONTAL_ALIGNMENT_LEFT, width, size, ink)
	line += roundf(minf(h * 0.46, 22 * _k))
	size = _hud.fs(14)
	if move or locked or cost.is_empty():
		var sub := "단축키  G" if move else "무료"
		if locked:
			sub = reason.trim_prefix("건축 ") if reason.begins_with(EngineerWorks3D.NAME) else "설치 조건 필요"
		b.draw_string(Style.BODY, Vector2(x, line), sub, HORIZONTAL_ALIGNMENT_LEFT, width, size, Style.BAD if locked else Color("d9c5a5"))
		return
	for id in cost:
		var icon := roundf(18 * _k)
		b.draw_texture_rect(Icons.texture_for(id), Rect2(x, line - roundf(14 * _k), icon, icon), false)
		x += icon + 3 * _k
		var text := str(cost[id]) + (" / 4칸" if asset == "road_stone" else "")
		var color := Style.BONE if VillageResources.get_amount(id) >= int(cost[id]) else Style.BAD
		b.draw_string(Style.BODY, Vector2(x, line), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
		x += Style.BODY.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 10 * _k
