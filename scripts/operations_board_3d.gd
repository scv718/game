extends Control
class_name OperationsBoard3D

## 실제 월드를 별도 정사영 카메라로 담고 배치 명령만 위에 표시한다.
const Sites := preload("res://scripts/medieval_quarry_site_3d.gd")
const Panorama := preload("res://scripts/staffing_panorama_3d.gd")
const GROUP := "operations_board_3d"
const NIGHT_SLOW := 0.3
const MARGIN := 46.0
const ZONE_PICK := 30.0
const RESERVE_PICK := 22.0
## 지도가 서쪽 전선(목책·군사 구역)까지 보이도록 서쪽 끝을 이만큼 넓힌다.
const WEST_EDGE := -275.0
const TOWER_PICK := 18.0
const TOKEN_R := 11.0
const LIVE_REFRESH := 0.5
const MAP_PITCH := deg_to_rad(82.0)
const INK := Color("#242722")
const RED_INK := Color(0.66, 0.12, 0.08)
const GOLD := Color(0.93, 0.76, 0.36)
const ALLY := Color(0.20, 0.38, 0.72)
const ENEMY := Color(0.72, 0.13, 0.10)
const ZONE_NAMES := {MercenaryData.DefenseZone.NORTH: "북문", MercenaryData.DefenseZone.EAST: "동문",
	MercenaryData.DefenseZone.SOUTH: "남문", MercenaryData.DefenseZone.WEST: "서문"}
const DIR_ZONE := {"north": MercenaryData.DefenseZone.NORTH, "east": MercenaryData.DefenseZone.EAST,
	"south": MercenaryData.DefenseZone.SOUTH, "west": MercenaryData.DefenseZone.WEST}

var _panorama: Panorama
var _lanes: VBoxContainer
var _tab_buttons := {}
## "production"(일꾼·생산 시설) / "defense"(병력·방어선)
var _tab := "production"
var _switch: Button
var _hire: Button
var _site_status: Label
var _focused_site := ""
var _in_field := false
var _terrain: SubViewport
var _camera: Camera3D

var selected := {}  # {"kind": "squad"/"merc", "id": String}
var message := ""
var _view := Rect2()
var _map: Control
var _post_buttons: HBoxContainer
var _cards: VBoxContainer
var _info: Label
var _title: Label
var _saved_scale := -1.0
var _slowed := false
var _live_age := 0.0
var _terrain_state := {}


static func find(tree: SceneTree) -> OperationsBoard3D:
	return tree.get_first_node_in_group(GROUP) as OperationsBoard3D


