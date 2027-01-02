extends Control
class_name WorldMapOverlay

## TASK-MAP-002-1 World Map Overlay.
## Full-screen overlay showing a scaled-down overview of the 192x192 world.
## Information-only screen; no combat/build/RTS commands.
## TASK-EXP-001-2: ExplorationRegion 상태 표시 + region 선택/Explore 시작만 허용.
## Root scene node is a CanvasLayer (for layering); this script lives on the
## child Control node which provides _draw() / queue_redraw().

@onready var _map_container: MarginContainer = %MapContainer
@onready var _close_button: Button = %CloseButton
@onready var _title_label: Label = %TitleLabel
@onready var _hint_label: Label = %HintLabel
@onready var _region_panel: PanelContainer = %RegionPanel
@onready var _region_title_label: Label = %RegionTitleLabel
@onready var _region_status_label: Label = %RegionStatusLabel
@onready var _explore_button: Button = %ExploreButton

## 2026-12-23 장부: 왼쪽 쪽에 지도, 오른쪽 쪽에 고른 지역·지역 목록·범례. 지도 좌표 변환은 지도 칸의 위치(_map_origin)를 더해 클릭과 그림을 맞춘다.
const Kit := preload("res://scripts/window_kit.gd")
const Style := preload("res://scripts/board_style.gd")
const ContinentMap := preload("res://scripts/continent_map.gd")
const Roads := preload("res://scripts/world_roads.gd")
const Terrain := preload("res://scripts/natural_world_3d.gd")
const Frontier := preload("res://scripts/frontier_3d.gd")
const Zones := preload("res://scripts/countryside/country_roads.gd")
const TOWN_ICON := preload("res://ui/maps/town.png")
const STATE_KO := {ExplorationRegion.DiscoveryState.UNKNOWN: "미발견", ExplorationRegion.DiscoveryState.EXPLORING: "탐험 중", ExplorationRegion.DiscoveryState.DISCOVERED: "발견 완료"}
const WORLD_SIZE := 3072
const WORLD_HALF := 1536
const MAP_PADDING := 2.0

var _is_open := false
var _camera_controller: Node = null
var _world_map: Node = null
var _exploration: Node = null
## TASK-026-4: ScoutDispatch(Expedition 기반 파견) 매니저. autoload가 아니므로
## lazy resolve하며 없으면 기존 ExplorationManager 직결 진행 경로로 fallback한다.
var _scout_dispatch: Node = null
var _selected_region_id := ""
var _frame: Panel
var _progress_percent := -1
var _region_list: VBoxContainer
var _survey_progress: ProgressBar
var _legend: Label
var _book_tabs: HBoxContainer
## 2026-12-24: 마을 주변(기존 지도) / 대륙(길 잇기) 두 화면. 두 단추로 바꾸고, 창을 닫아도 보던 쪽이 남는다.
var _continent: Control
var _view_switch: PanelContainer
var k := 1.0


func _ready() -> void:
	add_to_group("world_map_overlay")
	set_meta("own_theme", true)
	visible = false
	_close_button.pressed.connect(close)
	_explore_button.pressed.connect(_on_explore_pressed)
	_resolve_world_map()
	_resolve_exploration()
	GameSettings.language_changed.connect(_on_language_changed)
	_build_window()
	_refresh_language()


func _on_language_changed(_locale: String) -> void:
	_refresh_language()
	_refresh_region_panel()
	queue_redraw()


func _refresh_language() -> void:
	_title_label.text = "마을 주변" if GameSettings.locale == "ko" and _is_3d_runtime() else GameSettings.text("world_map")
	_hint_label.text = "표식이나 이름을 눌러 지역을 선택하세요." if GameSettings.locale == "ko" else "Select a marker or name."
	_legend.text = "노란 테두리   현재 시야     ·     파란 선   물길" if GameSettings.locale == "ko" else "Yellow frame   Camera     ·     Blue line   River"
	_close_button.text = "닫기  M" if GameSettings.locale == "ko" else GameSettings.text("close_m")


