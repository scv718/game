extends "res://scripts/shop_frame.gd"

## 건설판(2026-12-31 시안). 화면 아래 가운데에 걸고, 왼쪽 양피지에 가리킨 건물을 크게 보인다.
## 비용과 배치 판정은 HUD와 건설 도구가 담당한다.
const PANEL := Vector2(898, 288)
const TITLES := ["마을과 생산", "방어 시설"]
const HINTS := {
	"farm": "밀과 채소를 기릅니다. 일꾼을 보내야 일이 돌아갑니다.",
	"lumberyard": "목재를 베어 옵니다. 일꾼을 보내야 일이 돌아갑니다.",
	"quarry": "광맥 위에 짓습니다. 광부 둘이 돌을 캡니다.",
	"house": "일꾼 자리가 둘 늘어납니다.",
	"road_dirt": "시작할 곳과 끝날 곳을 눌러 깝니다.",
	"road_stone": "시작할 곳과 끝날 곳을 눌러 깝니다. 돌 하나로 네 칸을 깝니다.",
	"town_wall": "적을 막는 울타리입니다. 체력 200.",
	"stone_wall": "단단한 성벽입니다. 체력 400. 바리스타와 수정구를 올릴 수 있습니다.",
	"wall": "한 칸씩 이어서 놓는 성벽입니다.",
	"gate": "성벽 사이에 놓는 문입니다.",
	"watchtower": "일반병, 궁수, 마법사 가운데 한 명을 위에 세울 수 있습니다.",
	"torch": "밤에 둘레 열 칸을 밝힙니다. 어둠 속의 적에게는 궁수 사거리가 60%로 줄어듭니다.",
	"ballista": "돌 성벽 위에 올립니다. 밤이면 큰 화살로 적을 꿰뚫습니다.",
	"mage_tower": "마법사 한 명을 올리면 밤에 넓은 곳을 때립니다.",
	"gravity_orb": "돌 성벽 위에 올리고 마법사가 맡습니다. 북문 밖 하늘을 나는 적을 누릅니다.",
	"rupture_orb": "돌 성벽 위에 올리고 마법사가 맡습니다. 비전 가루 둘로 그날 밤 지휘관이나 지원병을 두 번 때립니다.",
}

var _hud: Control
var _key := ""
var _pages: Array[Control] = []
var _paper: VBoxContainer
var _page := 0


func _init(hud: Control, unit: float) -> void:
	_hud = hud
	k = unit
	name = "BuildTray"
	theme = Kit.theme(Kit.ROOM, k)
	hide()


func _ready() -> void:
	setup(_hud.toggle_build)
	close_button.name = "CloseCatalog"
	close_button.tooltip_text = "건설 닫기 (B / Esc)"
	_wallet.hide()
	for i in 2:
		add_tab(TITLES[i], _turn.bind(i))


func refresh() -> void:
	var groups := [[], []]
	var states := []
	for entry in get_tree().get_first_node_in_group("building_placement").get_building_catalog():
		var asset: String = entry.asset_name
		if asset != "move":
			groups[int(entry.category == "Defense")].append(asset)
			states.append([asset, _hud.build_reason(asset)])
	if _key == str(states):
		return
	_key = str(states)
	_hud.management_buttons.assign([_hud.build_button])
	Kit.clear(body)
	_pages.clear()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(12 * k))
	body.add_child(row)
	_paper = paper(row)
	(_paper.get_parent().get_parent() as Control).custom_minimum_size.x = 262 * k
	for i in 2:
		var page := HBoxContainer.new()
		page.size_flags_horizontal = SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", roundi(10 * k))
		row.add_child(page)
		_pages.append(page)
		var grid := GridContainer.new()
		grid.columns = maxi(3, ceili(groups[i].size() / 2.0))
		grid.size_flags_horizontal = SIZE_EXPAND_FILL
		for way in ["h_separation", "v_separation"]:
			grid.add_theme_constant_override(way, roundi(8 * k))
		page.add_child(grid)
		for asset in groups[i]:
			_entry(asset, grid)
		if i == 0:
			_mover(page)
	_turn(_page)