func _ready() -> void:
	add_to_group(GROUP)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = Color("#192321")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var page := VBoxContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.offset_left = 16
	page.offset_top = 12
	page.offset_right = -16
	page.offset_bottom = -12
	page.add_theme_constant_override("separation", 8)
	add_child(page)
	var bar := HBoxContainer.new()
	page.add_child(bar)
	var heading := Label.new()
	heading.text = "마을 인력 배치"
	heading.add_theme_font_size_override("font_size", 24)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(heading)
	# 2026-11-19 목적별 두 탭: 생산(일꾼) · 방어(병력). 방어 탭은 방어선 칸이 기본, 지도는 버튼으로.
	for tab in [["production", "생산"], ["defense", "방어"]]:
		var tb := Button.new()
		tb.name = "OpsTab_" + tab[0]
		tb.text = tab[1]
		tb.toggle_mode = true
		tb.focus_mode = Control.FOCUS_NONE
		tb.custom_minimum_size.x = 72
		tb.pressed.connect(show_tab.bind(tab[0]))
		bar.add_child(tb)
		_tab_buttons[tab[0]] = tb
	_switch = Button.new()
	_switch.name = "OpsMapToggle"
	_switch.focus_mode = Control.FOCUS_NONE
	_switch.pressed.connect(func(): show_field(not _in_field))
	bar.add_child(_switch)
	_title = Label.new()
	_title.add_theme_color_override("font_color", GOLD)
	bar.add_child(_title)
	var close := Button.new()
	close.name = "OpsClose"
	close.text = "닫기  [O]"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(close_board)
	bar.add_child(close)
	var root := HBoxContainer.new()
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 12)
	page.add_child(root)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(right)
	var frame := PanelContainer.new()
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override("panel", _note_box(Color("#293530"), Color("#736a50"), 4))
	right.add_child(frame)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 225
	root.add_child(left)
	var roster_label := Label.new()
	roster_label.text = "배치 명단"
	roster_label.add_theme_font_size_override("font_size", 19)
	left.add_child(roster_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_cards = VBoxContainer.new()
	_cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_cards)
	_map = Control.new()
	_map.name = "OpsMap"
	_map.mouse_filter = Control.MOUSE_FILTER_STOP
	_map.clip_contents = true
	_map.draw.connect(_draw_map)
	_map.gui_input.connect(_map_input)
	_map.set_drag_forwarding(Callable(), _can_drop, _drop)
	frame.add_child(_map)
	_panorama = Panorama.new()
	_panorama.destination.connect(_panorama_action)
	_panorama.picked.connect(select)
	frame.add_child(_panorama)
	_lanes = VBoxContainer.new()
	_lanes.name = "OpsLanes"
	_lanes.add_theme_constant_override("separation", 14)
	_lanes.alignment = BoxContainer.ALIGNMENT_CENTER
	frame.add_child(_lanes)
	var actions := HBoxContainer.new()
	right.add_child(actions)
	_site_status = Label.new()
	_site_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(_site_status)
	_hire = Button.new()
	_hire.focus_mode = Control.FOCUS_NONE
	_hire.pressed.connect(_hire_worker)
	actions.add_child(_hire)
	get_node("/root/WorkerRoster").workers_changed.connect(_on_workers_changed, CONNECT_DEFERRED)
	var posts := HBoxContainer.new()
	right.add_child(posts)
	for post in DefensePosts3D.POSTS:
		if not DefensePosts3D.is_main(post):
			continue
		var button := Button.new()
		button.text = DefensePosts3D.name_of(post)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func(): assign(selected, {"type": "post", "post": post}))
		posts.add_child(button)
	_post_buttons = posts
	_info = Label.new()
	_info.name = "OpsInfo"
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_font_size_override("font_size", 14)
	_info.add_theme_color_override("font_color", Color("#e6dabe"))
	page.add_child(_info)
	_view = _town_view()
	_terrain = SubViewport.new()
	_terrain.world_3d = get_viewport().find_world_3d()
	_terrain.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_terrain)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.rotation.x = -MAP_PITCH
	_camera.far = 900
	_camera.set_cull_mask_value(20, false)
	_terrain.add_child(_camera)
	_camera.current = true
	_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_map.resized.connect(_capture_terrain)


func _capture_terrain() -> void:
	if not visible or not _in_field or _map.size.x < 2 or _map.size.y < 2:
		return
	_terrain.size = Vector2i((_map.size * 0.5).round()).max(Vector2i(2, 2))
	_camera.size = _map.size.y / _scale()
	var center := _view.get_center()
	_camera.position = Vector3(center.x, 0, center.y) + _camera.basis.z * 400.0
	_terrain.render_target_update_mode = SubViewport.UPDATE_ONCE


func _town_view() -> Rect2:
	var pts: Array = []
	for ring in FortressLayout3D.RINGS:
		if ring["name"] == "town_wall":
			for e in FortressLayout3D.ring_edges(ring):
				pts.append(e[0])
				pts.append(e[1])
	if pts.is_empty():
		return Rect2(-160, -150, 320, 300)
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	r = r.grow(MARGIN)
	return r.expand(Vector2(WEST_EDGE, r.get_center().y))


static func _note_box(fill: Color, edge: Color, margin: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = edge
	b.set_border_width_all(2)
	b.set_content_margin_all(margin)
	b.shadow_color = Color(0, 0, 0, 0.35)
	b.shadow_size = 4
	b.shadow_offset = Vector2(2, 3)
	return b


# ── 열고 닫기 ────────────────────────────────────────────────

func toggle() -> void:
	if visible:
		close_board()
	else:
		open_board()


func open_board() -> void:
	visible = true
	_focused_site = ""
	_live_age = 0.0
	_tab = "production"
	show_field(false)
	selected = {}
	message = ""
	if _night():
		Engine.time_scale = NIGHT_SLOW
		_slowed = true
	else:
		_saved_scale = _time().get_time_scale()
		_time().set_time_scale(0.0)
	refresh()


func close_board() -> void:
	if not visible:
		return
	visible = false
	_terrain.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _slowed:
		Engine.time_scale = 1.0
		_slowed = false
	if _saved_scale >= 0.0:
		_time().set_time_scale(_saved_scale)
		_saved_scale = -1.0


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_O, KEY_ESCAPE]:
		close_board()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if visible and _in_field:
		_live_age += delta / Engine.time_scale
		if _live_age >= LIVE_REFRESH:
			_live_age = 0.0
			var state := _read_terrain_state()
			if state != _terrain_state:
				_terrain_state = state
				_capture_terrain()
		_map.queue_redraw()