func _build_window() -> void:
	_frame = Panel.new()
	_frame.name = "Frame"
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	move_child(_frame, 1)
	# 지도는 이 Control의 _draw로 그리므로 바탕(어둡게·창 틀)은 부모 그림 뒤로 보낸다.
	_frame.show_behind_parent = true
	get_node("Backdrop").show_behind_parent = true
	_book_tabs = Kit.book_tabs(self, "map", close)
	_close_button.hide()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for entry in [[_title_label, "Title"], [_hint_label, "Small"], [_region_title_label, "Title"], [_region_status_label, ""]]:
		entry[0].remove_theme_font_size_override("font_size")
		entry[0].remove_theme_color_override("font_color")
		entry[0].theme_type_variation = entry[1]
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		_explore_button.remove_theme_stylebox_override(state)
	for color in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		_explore_button.remove_theme_color_override(color)
	_explore_button.remove_theme_font_size_override("font_size")
	_explore_button.theme_type_variation = "Primary"
	_region_panel.theme_type_variation = "Bare"
	_region_panel.remove_theme_stylebox_override("panel")
	%Panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())   # 지도 그림을 가리지 않게
	_region_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var info: VBoxContainer = _explore_button.get_parent()
	_survey_progress = ProgressBar.new()
	_survey_progress.name = "SurveyProgress"
	_survey_progress.show_percentage = false
	_survey_progress.max_value = 1.0
	_survey_progress.custom_minimum_size.y = 10
	_survey_progress.add_theme_stylebox_override("background", Style.flat(Color("bba988"), 0))
	_survey_progress.add_theme_stylebox_override("fill", Style.flat(Color("895320"), 0))
	info.add_child(_survey_progress)
	_survey_progress.hide()
	_region_list = VBoxContainer.new()
	_region_list.name = "RegionList"
	info.add_child(_region_list)
	_legend = Kit.label(self, "", "Small", true)
	_legend.name = "Legend"
	_continent = ContinentMap.new()
	_continent.hide()
	add_child(_continent)
	_view_switch = Kit.board(self)
	_view_switch.name = "ViewSwitch"
	var row := HBoxContainer.new()
	_view_switch.add_child(row)
	for entry in [["마을 주변", false], ["대륙", true]]:
		var b := Button.new()
		b.text = entry[0]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("continent", entry[1])
		b.pressed.connect(show_continent.bind(entry[1]))
		row.add_child(b)
	get_viewport().size_changed.connect(_layout_window)
	# 지도 버튼은 HUD 크기가 바뀌면 교체된다. 새 버튼에 대기 중인 길목 알림을 복원한다.
	get_viewport().size_changed.connect(_mark_asking, CONNECT_DEFERRED)
	_layout_window()
	(func():
		if is_inside_tree():
			Roads.service(get_tree()).changed.connect(_mark_asking)
			_mark_asking()).call_deferred()


func _layout_window() -> void:
	var view := get_viewport_rect().size
	k = Kit.scale_for(view)
	theme = Kit.theme(Kit.PAGE, k)
	var book := Kit.book_rect(view, k)
	_frame.add_theme_stylebox_override("panel", Kit.book_box(k))
	_frame.position = book.position
	_frame.size = book.size
	Kit.place_tabs(_book_tabs, book, k)
	for node in [_title_label, _hint_label, _map_container, _region_panel]:
		node.set_anchors_preset(Control.PRESET_TOP_LEFT)
	var left := Kit.page_rect(book, k, 0)
	var side := minf(left.size.x, left.size.y - 116 * k)
	_title_label.position = left.position
	_title_label.size = Vector2(left.size.x, 42 * k)
	_map_container.position = left.position + Vector2((left.size.x - side) / 2, 52 * k)
	_map_container.size = Vector2(side, side)
	_hint_label.position = _map_container.position + Vector2(0, side + 8 * k)
	_hint_label.size = Vector2(side, 0)
	_legend.position = _hint_label.position + Vector2(0, 23 * k)
	_legend.size = Vector2(side, 0)
	var right := Kit.page_rect(book, k, 1)
	_region_panel.position = right.position
	_region_panel.size = right.size
	_view_switch.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_view_switch.reset_size()
	_position_switch(book)
	for b in _view_switch.get_child(0).get_children():
		b.set_pressed_no_signal(b.get_meta("continent") == _continent.visible)
	for node in [_title_label, _hint_label, _legend, _map_container, _region_panel]:
		node.visible = not _continent.visible
	if _continent.visible and _is_open:
		var paper: Rect2 = Kit.Book.pages(book, k).grow(-8 * k)
		var sheet := ContinentMap.ART_SIZE * minf(paper.size.x / ContinentMap.ART_SIZE.x, paper.size.y / ContinentMap.ART_SIZE.y)
		_continent.show_at(Rect2((paper.get_center() - sheet / 2).round(), sheet.round()), k)
	queue_redraw()

func _position_switch(book: Rect2) -> void:
	# 지도 위를 덮지 않도록 탭과 닫기 단추 사이의 빈자리에 둔다.
	_view_switch.position = Vector2(book.end.x - 96 * k - _view_switch.size.x, book.position.y - _view_switch.size.y - 3 * k).round()



func show_continent(on: bool) -> void:
	_continent.visible = on
	_layout_window()
	_refresh_region_panel()


## 이 일행의 쪽지를 펴고 지도를 연다. "오늘 할 일" 같은 다른 화면에서 부른다.
func open_party(id: int) -> void:
	open()
	show_continent(true)
	_continent.select("party:%d" % id)


