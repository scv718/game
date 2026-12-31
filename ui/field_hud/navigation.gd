extends Control

const P := preload("res://ui/field_hud/ink.gd")
const Hit := preload("res://ui/field_hud/hud_button.gd")
const DOCK := [
	["squad", "병력", "부대 편성 · 작전판 · 퇴각 지점", ""],
	["expedition", "원정", "원정 준비 · P", "dungeon_prep"],
	["map", "지도", "대륙 지도 · M", "world_map"],
	["ledger", "기록", "전사자 기록 · L", "death_ledger"],
	["menu", "메뉴", "설정 · Esc", "ui_cancel"],
]
var hud
var bar: Array[Hit] = []
var build: Hit
var post: Hit
var start: Hit


func _init(owner_hud) -> void:
	name = "Navigation"
	hud = owner_hud
	mouse_filter = MOUSE_FILTER_IGNORE
	for i in DOCK.size():
		var item: Array = DOCK[i]
		var b := _button(item[0], item[1], item[2], _open.bind(i))
		bar.append(b)
	build = _button("build", "건설", "건설 목록 · B", hud.toggle_build, true)
	post = _button("ops", "배치", "수비 병력 배치 · Tab", hud.toggle_elites, true)
	start = Hit.new(self, "StartNight", Vector2.ZERO, Vector2(142, 68), _paint_start, _start_night)
	P.cast_shadow(start, "button_red")


func _button(id: String, title: String, info: String, action: Callable, large := false) -> Hit:
	var side := 76 if large else 58
	var b := Hit.new(self, "Open_" + id, Vector2.ZERO, Vector2(side, side + (12 if large else 17)), _paint, action)
	b.data = {"id": id, "icon": hud._icon("dock_" + id), "title": title, "large": large}
	b.describe(title, info)
	P.cast_shadow(b, "disc_25" if large else "disc_19")
	return b


func _open(i: int) -> void:
	if i > 0:
		hud._send_action(DOCK[i][3])
		return
	var menu: Control = hud.menus[0]
	var was_open := menu.visible
	hud._close_menu()
	if not was_open:
		hud.open_menu = menu
		hud.menu_anchor = bar[0]
		menu.show()
	hud._layout()


func _start_night() -> void:
	if is_visible_in_tree() and not start.disabled:
		hud._day_view._request(false)


func layout(span: Vector2, battle: bool) -> void:
	for i in bar.size():
		var offset := 310.0 - 60.0 * i if battle and span.x < 1180.0 else 341.0 - 64.5 * i
		bar[i].position = Vector2(span.x - offset, span.y - 77).round()
	build.set_on(hud.build_open or hud._building())
	post.set_on(hud.elites_visible())
	bar[0].set_on(is_instance_valid(hud.open_menu))
	build.visible = not battle
	post.visible = not battle
	start.visible = not battle and hud._day_view.start.visible
	build.position = (span - Vector2(320, 173)).round()
	post.position = (span - Vector2(236, 173)).round()
	start.position = (span - Vector2(160, 156)).round()
	if start.visible:
		var ref: Button = hud._day_view.start
		start.disabled = ref.disabled
		start.mouse_default_cursor_shape = ref.mouse_default_cursor_shape
		start.data.title = ref.text
		start.describe(ref.text, ref.tooltip_text)
		start.queue_redraw()
	var ghosts := DeathLedger.get_pending_records().size()
	bar[3].help = DOCK[3][2] + (" · 망령 %d" % ghosts if ghosts > 0 else "")


func _paint(b: Hit) -> void:
	var large: bool = b.data.large
	var face := "disc_25" if large else "disc_19"
	var center := Vector2.ONE * (38 if large else 29)
	P.stamp(b, face + ("_on" if b.active else "") + b.suffix())
	P.image(b, b.data.icon, center + (Vector2(0, 2) if b.button_pressed else Vector2.ZERO), 45 if large else 30)
	P.label(b, Vector2(center.x, 79 if large else 64), b.data.title, 14, P.CREAM, 0, 0, 2)


func _paint_start(b: Hit) -> void:
	P.stamp(b, "button_red" + b.suffix())
	P.label(b, Vector2(71, 36 if b.button_pressed else 34), b.data.get("title", "밤 시작"), 20, P.DIM if b.disabled else P.CREAM, 800, 0, 1)