func _read_terrain_state() -> Dictionary:
	var state := {}
	for group in [&"town_wall_segments_3d", &"town_buildings_3d", &"core_buildings_3d", &"watch_towers_3d", &"gates_3d", &"resource_nodes_3d", &"crops_3d", &"farms_3d"]:
		for node: Node3D in get_tree().get_nodes_in_group(group):
			var details := 0
			if node is CropNode3D:
				details = hash([node.stage, node.raw_resource_id])
			state[node.get_instance_id()] = [node.global_transform, node.is_visible_in_tree(), SiegeTarget3D.is_destroyed(node), details]
	return state


## 탭 전환. 방어 탭은 방어선 칸으로 연다(지도는 '지도 보기').
func show_tab(tab: String) -> void:
	if tab == "defense":
		_tab = "defense"
		show_field(false)
	else:
		_tab = "production"
		show_field(false)


## 실제 지도(방어 탭 안). enable=true면 방어 탭의 지도, false면 지금 탭의 기본 화면(생산 그림 / 방어선 칸).
func show_field(enable: bool) -> void:
	if enable:
		_tab = "defense"
	_in_field = enable
	var defense := _tab == "defense"
	_map.visible = enable
	_post_buttons.visible = enable
	_panorama.visible = not defense
	_lanes.visible = defense and not enable
	_site_status.get_parent().visible = not defense
	_switch.visible = defense
	_switch.text = "방어선 보기" if enable else "지도 보기"
	for key in _tab_buttons:
		_tab_buttons[key].set_pressed_no_signal(key == _tab)
	selected = {}
	message = ""
	if enable:
		_terrain_state = _read_terrain_state()
		_capture_terrain.call_deferred()
	else:
		_terrain.render_target_update_mode = SubViewport.UPDATE_DISABLED
	refresh()


func _on_workers_changed() -> void:
	if visible and not _in_field:
		refresh()


func _panorama_action(place: String, data: Dictionary) -> void:
	if place in ["quarry", "lumber"]:
		_focused_site = place
	if data.is_empty():
		if place == "west_gate":
			show_tab("defense")
			return
		if place == "square":
			_focused_site = ""
		message = ""
		refresh()
		return
	if data.get("kind") != "worker":
		if place in ["square", "west_gate"]:
			assign(data, {"type": "post", "post": place})
		else:
			message = "생산시설에는 일꾼을 배치하세요."
			refresh()
		return
	var roster := get_node("/root/WorkerRoster")
	var worker: WorkerData = roster.get_worker(str(data.id))
	var ok := false
	if _night():
		message = "일꾼 배치는 낮에 가능합니다."
	elif worker == null:
		message = "명단에서 일꾼을 다시 선택하세요."
	elif place == "square":
		ok = roster.unassign(worker)
		message = "%s · 광장 대기" % worker.display_name if ok else "이미 대기 중입니다."
	elif place in ["quarry", "lumber"]:
		var site := Sites.find_site(get_tree(), place)
		if site == null:
			message = "시설을 찾을 수 없습니다."
		elif worker.get_workplace() == site:
			message = "이미 이곳에 배치되어 있습니다."
		elif not site.has_available_slot():
			message = "빈 작업 자리가 없습니다."
		else:
			ok = roster.move_to_site(worker, site)
			message = "%s · %s 배치" % [worker.display_name, Sites.info_of(site).title] if ok else "이전 작업을 마친 후 다시 배치하세요."
	else:
		message = "일꾼은 생산시설이나 광장에 배치할 수 있습니다."
	if ok:
		selected = {}
	refresh()


func _hire_worker() -> void:
	var site := Sites.find_site(get_tree(), _focused_site)
	if site != null:
		var reason := Sites.hire_block_reason(site)
		message = "일꾼을 고용했습니다." if Sites.hire(site) else reason
		refresh()