## 길 위의 일행이 묻고 있으면 화면 아래 지도 단추와 '대륙' 단추에 느낌표를 붙인다.
func _mark_asking() -> void:
	if not is_inside_tree():
		return
	var on: bool = not Roads.service(get_tree()).asking().is_empty()
	var row := _view_switch.get_child(0)
	(row.get_child(1) as Button).text = "대륙 !" if on else "대륙"
	_view_switch.reset_size()
	_position_switch(Kit.book_rect(get_viewport_rect().size, k))
	var hud := get_tree().get_first_node_in_group("command_hud_3d")
	var button: Control = hud.find_child("Dock_map", true, false) if hud != null else null
	if button == null:
		return
	var badge: Label = button.get_node_or_null("RoadAsk")
	if badge == null and on:
		badge = Kit.label(button, "!")
		badge.name = "RoadAsk"
		badge.add_theme_font_override("font", Style.head())
		badge.add_theme_color_override("font_color", Color("fff3dc"))
		badge.add_theme_font_size_override("font_size", roundi(14 * k))
		badge.add_theme_stylebox_override("normal", Style.flat(Color("a3301f"), 5 * k))
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	if badge != null:
		badge.visible = on


func _resolve_exploration() -> void:
	if _exploration != null and is_instance_valid(_exploration):
		return
	_exploration = get_node_or_null("/root/ExplorationManager")
	if _exploration != null:
		_exploration.exploration_started.connect(_on_region_state_changed)
		_exploration.region_discovered.connect(_on_region_state_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("world_map"):
		toggle()
		get_viewport().set_input_as_handled()
		return
	if _is_open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	_is_open = true
	visible = true
	_layout_window()
	_layout_window.call_deferred()   # 자동 줄바꿈 글자의 높이가 너비를 안 뒤에 다시 맞춘다
	_resolve_camera()
	_refresh_region_panel()
	queue_redraw()


func close() -> void:
	_is_open = false
	visible = false


func toggle() -> void:
	if _is_open:
		close()
	else:
		open()


func is_open() -> bool:
	return _is_open


## --- TASK-EXP-001-2 Region 선택 / Explore 시작 ---

func select_region(region_id: String) -> void:
	var region: ExplorationRegion = null if _exploration == null \
		else _exploration.get_region(region_id)
	_selected_region_id = region.region_id if region != null else ""
	_refresh_region_panel()
	queue_redraw()


func get_selected_region_id() -> String:
	return _selected_region_id


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_handle_map_click(event.position)


## Map 좌표 클릭을 region hit-test로 변환한다. 그리기와 동일한 world_to_map/
## map_to_world 변환을 사용해 marker 클릭이 어긋나지 않게 한다.
func _handle_map_click(click_pos: Vector2) -> void:
	if not _is_open or _exploration == null or _continent.visible:
		return
	if not Rect2(_map_origin(), _map_container.size).has_point(click_pos):
		return
	var local := _is_3d_runtime()
	for region in _exploration.get_regions():
		var marker := world_to_map(_region_point(region))
		var hit := marker.distance_to(click_pos) <= maxf(12.0, 12.0 * k)
		if local:
			hit = hit or _map_name_rect(marker, region.display_name, false).has_point(click_pos)
		else:
			hit = hit or region.contains_world_position(map_to_world(click_pos))
		if hit:
			select_region(region.region_id)
			return
	select_region("")


func _region_point(region: ExplorationRegion) -> Vector2:
	if _is_3d_runtime() and region.region_id == _exploration.RUINS_REGION:
		return Zones.DUNGEON_CENTER
	return _layout_point(region.world_position)


## TASK-026-4: explore 버튼은 ScoutDispatch(UNKNOWN region에 expedition 파견) 우선,
## 없으면 기존 ExplorationManager 자체 진행 경로로 fallback한다.
func _on_explore_pressed() -> void:
	if _exploration == null or _selected_region_id == "":
		return
	var region: ExplorationRegion = _exploration.get_region(_selected_region_id)
	if region == null:
		return
	if region.get_discovery_state() == ExplorationRegion.DiscoveryState.DISCOVERED:
		var expedition := get_tree().get_first_node_in_group("expedition_ui")
		if expedition != null and _is_3d_runtime():
			close()
			expedition.open()
		return
	var scout := _resolve_scout_dispatch()
	if scout != null and scout.has_method("dispatch_scout"):
		if not scout.dispatch_scout(_selected_region_id):
			_region_status_label.text = "지금은 정찰대를 보낼 수 없습니다. 파견 중인 용병을 확인하세요." if GameSettings.locale == "ko" else "Scouting unavailable. Check deployed mercenaries."
			return
	else:
		_exploration.start_exploration(_selected_region_id)
	_refresh_region_panel()
	queue_redraw()


func _resolve_scout_dispatch() -> Node:
	if _scout_dispatch != null and is_instance_valid(_scout_dispatch):
		return _scout_dispatch
	_scout_dispatch = get_node_or_null("/root/ScoutDispatchManager")
	if _scout_dispatch == null:
		var nodes := get_tree().get_nodes_in_group("scout_dispatch_manager")
		_scout_dispatch = nodes[0] if nodes.size() > 0 else null
	return _scout_dispatch


func _on_region_state_changed(_region_id: String) -> void:
	_refresh_region_panel()
	queue_redraw()


func _refresh_region_panel() -> void:
	if _region_panel == null:
		return
	_resolve_exploration()
	if _exploration == null:
		_region_panel.visible = false
		return
	_region_panel.visible = not _continent.visible
	var local := _is_3d_runtime()
	var ko := GameSettings.locale == "ko"
	var region: ExplorationRegion = _exploration.get_region(_selected_region_id)
	if region == null:
		_selected_region_id = ""
	_refresh_region_list()
	_region_list.visible = not local or region == null or _region_list.get_child_count() > 1
	_explore_button.visible = region != null or not local
	_explore_button.tooltip_text = ""
	_survey_progress.hide()
	_hint_label.text = "표식이나 이름을 눌러 지역을 선택하세요." if ko else "Select a marker or name."
	if region == null:
		_region_title_label.text = "정찰할 곳" if local and ko else GameSettings.text("region_none")
		_region_status_label.text = GameSettings.text("region_click")
		_region_status_label.visible = not local
		_explore_button.disabled = true
		_explore_button.text = GameSettings.text("explore")
		return
	_region_status_label.show()
	_region_title_label.text = region.display_name
	if local:
		_hint_label.text = "빈 곳을 누르면 목록으로 돌아갑니다." if ko else "Click empty ground to see the region list."
	match region.get_discovery_state():
		ExplorationRegion.DiscoveryState.UNKNOWN:
			_explore_button.disabled = false
			_explore_button.text = "정찰 보내기" if ko else GameSettings.text("explore")
			_region_status_label.text = ("정찰 %d초   ·   위험도 %d" if ko else "UNKNOWN | %ds survey | Risk %d") % [int(region.exploration_duration), region.base_risk]
		ExplorationRegion.DiscoveryState.EXPLORING:
			var progress: float = _exploration.get_progress(region.region_id)
			_region_status_label.text = ("정찰 중  %d%%" if ko else "EXPLORING | %d%%") % roundi(progress * 100.0)
			_explore_button.disabled = true
			_explore_button.text = GameSettings.text("exploring")
			if local:
				_explore_button.hide()
				_survey_progress.show()
				_survey_progress.value = progress
		ExplorationRegion.DiscoveryState.DISCOVERED:
			var features := ", ".join(PackedStringArray(region.get_discovered_features()))
			var can_open := local and get_tree().get_first_node_in_group("expedition_ui") != null
			_region_status_label.text = "정찰 완료  ·  유적 입구 발견" if ko and region.region_id == _exploration.RUINS_REGION else ("정찰 완료" if ko else "DISCOVERED | Found: %s" % features)
			_explore_button.disabled = not can_open
			_explore_button.text = ("원정대 보기" if ko else "Expedition") if can_open else GameSettings.text("discovered")


func _refresh_region_list() -> void:
	if _region_list == null:
		return
	var remaining := _region_list.get_children()
	for region in _exploration.get_regions():
		var state: int = region.get_discovery_state()
		var title: String = region.display_name
		if region.region_id != _selected_region_id and GameSettings.locale == "ko":
			title += "   ·   " + str(STATE_KO.get(state, "?"))
		var key := "Region_" + str(region.region_id)
		var b := _region_list.get_node_or_null(key) as Button
		if b == null:
			b = Button.new()
			b.name = key
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.toggle_mode = true
			b.focus_mode = Control.FOCUS_NONE
			b.pressed.connect(select_region.bind(region.region_id))
			_region_list.add_child(b)
		b.visible = region.region_id != _selected_region_id or not _is_3d_runtime()
		b.text = title
		b.set_pressed_no_signal(region.region_id == _selected_region_id)
		remaining.erase(b)
	for old in remaining:
		_region_list.remove_child(old)
		old.queue_free()


func _process(_delta: float) -> void:
	if not _is_open or _continent.visible or _exploration == null:
		return
	for region in _exploration.get_regions():
		if region.get_discovery_state() == ExplorationRegion.DiscoveryState.EXPLORING:
			var percent := roundi(_exploration.get_progress(region.region_id) * 100.0)
			if percent != _progress_percent:
				_progress_percent = percent
				_refresh_region_panel()
				queue_redraw()
			return
	_progress_percent = -1


func world_to_map(world_pos: Vector2) -> Vector2:
	if _map_container == null:
		return Vector2.ZERO
	var draw_size := _map_container.size
	if draw_size.x <= MAP_PADDING * 2.0 or draw_size.y <= MAP_PADDING * 2.0:
		draw_size = Vector2(512.0, 512.0)
	var map_area := draw_size - Vector2(MAP_PADDING * 2.0, MAP_PADDING * 2.0)
	var world_size := _map_world_size()
	var world_half := world_size * 0.5
	var scale_x := map_area.x / world_size
	var scale_y := map_area.y / world_size
	var scale_f := minf(scale_x, scale_y)
	var scaled_size := Vector2(world_size, world_size) * scale_f
	var offset := (draw_size - scaled_size) * 0.5
	return _map_origin() + Vector2(
		(world_pos.x + world_half) * scale_f + offset.x,
		(world_pos.y + world_half) * scale_f + offset.y,
	)


func map_to_world(map_pos: Vector2) -> Vector2:
	if _map_container == null:
		return Vector2.ZERO
	var draw_size := _map_container.size
	if draw_size.x <= MAP_PADDING * 2.0 or draw_size.y <= MAP_PADDING * 2.0:
		draw_size = Vector2(512.0, 512.0)
	var map_area := draw_size - Vector2(MAP_PADDING * 2.0, MAP_PADDING * 2.0)
	var world_size := _map_world_size()
	var world_half := world_size * 0.5
	var scale_x := map_area.x / world_size
	var scale_y := map_area.y / world_size
	var scale_f := minf(scale_x, scale_y)
	var scaled_size := Vector2(world_size, world_size) * scale_f
	var offset := (draw_size - scaled_size) * 0.5
	map_pos -= _map_origin()
	return Vector2(
		(map_pos.x - offset.x) / scale_f - world_half,
		(map_pos.y - offset.y) / scale_f - world_half,
	)


## 지도 칸의 왼쪽 위(이 Control 좌표). 창 배치(_layout_window) 전에는 0.
func _map_origin() -> Vector2:
	return _map_container.position if _frame != null else Vector2.ZERO


func _is_3d_runtime() -> bool:
	_resolve_camera()
	return _camera_controller != null and _camera_controller.has_method("ground_point_from_screen")


func _map_world_size() -> float:
	return WorldCoords3D.WORLD_HALF_UNITS * 2.0 if _is_3d_runtime() else float(WORLD_SIZE)


func _layout_point(point: Vector2) -> Vector2:
	return point * WorldCoords3D.PX_TO_UNIT if _is_3d_runtime() else point


func _resolve_world_map() -> void:
	if _world_map != null and is_instance_valid(_world_map):
		return
	# 2D Main World(/root/Main/World)와 3D Main World(/root/Main3D/World3D)를
	# 모두 지원한다(TASK-3D-INT-001-2). 어느 쪽도 없으면 landmark 없이 안전하게 동작.
	var world := get_node_or_null("/root/Main/World")
	if world == null:
		world = get_node_or_null("/root/Main3D/World3D")
	if world == null:
		return
	_world_map = world.get_node_or_null("MapLayout")


func _resolve_camera() -> void:
	if _camera_controller != null and is_instance_valid(_camera_controller):
		return
	var ctrls := get_tree().get_nodes_in_group("camera_controller")
	if ctrls.size() > 0:
		_camera_controller = ctrls[0]
		return
	# 3D runtime은 camera_controller_3d 그룹의 CameraController3D를 사용한다.
	ctrls = get_tree().get_nodes_in_group("camera_controller_3d")
	if ctrls.size() > 0:
		_camera_controller = ctrls[0]


func _get_camera_viewport_rect() -> Rect2:
	_resolve_camera()
	if _camera_controller == null:
		return Rect2()
	if _camera_controller.has_method("ground_point_from_screen"):
		return _get_camera_ground_rect_3d()
	var cam: Camera2D = _camera_controller.get_camera()
	if cam == null:
		return Rect2()
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var zoom: Vector2 = cam.zoom
	if zoom.x <= 0.0:
		zoom = Vector2.ONE
	var half_size := (viewport_size / zoom) * 0.5
	var cam_pos := cam.global_position
	return Rect2(cam_pos - half_size, half_size * 2.0)


## TASK-3D-INT-001-2: 3D 카메라의 화면 4모서리 광선을 지면(Y=0)과 교차시켜
## 가시 지면 영역을 logical 좌표계 Rect2로 반환한다(2D viewport rect와 동일 소비).
## 광선이 지면과 교차하지 않으면 빈 Rect2(그리기 생략).
func _get_camera_ground_rect_3d() -> Rect2:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var min_point := Vector2.INF
	var max_point := -Vector2.INF
	for corner in [
		Vector2.ZERO,
		Vector2(viewport_size.x, 0.0),
		Vector2(0.0, viewport_size.y),
		viewport_size,
	]:
		var ground: Vector3 = _camera_controller.ground_point_from_screen(corner)
		if not ground.is_finite():
			return Rect2()
		var world_xz := Vector2(ground.x, ground.z)
		min_point = min_point.min(world_xz)
		max_point = max_point.max(world_xz)
	return Rect2(min_point, max_point - min_point)


func _draw() -> void:
	if not _is_open or _map_container == null or _continent.visible:
		return
	var draw_size := _map_container.size
	if draw_size.x <= MAP_PADDING * 2.0 or draw_size.y <= MAP_PADDING * 2.0:
		return
	var map_area := draw_size - Vector2(MAP_PADDING * 2.0, MAP_PADDING * 2.0)
	var world_size := _map_world_size()
	var scale_x := map_area.x / world_size
	var scale_y := map_area.y / world_size
	var scale_f := minf(scale_x, scale_y)
	var scaled_size := Vector2(world_size, world_size) * scale_f
	var offset := (draw_size - scaled_size) * 0.5
	var bounds_rect := Rect2(_map_origin() + offset, scaled_size)

	var local := _is_3d_runtime()
	if local:
		_draw_natural_world_map(bounds_rect, scale_f)
	else:
		draw_rect(bounds_rect, Color(0.16, 0.23, 0.11, 0.96))
		draw_rect(bounds_rect, Color("4a2f1c"), false, 3.0 * k)
		var half: Vector2 = _world_map.get("CLEARING_HALF") if _world_map != null else Vector2(192, 192)
		var clearing := Rect2(world_to_map(Vector2.ZERO) - half * scale_f, half * 2.0 * scale_f)
		draw_rect(clearing, Color(0.25, 0.35, 0.22, 0.5))
		draw_rect(clearing, Color(0.5, 0.65, 0.5, 0.7), false, 1.0)

	var vp := _get_camera_viewport_rect()
	if vp.size.x > 0.0 and vp.size.y > 0.0:
		var vp_tl := world_to_map(vp.position)
		var vp_size := vp.size * scale_f
		var vp_rect := Rect2(vp_tl, vp_size)
		if local:
			draw_rect(vp_rect, Color("70543e"), false, 3.6 * k)
		draw_rect(vp_rect, Color("f6d555"), false, 2.0 * k)
		var cam_center := world_to_map(vp.position + vp.size * 0.5)
		draw_circle(cam_center, 3.0, Color(1.0, 0.9, 0.3, 0.9))
	_draw_landmarks(scale_f)
	_draw_exploration_regions()


func _draw_natural_world_map(bounds: Rect2, unit: float) -> void:
	var center := bounds.get_center()
	var half := WorldCoords3D.WORLD_HALF_UNITS
	draw_rect(bounds, Color("e3d3a9"))
	# 본편의 숲 밀도와 평원에 맞춘 수목 기호. 전역 난수는 쓰지 않는다.
	var noise := FastNoiseLite.new()
	noise.seed = Terrain.SEED + 22
	noise.frequency = 0.0065
	for z in range(-1080, 1110, 80):
		for x in range(-780, 1110, 68):
			var p := Vector2(x, z)
			if MapLayout3D.DEFENSE_PLAINS.has_point(p) or absf(x - Terrain.river_x(z)) < 53.0:
				continue
			var density := noise.get_noise_2d(x, z)
			if density < 0.08 or p.distance_to(Zones.DUNGEON_CENTER) < 125.0:
				continue
			var tip := center + (p + Vector2(24 * sin(z * 0.12 + x * 0.07), 23 * cos(x * 0.11 + z * 0.04))) * unit
			var r := unit * (19.0 + density * 20.0)
			draw_circle(tip, r * 1.65, Color("82956128"))
			draw_line(tip + Vector2(0, r * 0.7), tip + Vector2(0, r * 1.5), Color("6f643d"), 1.2 * k)
			draw_colored_polygon(PackedVector2Array([tip + Vector2.UP * r * 1.45, tip + Vector2(-r, r), tip + Vector2(r, r)]), Color("536b49cb"))
	# 서쪽 오염 지대와 방벽의 통로, 동쪽 강과 지류, 실제 유적 입구로 이어지는 길.
	var west := PackedVector2Array([bounds.position])
	var river := PackedVector2Array()
	var creek := Transform2D(0.0, Vector2.ONE * unit, 0.0, center) * FortressLayout3D.stream_line()
	for z in range(-int(half), int(half) + 1, 16):
		var edge := Frontier.WALL_X + 68.0 * cos((z - Frontier.WEST_GATE_Z) * 0.011) + 38.0 * sin(z * 0.024)
		west.append(center + Vector2(edge, z) * unit)
		river.append(center + Vector2(Terrain.river_x(z), z) * unit)
	west.append(Vector2(bounds.position.x, bounds.end.y))
	draw_colored_polygon(west, Color("99818e"))
	var gap := center + Vector2(Frontier.WALL_X, Frontier.WEST_GATE_Z) * unit
	for direction in [-1, 1]:
		var end := Vector2(gap.x, center.y + direction * bounds.size.y * 0.5)
		draw_line(gap + Vector2(0, direction * 6 * k), end, Color("72604c"), 3 * k)
		draw_dashed_line(gap + Vector2(0, direction * 6 * k), end, Color("54483e"), 5 * k, 6 * k)
	draw_polyline(river, Color("50859a"), 42.0 * unit, true)
	draw_polyline(river, Color("8eb6bf"), 21.0 * unit, true)
	draw_polyline(creek, Color("6496a6"), 11.0 * unit, true)
	var trail := PackedVector2Array([center])
	for p in Zones.DUNGEON_TRAIL:
		trail.append(center + p * unit)
	draw_polyline(trail, Color("f5e3bc"), 4.0 * k, true)
	draw_polyline(trail, Color("987349"), 1.7 * k, true)
	draw_rect(bounds, Color("6c5138"), false, 2.0 * k)
	var portal_world := WorldCoords3D.to_world_xz(MapLayout3D.outer_spawn_candidates().west)
	var portal := world_to_map(Vector2(portal_world.x - 14, portal_world.z))
	draw_circle(portal, 11 * k, Color("5e3369ad"))
	draw_circle(portal, 6 * k, Color("35203e"))
	draw_circle(portal, 4 * k, Color("d2a8ef"))
	_draw_map_name(portal, "서쪽 포탈" if GameSettings.locale == "ko" else "West portal", true)


func _map_name_rect(pos: Vector2, title: String, below: bool) -> Rect2:
	var px := maxi(13, roundi(15 * k))
	var w := ceilf(Style.BODY.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 16.0
	var h := ceilf(Style.BODY.get_height(px)) + 6.0
	var x := clampf(pos.x - w * 0.5, _map_origin().x + 4, _map_origin().x + _map_container.size.x - w - 4)
	var y := pos.y + 16 * k if below else pos.y - h - 16 * k
	return Rect2(Vector2(x, y).round(), Vector2(w, h))


func _draw_map_name(pos: Vector2, title: String, below: bool) -> void:
	var font: Font = Style.BODY
	var px := maxi(13, roundi(15 * k))
	var label := _map_name_rect(pos, title, below)
	draw_rect(label, Color("f5e7c6"))
	draw_rect(label, Color("694924"), false, 1.25 * k)
	draw_string(font, label.position + Vector2(0, font.get_ascent(px) + 3), title, HORIZONTAL_ALIGNMENT_CENTER, label.size.x, px, Color("392511"))


func _draw_landmarks(scale_f: float) -> void:
	# 3D 마을에 없는 옛 포탈·성문을 중앙에 겹쳐 그리지 않는다.
	if _is_3d_runtime():
		var village := world_to_map(Vector2.ZERO)
		var icon_size := Vector2(34, 29) * k
		draw_texture_rect(TOWN_ICON, Rect2(village - icon_size * 0.5, icon_size), false)
		_draw_map_name(village, "마을" if GameSettings.locale == "ko" else "Village", true)
		return
	if _world_map == null:
		return
	var font: Font = Style.BODY
	var font_size := maxi(10, roundi(12 * k))
	var label_offset := Vector2(6.0, -6.0)
	
	# Central Settlement
	var settlement_pos: Vector2 = _layout_point(_world_map.get("SETTLEMENT_CENTER"))
	_draw_landmark_marker(world_to_map(settlement_pos), Color(0.4, 0.7, 0.4), 5.0,
		"정착지" if GameSettings.locale == "ko" else "Settlement", font, font_size, label_offset)
	
	# Gate Anchors (4 directions)
	var gate_anchors: Dictionary = _world_map.get("GATE_ANCHORS")
	var gate_colors := {
		"north": Color(0.8, 0.5, 0.2),
		"south": Color(0.5, 0.8, 0.3),
		"east": Color(0.3, 0.5, 0.8),
		"west": Color(0.8, 0.3, 0.3),
	}
	for dir in gate_anchors:
		if DefensePosts3D.gate_name(dir) == "":   # 북쪽과 남쪽에는 문이 없다
			continue
		var pos: Vector2 = _layout_point(gate_anchors[dir])
		var col: Color = gate_colors.get(dir, Color.WHITE)
		_draw_landmark_marker(world_to_map(pos), col, 3.0, DefensePosts3D.gate_name(dir) if GameSettings.locale == "ko" else _direction_name(dir) + " Gate", font, font_size, label_offset)
	
	# Spawn Candidates / Portals
	var spawn_candidates: Dictionary = _world_map.get("SPAWN_CANDIDATES")
	var spawn_colors := {
		"north": Color(0.7, 0.4, 0.7),
		"south": Color(0.4, 0.7, 0.4),
		"east": Color(0.3, 0.5, 0.8),
		"west": Color(0.9, 0.2, 0.2),
	}
	for dir in spawn_candidates:
		var pos: Vector2 = _layout_point(spawn_candidates[dir])
		var col: Color = spawn_colors.get(dir, Color.WHITE)
		_draw_landmark_marker(world_to_map(pos), col, 4.0, _direction_name(dir) + (" 포탈" if GameSettings.locale == "ko" else " Portal"), font, font_size, label_offset)
	
	# NE Dungeon Candidate
	var dungeon_pos: Vector2 = _layout_point(_world_map.get("NE_DUNGEON_CANDIDATE"))
	_draw_landmark_marker(world_to_map(dungeon_pos), Color(0.6, 0.5, 0.3), 3.0, "던전" if GameSettings.locale == "ko" else "Dungeon", font, font_size, label_offset)
	
	# Stone Zone
	var stone_center: Vector2 = _layout_point(_world_map.get("STONE_ZONE")["center"])
	_draw_landmark_marker(world_to_map(stone_center), Color(0.5, 0.5, 0.5), 3.0, "채석 지역" if GameSettings.locale == "ko" else "Stone Zone", font, font_size, label_offset)
	
	# Forest Clusters
	var forests: Array = _world_map.get("FOREST_CLUSTERS")
	var forest_colors := {
		"starter": Color(0.2, 0.6, 0.2),
		"large": Color(0.2, 0.5, 0.2),
		"sparse": Color(0.3, 0.5, 0.3),
	}
	for cluster in forests:
		var center: Vector2 = _layout_point(cluster["center"])
		var role: String = cluster.get("role", "")
		var col: Color = forest_colors.get(role, Color.GREEN)
		_draw_landmark_marker(world_to_map(center), col, 3.0,
			("숲" if GameSettings.locale == "ko" else role.capitalize() + " Forest"), font, font_size, label_offset)
	
	# South Agriculture Zone
	var agri_zone: Rect2 = _world_map.get("SOUTH_AGRICULTURE_ZONE")
	var agri_center := world_to_map(_layout_point(agri_zone.position + agri_zone.size * 0.5))
	_draw_landmark_marker(agri_center, Color(0.5, 0.8, 0.3), 3.0, "농업 지대" if GameSettings.locale == "ko" else "Agriculture", font, font_size, label_offset)
	
	# Royal Road (east main road)
	var royal_road: Array = _world_map.get("MAIN_ROADS")["east"]
	_draw_road_line(royal_road, scale_f)
	var road_mid: Vector2 = _layout_point(royal_road[royal_road.size() / 2])
	_draw_landmark_marker(world_to_map(road_mid), Color(0.3, 0.5, 0.8), 2.5, "왕도" if GameSettings.locale == "ko" else "Royal Road", font, font_size, label_offset)


func _direction_name(direction: String) -> String:
	if GameSettings.locale != "ko":
		return direction.capitalize()
	return {"north": "북쪽", "south": "남쪽", "east": "동쪽", "west": "서쪽"}.get(direction, direction)


func _draw_landmark_marker(pos: Vector2, color: Color, radius: float, label: String, font: Font, font_size: int, label_offset: Vector2) -> void:
	draw_circle(pos, radius, color)
	draw_circle(pos, radius + 1.5, Color(color.r, color.g, color.b, 0.3))
	draw_string(font, pos + label_offset, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1.0, 1.0, 1.0, 0.85))


## TASK-EXP-001-2 ExplorationRegion 상태 마커.
## UNKNOWN = 회색 외곽선, EXPLORING = 호박색 + 진행도 arc, DISCOVERED = 채워진 초록.
## 3D에서는 마을 아래쪽의 이름과 구분되도록 북동쪽 표식 위에 표시한다.
func _draw_exploration_regions() -> void:
	if _exploration == null or not _exploration.is_inside_tree():
		return
	var font: Font = Style.BODY
	for region in _exploration.get_regions():
		var pos := world_to_map(_region_point(region))
		var state: int = region.get_discovery_state()
		var col := Color(0.55, 0.62, 0.7, 0.95)
		var label_suffix := " (?)"
		if state == ExplorationRegion.DiscoveryState.EXPLORING:
			col = Color(0.95, 0.75, 0.3, 0.95)
			label_suffix = " %d%%" % int(round(_exploration.get_progress(region.region_id) * 100.0))
		elif state == ExplorationRegion.DiscoveryState.DISCOVERED:
			col = Color(0.4, 0.85, 0.45, 0.95)
			label_suffix = " (발견)" if GameSettings.locale == "ko" else " (Discovered)"
		if region.region_id == _selected_region_id:
			draw_circle(pos, 11.0, Color(1.0, 1.0, 1.0, 0.35), false, 1.5)
		if state == ExplorationRegion.DiscoveryState.DISCOVERED \
				or state == ExplorationRegion.DiscoveryState.EXPLORING:
			draw_circle(pos, 6.0, col)
		else:
			draw_circle(pos, 6.0, col, false, 2.0)
		if state == ExplorationRegion.DiscoveryState.EXPLORING:
			var progress: float = _exploration.get_progress(region.region_id)
			draw_arc(pos, 9.0, -PI / 2.0, -PI / 2.0 + TAU * progress, 24,
				Color(0.95, 0.75, 0.3, 0.8), 2.0)
		if _is_3d_runtime():
			draw_circle(pos, 7.0, Color("4d3520"), false, 1.9)
			_draw_map_name(pos, region.display_name, false)
			continue
		draw_string(font, pos + Vector2(-90, 22) * k, region.display_name + label_suffix,
			HORIZONTAL_ALIGNMENT_CENTER, 180 * k, maxi(10, roundi(12 * k)), Color(1.0, 1.0, 1.0, 0.9))


func _draw_road_line(road: Array, scale_f: float) -> void:
	if road.size() < 2:
		return
	var pts := PackedVector2Array()
	for p in road:
		pts.append(world_to_map(_layout_point(p)))
	draw_polyline(pts, Color(0.35, 0.28, 0.18, 0.6), 1.0)