func _turn(page: int) -> void:
	_page = page
	choose_tab(tabs.get_child(page))
	for i in _pages.size():
		_pages[i].visible = i == page
	_show(_pages[page].get_child(0).get_child(0).get_meta("asset"))


func _picture(asset: String) -> Texture2D:
	return load("res://ui/build/%s.png" % asset)


func _entry(asset: String, grid: GridContainer) -> void:
	var b := card(grid, _picture(asset), _hud._title_of(asset))
	b.name = "Build_" + asset
	b.toggle_mode = false
	b.size_flags_vertical = SIZE_EXPAND_FILL
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.set_meta("asset", asset)
	b.pressed.connect(_hud._pick_build.bind(asset))
	b.mouse_entered.connect(_show.bind(asset))
	var art: TextureRect = b.get_meta("art")
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.clip_contents = true
	var reason: String = _hud.build_reason(asset)
	var cost: Dictionary = _hud._cost_of(asset)
	b.set_meta("label", "%s  ·  %s\n%s" % [_hud._title_of(asset), TownBuilder3D.cost_text(cost), reason if reason != "" else HINTS.get(asset, "")])
	if reason != "" and not reason.ends_with("부족"):
		note(b, reason.trim_prefix("건축 ") if reason.begins_with(EngineerWorks3D.NAME) else "자리가 없음", false)
	elif cost.is_empty():
		note(b, "공짜")
	else:
		var line: HBoxContainer = b.get_meta("line")
		line.add_theme_constant_override("separation", roundi(6 * k))
		_prices(line, cost, 13, Kit.ROOM.BAD)
	_hud.management_buttons.append(b)


func _prices(parent: Control, cost: Dictionary, points: float, short: Color) -> void:
	for id in cost:
		var number := Kit.price(parent, id, int(cost[id]), k, points)
		if VillageResources.get_amount(id) < int(cost[id]):
			number.add_theme_color_override("font_color", short)


func _mover(page: Control) -> void:
	var b := card(page, _hud._icon("dock_move"), "옮기기")
	b.name = "Dock_move"
	b.toggle_mode = false
	b.size_flags_horizontal = SIZE_FILL
	b.custom_minimum_size.x = 96 * k
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.set_meta("label", "지은 건물의 자리를 바꿉니다 (G)")
	b.pressed.connect(_hud.begin_move)
	b.mouse_entered.connect(_show.bind("move"))
	(b.get_meta("art") as Control).custom_minimum_size.y = 60 * k
	note(b, "단축키 G")
	_hud.management_buttons.append(b)


## 가리킨 건물을 양피지에 크게.
func _show(asset: String) -> void:
	Kit.clear(_paper)
	if asset == "move":
		Kit.label(_paper, "옮기기", "Title")
		rule(_paper)
		Kit.label(_paper, "지은 건물을 누른 뒤 새 자리를 누르세요. 드는 것은 없습니다.", "", true)
		return
	var frame := Kit.board(_paper, "Socket")
	var art := Kit.picture(frame, _picture(asset), Vector2(0, 84) * k)
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.clip_contents = true
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", roundi(10 * k))
	_paper.add_child(head)
	Kit.label(head, _hud._title_of(asset), "Title").size_flags_horizontal = SIZE_EXPAND_FILL
	_prices(head, _hud._cost_of(asset), 17, Kit.PAGE.BAD)
	rule(_paper)
	var reason: String = _hud.build_reason(asset)
	if reason != "":
		Kit.label(_paper, reason, "Bad", true)
	Kit.label(_paper, HINTS.get(asset, "지을 자리를 누르세요."), "Small" if reason != "" else "", true)


## 왼쪽 초상과 오른쪽 메뉴 사이, 화면 아래에 맞춘다.
func fit(view: Vector2, left: float, right: float) -> void:
	size = Vector2(minf(PANEL.x * k, right - left), PANEL.y * k).round()
	position = Vector2(clampf(view.x * 0.515 - size.x * 0.5, left, right - size.x), view.y - size.y - 14 * k).round()