func refresh() -> void:
	for c in _cards.get_children():
		_cards.remove_child(c)
		c.queue_free()
	var t := _time()
	if t != null:
		_title.text = "%d일차  ·  %s   " % [t.get_day_number(), "밤" if _night() else "낮"]
	var squads := _squads()
	if _tab == "production":
		# 생산 탭은 일꾼만: 병력은 그림에 그리지 않는다(병력 배치는 방어 탭 한 곳에서).
		_panorama.sync(selected, _night(), null)
		var site := Sites.find_site(get_tree(), _focused_site)
		_hire.visible = site != null
		if site != null:
			var reason := Sites.hire_block_reason(site)
			_hire.text = "%s 고용 · %d골드" % [Sites.info_of(site).worker, Sites.HIRE_COST.gold]
			_hire.disabled = reason != ""
			_site_status.text = "%s   %d / %d명   %s" % [Sites.info_of(site).title, site.get_filled_slots(), site.get_slot_capacity(), reason]
		else:
			_site_status.text = "광장 · 대기 %d명" % get_node("/root/WorkerRoster").get_unassigned().size()
		_section("일꾼")
		for worker in get_node("/root/WorkerRoster").get_workers():
			var wp: Object = worker.get_workplace()
			if wp != null and not wp.has_meta("work_site"):
				continue
			var look := "miner" if worker.job == WorkerData.Job.MINER else "lumberjack"
			_card(worker.display_name, "광장 대기" if wp == null else str(Sites.info_of(wp).title),
				{"kind": "worker", "id": worker.id}, "OpsWorker_" + worker.id, look, Color("#8e9c65"))
		_update_info()
		return
	_build_lanes()
	_section("부대")
	if squads != null:
		for s in squads.squads:
			var leader: MercenaryData = squads._elite_data(s.elite_id)
			var line2 := ("부대장 " + leader.display_name) if leader != null else "부대장 없음"
			var look: String = MercSprite3D.look_for(leader.id) if leader != null else SquadRoster3D.soldier_look(false)
			_card("%s  ·  %d명" % [s.name, int(s.soldiers)], "%s\n▸ %s" % [line2, _post_text(DefensePosts3D.post_of_squad(s))],
				{"kind": "squad", "id": s.id}, "OpsSquad_" + str(s.id), look, ALLY)
	_section("정예 용병")
	var towers := WatchTower3D.garrisoned_ids(get_tree())
	if squads != null:
		for m in squads.elite_list():
			var where: String = towers[m.id].title() if towers.has(m.id) else _post_text(DefensePosts3D.post_of_merc(m))
			var grade := str(m.get_meta("grade", "common"))
			_card(m.display_name, "%s %s\n▸ %s" % [MercCandidates.GRADE_NAMES.get(grade, ""), m.get_class_name_ko(), where],
				{"kind": "merc", "id": m.id}, "OpsMerc_" + m.id, MercSprite3D.look_for(m.id), Color(str(MercCandidates.GRADE_COLORS.get(grade, "c9c2b0"))))
	_update_info()


## 방어선 칸: 서쪽 전선(주 진지)을 왼쪽→오른쪽으로, 아래 줄에 예비 성문.
## 칸을 누르거나 카드를 끌어 놓으면 고른 병력이 그 진지로 간다. 예비 성문은 그 방향 습격이 있거나 누가 서 있을 때만 밝다.
const LANE_NOTES := {"front": "1선", "camp": "2선", "west_gate": "3선 · 성문", "square": "최후 방어선"}
const RESERVE_DIR := {"north_gate": "north", "east_gate": "east", "south_gate": "south"}


func _build_lanes() -> void:
	for c in _lanes.get_children():
		_lanes.remove_child(c)
		c.queue_free()
	var occupants := _post_occupants()
	var threats := threat_counts()
	var towers := WatchTower3D.towers(get_tree())
	var heading := Label.new()
	heading.text = "서쪽 전선  ·  적은 왼쪽 포탈에서 들어와 1선부터 차례로 뚫는다"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_color_override("font_color", Color("#c9bd98"))
	_lanes.add_child(heading)
	var main_row := HBoxContainer.new()
	main_row.custom_minimum_size.y = 300
	main_row.add_theme_constant_override("separation", 6)
	_lanes.add_child(main_row)
	var enemy := Label.new()
	enemy.name = "LaneThreat"
	enemy.text = "적 %d\n→" % int(threats.get("west", 0)) if threats.has("west") else "습격\n없음"
	enemy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	enemy.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	enemy.custom_minimum_size.x = 64
	enemy.add_theme_font_size_override("font_size", 20)
	enemy.add_theme_color_override("font_color", Color.SALMON if threats.has("west") else Color("#9aa39a"))
	main_row.add_child(enemy)
	var first := true
	for post in DefensePosts3D.POSTS:
		if not DefensePosts3D.is_main(post):
			continue
		if not first:
			var arrow := Label.new()
			arrow.text = "›"
			arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			arrow.add_theme_font_size_override("font_size", 28)
			arrow.add_theme_color_override("font_color", Color("#8d8a76"))
			main_row.add_child(arrow)
		first = false
		var note := str(LANE_NOTES.get(post, ""))
		if post == "camp" and not towers.is_empty():
			note += " · 감시탑 %d" % towers.size()
		var lines: Array = occupants.get(post, []).duplicate()
		if post == "camp":
			for t in towers:
				if t.get_elite() != null:
					lines.append("%s (탑)" % t.get_elite().display_name)
		main_row.add_child(_lane_slot(post, note, lines, true))
	var reserve_row := HBoxContainer.new()
	reserve_row.custom_minimum_size.y = 96
	reserve_row.add_theme_constant_override("separation", 6)
	_lanes.add_child(reserve_row)
	var tag := Label.new()
	tag.text = "예비"
	tag.custom_minimum_size.x = 64
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_color_override("font_color", Color("#9aa39a"))
	reserve_row.add_child(tag)
	for post in RESERVE_DIR:
		var dir: String = RESERVE_DIR[post]
		var lines: Array = occupants.get(post, [])
		var note := ("적 %d" % int(threats[dir])) if threats.has(dir) else "습격 없음"
		reserve_row.add_child(_lane_slot(post, note, lines, threats.has(dir) or not lines.is_empty()))


## 진지별로 서 있는 부대·정예 이름(감시탑 위 정예는 뺀다).
func _post_occupants() -> Dictionary:
	var out := {}
	var squads := _squads()
	if squads == null:
		return out
	for s in squads.squads:
		var post := DefensePosts3D.post_of_squad(s)
		if not out.has(post):
			out[post] = []
		out[post].append("%s %d명" % [s.name, int(s.soldiers)])
	var garrison := WatchTower3D.garrisoned_ids(get_tree())
	for m in squads.elite_list():
		if garrison.has(m.id):
			continue
		var post := DefensePosts3D.post_of_merc(m)
		if not out.has(post):
			out[post] = []
		out[post].append(m.display_name)
	return out


func _lane_slot(post: String, note: String, lines: Array, lit: bool) -> Button:
	var b := Button.new()
	b.name = "Lane_" + post
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	var body := "\n".join(lines.slice(0, 5)) + ("\n외 %d" % (lines.size() - 5) if lines.size() > 5 else "")
	b.text = "%s\n%s\n\n%s" % [DefensePosts3D.name_of(post), note, body if not lines.is_empty() else "비어 있음"]
	b.add_theme_font_size_override("font_size", 18 if DefensePosts3D.is_main(post) else 14)
	var target := not selected.is_empty()
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var fill := Color("#33443b") if lit else Color("#222b28")
		if st != "normal":
			fill = fill.lightened(0.08)
		var box := _note_box(fill, GOLD if target and lit else Color("#736a50") if lit else Color("#3c4440"), 8)
		b.add_theme_stylebox_override(st, box)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(key, Color("#f3ebd7") if lit else Color("#88908a"))
	b.pressed.connect(func():
		if selected.is_empty():
			message = "먼저 오른쪽 명단에서 부대나 정예를 고르세요."
			refresh()
		else:
			assign(selected, {"type": "post", "post": post}))
	b.set_drag_forwarding(Callable(), func(_p, d): return _can_drop(_p, d), func(_p, d): assign(d, {"type": "post", "post": post}))
	return b


func _post_text(post: String) -> String:
	if post == "":
		return "배치 안 됨"
	return DefensePosts3D.name_of(post) + (" 진지" if DefensePosts3D.is_main(post) else " (예비)")


func _section(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(0.85, 0.74, 0.52))
	_cards.add_child(l)


func _card(title: String, body: String, data: Dictionary, node_name: String, look: String, stripe: Color) -> void:
	var b := Button.new()
	b.name = node_name
	b.text = "%s\n%s" % [title, body]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	var on := selected == data
	b.button_pressed = on
	b.add_theme_font_size_override("font_size", 12)
	b.custom_minimum_size = Vector2(0, 62)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var box := _note_box(Color("#43554a") if (on or st != "normal") else Color("#293632"), GOLD.darkened(0.2) if on else INK, 6)
		box.border_width_left = 7
		box.border_color = GOLD if on else stripe.darkened(0.4)
		if on:
			box.set_border_width_all(3)
			box.border_width_left = 7
		box.content_margin_left = 12
		b.add_theme_stylebox_override(st, box)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(key, Color("#f3ebd7"))
	var portrait := AtlasTexture.new()
	if data.kind == "worker":
		portrait.atlas = load(WorkerSprite3D.SHEET_DIR + look + ".png")
		var cell := portrait.atlas.get_height() / 8
		portrait.region = Rect2(0, 0, cell, cell)
	else:
		portrait.atlas = load(MercSprite3D.sheet_path(look))
		portrait.region = MercSprite3D.portrait_region(portrait.atlas)
	b.icon = portrait
	b.add_theme_constant_override("icon_max_width", 44)
	b.add_theme_constant_override("h_separation", 10)
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	b.pressed.connect(func(): select(data))
	b.set_drag_forwarding(func(_p): return _drag_card(b, data, portrait), Callable(), Callable())
	_cards.add_child(b)


func _drag_card(button: Button, data: Dictionary, portrait: Texture2D) -> Variant:
	var preview := TextureRect.new()
	preview.texture = portrait
	preview.custom_minimum_size = Vector2(44, 44)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.set_drag_preview(preview)
	selected = data
	message = ""
	_panorama.selection = data
	_update_info()
	return data


func select(data: Dictionary) -> void:
	selected = {} if selected == data else data
	message = ""
	refresh()


func _update_info() -> void:
	for button in _post_buttons.get_children():
		button.disabled = selected.is_empty()
	if message != "":
		_info.text = message
	elif _tab == "production":
		if selected.is_empty():
			_info.text = "시설을 누르면 인원을 확인하고 고용할 수 있습니다. 병력 배치는 '방어' 탭에서 합니다."
		else:
			_info.text = "일꾼을 배치할 시설을 누르세요. 광장에 놓으면 대기합니다."
	elif not _in_field:
		if selected.is_empty():
			_info.text = "오른쪽 명단에서 부대나 정예를 골라 방어선 칸을 누르거나 끌어 놓으세요. 감시탑·지점 이동은 '지도 보기'에서 합니다."
		else:
			_info.text = "%s 배치 중   ·   놓을 진지 칸을 누르세요." % _name_of(selected)
	elif selected.is_empty():
		_info.text = "병력을 선택하거나 지도 위 진지로 끌어 놓으세요." + ("  ·  밤: 빈 땅을 누르면 그 지점으로 이동합니다" if _night() else "  ·  지도를 펼친 동안 시간이 멈춥니다")
	else:
		_info.text = "%s 배치 중   ·   아래 진지 버튼 또는 지도의 진지·감시탑%s을 누르세요." % [_name_of(selected), "·빈 땅" if _night() else ""]


func _name_of(data: Dictionary) -> String:
	if data.get("kind") == "squad":
		var s: Dictionary = _squads().get_squad(data.id) if _squads() != null else {}
		return str(s.get("name", "부대"))
	var m: MercenaryData = _roster().get_mercenary(data.id) if _roster() != null else null
	return m.display_name if m != null else "용병"


# ── 지도 좌표 ────────────────────────────────────────────────

func _scale() -> float:
	return minf(_map.size.x / _view.size.x, _map.size.y / (_view.size.y * sin(MAP_PITCH)))


func to_map(p: Vector2) -> Vector2:
	var s := _scale()
	var offset := p - _view.get_center()
	return _map.size * 0.5 + Vector2(offset.x, offset.y * sin(MAP_PITCH)) * s


func to_world(m: Vector2) -> Vector2:
	var offset := (m - _map.size * 0.5) / _scale()
	return _view.get_center() + Vector2(offset.x, offset.y / sin(MAP_PITCH))


func _w(p3: Vector3) -> Vector2:
	return to_map(Vector2(p3.x, p3.z))


func zone_point(zone: int) -> Vector3:
	var r := _roster()
	return r.get_rally_point_for_zone(zone) if r != null else Vector3.ZERO


func post_point(post: String) -> Vector3:
	return DefensePosts3D.point_of(get_tree(), post)


func _pick_of(post: String) -> float:
	return ZONE_PICK if DefensePosts3D.is_main(post) else RESERVE_PICK


## 지도 위 한 점(지도 좌표)에 무엇이 있는지: {"type": "post"/"tower"/"point", ...}
func target_at(m: Vector2) -> Dictionary:
	for t in WatchTower3D.towers(get_tree()):
		if _w(t.global_position).distance_to(m) <= TOWER_PICK:
			return {"type": "tower", "tower": t}
	# 범위 안의 진지 중 가장 가까운 것(작은 화면에서 서문·광장 범위가 겹칠 수 있다)
	var best := ""
	var best_d := INF
	for post in DefensePosts3D.POSTS:
		var d := _w(post_point(post)).distance_to(m)
		if d <= _pick_of(post) and d < best_d:
			best = post
			best_d = d
	if best != "":
		return {"type": "post", "post": best}
	var w := to_world(m)
	return {"type": "point", "pos": Vector3(w.x, 0.0, w.y)}


# ── 배치 ─────────────────────────────────────────────────────

## 고른 카드를 자리에 놓는다. 성공하면 true. 실패 이유는 message에.
func assign(data: Dictionary, target: Dictionary) -> bool:
	message = _assign(data, target)
	var ok := message == ""
	if ok:
		message = "%s → %s" % [_name_of(data), _target_name(target)]
		selected = {}
	refresh()
	return ok


func _target_name(target: Dictionary) -> String:
	match str(target.get("type")):
		"zone":
			return ZONE_NAMES.get(int(target.zone), "") + " 진지"
		"post":
			return _post_text(str(target.post))
		"tower":
			return "감시탑"
	return "지점 이동"


func _assign(data: Dictionary, target: Dictionary) -> String:
	if data.is_empty():
		return "먼저 카드를 고르세요"
	var squads := _squads()
	var roster := _roster()
	var kind := str(data.get("kind"))
	var id := str(data.get("id"))
	match str(target.get("type")):
		"post":
			if kind == "squad":
				squads.set_post(id, str(target.post))
				return ""
			var on_tower := _tower_of(id)
			if on_tower != null:
				if _night():
					return "밤에는 감시탑에서 내려올 수 없습니다"
				on_tower.unstation_elite()
			DefensePosts3D.assign_merc(get_tree(), id, str(target.post))
			return ""
		"zone":
			if kind == "squad":
				squads.set_zone(id, int(target.zone))
				return ""
			var tower := _tower_of(id)
			if tower != null:
				if _night():
					return "밤에는 감시탑에서 내려올 수 없습니다"
				tower.unstation_elite()
			roster.set_defense_zone(id, int(target.zone))
			return ""
		"tower":
			if kind == "squad":
				return "부대는 감시탑에 오를 수 없습니다 (원거리 정예만)"
			var t: WatchTower3D = target.tower
			if t.elite_id == id:
				return "이미 이 탑에 있습니다"
			var block := t.station_block_reason(id)
			if block != "":
				return block
			var old := _tower_of(id)
			if old != null:
				old.unstation_elite()
			t.station_elite(id)
			return ""
		"point":
			if not _night():
				return "지점 이동은 밤에만 됩니다 (낮엔 진지·감시탑)"
			var pos: Vector3 = target.pos
			if kind == "squad":
				if not squads.is_commandable(id):
					return "존재하지 않는 부대입니다"
				var cmd := get_tree().get_first_node_in_group("unit_command_3d")
				if cmd == null:
					return "지휘할 수 없습니다"
				cmd.select(squads.get_actors(id))
				cmd.order_move(pos)
				return ""
			var actor: Node = roster.get_actor(id)
			if not is_instance_valid(actor):
				return "출전하지 않은 용병입니다"
			if _tower_of(id) != null:
				return "감시탑 위 정예는 움직일 수 없습니다"
			actor.move_to_point(pos)
			return ""
	return "놓을 수 없는 자리입니다"


func _tower_of(merc_id: String) -> WatchTower3D:
	for t in WatchTower3D.towers(get_tree()):
		if t.elite_id == merc_id:
			return t
	return null


func _map_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			selected = {}
			message = ""
			refresh()
		elif event.button_index == MOUSE_BUTTON_LEFT and not selected.is_empty():
			assign(selected, target_at(event.position))


func _can_drop(_pos: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.has("kind")


func _drop(pos: Vector2, data: Variant) -> void:
	assign(data, target_at(pos))


# ── 그리기(양피지 · 잉크) ─────────────────────────────────────

func _draw_map() -> void:
	var font := ThemeDB.fallback_font
	_map.draw_texture_rect(_terrain.get_texture(), Rect2(Vector2.ZERO, _map.size), false, Color(0.86, 0.87, 0.83))
	_draw_threats(font)
	_draw_zones(font)
	_draw_towers(font)
	if _night():
		for merc in get_tree().get_nodes_in_group("mercenaries_3d"):
			_map.draw_circle(_w((merc as Node3D).global_position), 2.6, ALLY)
		for e in get_tree().get_nodes_in_group("enemies_3d"):
			var p := _w((e as Node3D).global_position)
			if Rect2(Vector2.ZERO, _map.size).has_point(p):
				_map.draw_circle(p, 3.0, ENEMY)


func _ink_text(font: Font, at: Vector2, text: String, size: int, color: Color, centered := false) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := at - Vector2(w * 0.5, 0) if centered else at
	_map.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color("#19211f"))
	_map.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw_threats(font: Font) -> void:
	var counts := threat_counts()
	for dir in counts:
		var zone: int = DIR_ZONE.get(dir, 0)
		if zone == 0:
			continue
		var gate := post_point("front") if zone == MercenaryData.DefenseZone.WEST else zone_point(zone)
		var out := Vector2.LEFT if zone == MercenaryData.DefenseZone.WEST else (Vector2(gate.x, gate.z) - _view.get_center()).normalized()
		var tip := _w(gate) + out * (ZONE_PICK + 8.0)
		var tail := tip + out * 110.0
		var side := out.orthogonal()
		# 붓 자국: 끝으로 갈수록 가늘어지는 굵은 붉은 획 여러 겹
		for k in 6:
			var t0 := float(k) / 6.0
			var t1 := float(k + 1) / 6.0
			_map.draw_line(tail.lerp(tip + out * 18.0, t0), tail.lerp(tip + out * 18.0, t1), RED_INK, lerpf(11.0, 6.0, t0))
		_map.draw_colored_polygon(PackedVector2Array([tip, tip + out * 22.0 + side * 13.0, tip + out * 22.0 - side * 13.0]), RED_INK)
		var label_at := tail + out * 6.0 + (Vector2(0, -16) if absf(out.x) > absf(out.y) else Vector2(22, 4))
		_ink_text(font, label_at, "적 %d" % counts[dir], 20, Color.SALMON, absf(out.x) > absf(out.y))


## 오늘 밤 방향별 적 수({"west": 6, ...}). 습격이 없는 밤이면 빈 사전.
func threat_counts() -> Dictionary:
	var out := {}
	var wave_mgr := get_tree().root.get_node_or_null("WaveManager")
	var spawner := get_tree().root.find_child("FirstEncounterSpawner3D", true, false)
	if wave_mgr == null or spawner == null or not spawner.has_method("wave_plan") or wave_mgr.get_nights_until_wave() > 1:
		return out
	for entry in spawner.wave_plan(wave_mgr.get_wave_index() + 1):
		out[entry.dir] = int(out.get(entry.dir, 0)) + 1
	return out


func _draw_zones(font: Font) -> void:
	var squads := _squads()
	var counts := {}
	if squads != null:
		for squad in squads.squads:
			var post := DefensePosts3D.post_of_squad(squad)
			counts[post] = int(counts.get(post, 0)) + 1
		var garrison := WatchTower3D.garrisoned_ids(get_tree())
		for merc in squads.elite_list():
			if not garrison.has(merc.id):
				var post := DefensePosts3D.post_of_merc(merc)
				counts[post] = int(counts.get(post, 0)) + 1
	for post in DefensePosts3D.POSTS:
		var c := _w(post_point(post))
		var active := not selected.is_empty() and (_tower_of(str(selected.id)) == null or not _night())
		var tint := GOLD if active else Color("#dedbc8")
		_map.draw_line(c, c - Vector2(0, 15), INK, 4)
		_map.draw_rect(Rect2(c - Vector2(1, 16), Vector2(13, 8)), tint)
		var label := DefensePosts3D.name_of(post)
		if counts.has(post):
			label += " · %d" % counts[post]
		_ink_text(font, c - Vector2(0, 21), label, 14, tint, true)


func _draw_towers(font: Font) -> void:
	for tower in WatchTower3D.towers(get_tree()):
		var c := _w(tower.global_position)
		var eligible: bool = selected.get("kind") == "merc" and tower.elite_id != selected.id and tower.station_block_reason(str(selected.id)) == ""
		var tint := GOLD if eligible else Color("#cad0c6")
		var label: String = tower.title()
		if tower.get_elite() != null:
			label += " · " + tower.get_elite().display_name
		elif tower.soldiers > 0:
			label += " · %d명" % tower.soldiers
		_ink_text(font, c + Vector2(0, 23), label, 13, tint, true)


func _night() -> bool:
	var t := _time()
	return t != null and t.get_phase() == t.Phase.NIGHT


func _time() -> Node:
	return get_node_or_null("/root/GameTime")


func _squads() -> Node:
	return get_tree().get_first_node_in_group("squad_roster_3d")


func _roster() -> Node:
	return get_tree().get_first_node_in_group("mercenary_roster_3d")
