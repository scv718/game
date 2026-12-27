extends Control

## 부대 편성 창(2026-12-23): 3D 훈련장 마당의 흰 선 안에 부대가 서 있다(yard_room_3d.gd).
## 부대를 누르면 오른쪽 판에 그 부대가 나오고, 아래 판의 용병을 끌어다 부대에 놓으면 부대장이 된다.
## 숫자 계산과 다시 그릴 때를 정하는 일은 command_hud_3d.gd의 _refresh_squads가 맡고 여기는 그리기만 한다.

const Kit := preload("res://scripts/window_kit.gd")
const Style := preload("res://scripts/board_style.gd")
const Stage := preload("res://scripts/tavern_stage_3d.gd")
const Yard := preload("res://scripts/yard_room_3d.gd")
const Guest := preload("res://scripts/tavern_guest_3d.gd")
const HALF := Vector2(1.95, 1.05)   # 흰 선의 반폭과 반깊이

var hud: Control
var k := 1.0
var chosen := ""
var phase: Label
var summary: Label
var list: VBoxContainer    # 부대 줄
var side: VBoxContainer    # 정예·대기 용병
var cards := {}
var _sign: Array
var _stage := Stage.new()
var _waiting := []   # 아직 안 세운 자리: ["부대/자리/모습", 위치]
var _tick := 0
var _people := {}   # "부대/자리/모습" → 마당에 선 3D 인물
var _detail_board: PanelContainer
var _detail: VBoxContainer
var _side_board: PanelContainer
var _last: Array = []
var _numbers: HBoxContainer
var _expanded := false


func _init(owner_hud: Control) -> void:
	hud = owner_hud


func _ready() -> void:
	name = "SquadWindow"
	set_meta("own_theme", true)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # 병사를 작게 그려도 창대가 끊기지 않게
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.scene = Yard
	_stage.name = "YardStage"
	add_child(_stage)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list = VBoxContainer.new()
	list.name = "SquadField"
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	list.sort_children.connect(_place)   # 세로로 쌓지 않고 마당의 부대 자리에 맞춘다
	add_child(list)
	_sign = Kit.signboard(self, "훈련장", "")
	phase = _sign[2]
	_detail_board = Kit.board(self)
	var column := VBoxContainer.new()
	_detail_board.add_child(column)
	_detail = VBoxContainer.new()
	column.add_child(_detail)
	_numbers = HBoxContainer.new()
	column.add_child(_numbers)
	for entry in [["soldiers", "일반병"], ["leaders", "부대장"], ["elites", "정예"]]:
		cards[entry[0]] = Kit.stat(_numbers, entry[1], "")
	summary = Kit.label(column, "", "Small", true)
	summary.hide()
	_side_board = Kit.board(self)
	var side_scroll := ScrollContainer.new()
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_side_board.add_child(side_scroll)
	side = VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(side)
	hide()
	visibility_changed.connect(_open)


## 보일 때만 마당을 만들고, 닫으면 비운다.
func _open() -> void:
	if is_visible_in_tree() == (_stage.room != null):
		return
	if _stage.room != null:
		_people.clear()
		_waiting.clear()
		_stage.leave()
		return
	_stage.enter()
	_stage.focus("", 0.0, true)
	if not _last.is_empty():
		_muster(_last[0].roster)


func fit() -> void:
	var view := size
	k = Kit.scale_for(view)
	theme = Kit.theme(Kit.ROOM, k)
	_sign[0].position = Vector2(28, 26) * k
	_sign[0].size = Vector2.ZERO
	var wide := minf(496 * k, view.x * 0.4)
	_detail_board.position = Vector2(view.x - wide - 28 * k, 40 * k)
	_detail_board.size = Vector2(wide, 0)
	var top := _detail_board.position.y + _detail_board.get_combined_minimum_size().y + 46 * k
	_side_board.position = Vector2(_detail_board.position.x, top)
	Kit.hang(_side_board, k, 46 * k)
	_side_board.size = Vector2(wide, maxf(120 * k, view.y - top - 28 * k))
	if _stage.room != null:
		_stage.look_from(_eye(_detail_board.position.x))
	_place()


## 다섯 부대가 오른쪽 판에 가리지 않게, 남은 폭에 맞춰 물러나고 옆으로 옮긴다.
func _eye(free: float) -> Transform3D:
	var facing := Basis.from_euler(Yard.FACING * PI / 180.0)
	var lens: float = _stage._surface.size.y * 0.5 / tan(deg_to_rad(_stage.camera.fov * 0.5))
	var reach := maxf(19.5, Yard.SPAN * lens / maxf(1.0, free - 32.0 * k))
	var slide := Vector2((size.x - free) * 0.5, size.y * 0.1) * reach / lens
	return Transform3D(facing, Yard.MIDDLE + facing.z * reach + facing.x * slide.x + facing.y * slide.y)


## data = {roster, elites, bench, notes, night, fighting}
func fill(data: Dictionary) -> void:
	fit()
	var roster: Node = data.roster
	if not roster.squads.any(func(q): return q.id == chosen):
		chosen = str(roster.squads[0].id) if not roster.squads.is_empty() else ""
	_last = [data]
	Kit.clear(list)
	for i in roster.squads.size():
		_lane(data, i)
	var hint := Kit.label(list, "", "Small", true)
	hint.visible = data.night or data.fighting
	if data.night:
		hint.text = "부대장은 낮에 바꿀 수 있습니다."
	elif data.fighting:
		hint.text = "교전 종료 후 부대장을 변경할 수 있습니다. 탑 배치는 바로 적용됩니다."
	hint.name = "SquadPhaseHint"
	hint.add_theme_constant_override("outline_size", roundi(5 * k))
	hint.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.03))
	_fill_detail(data)
	_fill_side(data)
	_muster(roster)
	fit.call_deferred()


## 병사는 두 줄로, 부대장은 왼쪽에 선다. 이미 서 있는 사람은 그대로 둔다.
func _muster(roster: Node) -> void:
	if _stage.room == null:
		return
	var wanted := {}
	var full: int = roster.squad_size()
	var columns := clampi(ceili(full / 2.0), 3, 5)
	for i in mini(roster.squads.size(), Yard.SQUADS.size()):
		var squad: Dictionary = roster.squads[i]
		for slot in mini(int(squad.soldiers), columns * 2):
			var at := Vector3(0.5 + (slot % columns - (columns - 1) / 2.0) * 2.7 / columns, 0, 0.45 - 0.95 * (slot / columns))
			wanted["%d/%d/%s" % [i, slot, SquadRoster3D.soldier_look(SquadRoster3D.is_archer_slot(slot))]] = Yard.SQUADS[i] + at
		if roster.leader_name(squad) != "":
			wanted["%d/-1/%s" % [i, Kit.look_of(get_tree(), squad.elite_id)]] = Yard.SQUADS[i] + Vector3(-1.45, 0, 0.35)
	for key: String in _people.keys():
		if not wanted.has(key):
			_people[key].queue_free()
			_people.erase(key)
	_waiting = wanted.keys().filter(func(key): return not _people.has(key)).map(func(key): return [key, wanted[key]])
	_waiting.sort_custom(func(a, b): return int(a[0].get_slice("/", 1)) > int(b[0].get_slice("/", 1)))   # 뒤에서부터 꺼낸다: 부대장, 앞줄 순


func _stand(look: String, slot: int, at: Vector3) -> Node3D:
	var place := Node3D.new()
	_stage.room.add_child(place)
	place.position = at
	var soldier := MilitiaDisplay3D.attach(place, null, look)
	if soldier != null:
		soldier.station(Vector3(0.25, 0, 1), Guest.HEIGHT / 8.625, 0.0)   # 8.625 = VillageBody3D.HEIGHT의 배율 1 키
		for mesh: MeshInstance3D in soldier.find_children("*", "MeshInstance3D", true, false):
			MercModel3D.grade(mesh, null, true)
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # 50명의 그림자를 다시 그리면 화면이 끊긴다
		place.add_child(_spot())
		soldier.player.seek(fposmod(slot * 0.763932, 2.0), true)
	elif Guest.asset_paths(look)[0].begins_with(MercModel3D.DIR):
		var leader := Guest.new()
		place.add_child(leader)
		leader.setup(look, 1, false)
	else:   # 3D 모델이 없는 인물은 그림으로 세운다
		var picture := Sprite3D.new()
		picture.texture = Kit.figure(look)
		picture.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		picture.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		if picture.texture != null:
			picture.pixel_size = Guest.HEIGHT / picture.texture.get_height()
			picture.position.y = Guest.HEIGHT / 2.0
		place.add_child(picture)
	return place


## 발밑 그늘.
func _spot() -> MeshInstance3D:
	var spot := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 1.1
	quad.orientation = PlaneMesh.FACE_Y
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(0.12, 0.06, 0.03, 0.62), Color(0.12, 0.06, 0.03, 0.0)])
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(0.5, 0.5)
	fade.fill_to = Vector2(0.5, 0.0)
	ink.albedo_texture = fade
	quad.material = ink
	spot.mesh = quad
	spot.position.y = 0.012
	return spot


## 한 명을 세우는 데 약 10ms가 들어 두 명씩 나눠 세운다. 숨쉬기 동작은 세 무리로 나눠 번갈아 움직인다.
func _process(delta: float) -> void:
	if _stage.room == null:
		return
	for i in mini(2, _waiting.size()):
		var next: Array = _waiting.pop_back()
		_people[next[0]] = _stand(next[0].get_slice("/", 2), int(next[0].get_slice("/", 1)), next[1])
	_tick += 1
	var places := _people.values()
	for i in range(_tick % 3, places.size(), 3):
		var soldier := places[i].get_child(0) as MilitiaDisplay3D
		if soldier != null:
			soldier.advance(0.0, delta * 3.0, INF, 1.0, null, 0.0)


## 부대 칸을 마당의 흰 선에, 이름판을 그 앞줄 밑에 맞춘다.
func _place() -> void:
	if _stage.room == null:
		return
	for i in list.get_child_count():
		var card := list.get_child(i) as Control
		if not card.has_meta("plate"):   # 안내 한 줄
			card.size.x = _detail_board.position.x - 56 * k
			card.position = Vector2(28 * k, size.y - card.size.y - 12 * k)
			continue
		var middle: Vector3 = Yard.SQUADS[i]
		var corners := PackedVector2Array()
		for c in [Vector3(-HALF.x, 0, -HALF.y), Vector3(HALF.x, 0, -HALF.y), Vector3(HALF.x, 0, HALF.y), Vector3(-HALF.x, 0, HALF.y)]:
			corners.append(_stage.project(middle + c))
		var top: float = _stage.project(middle + Vector3(0, Guest.HEIGHT, -0.5)).y
		var plate: Control = card.get_meta("plate")
		var left := maxf(corners[3].x, 8 * k)
		plate.size = Vector2(corners[2].x - left, 0)
		card.position = Vector2(left, top)
		card.size = Vector2(plate.size.x, corners[3].y - top + plate.size.y + 8 * k)
		plate.position = Vector2(0, corners[3].y - top + 8 * k)
		for j in 4:
			corners[j] -= card.position
		card.set_meta("corners", corners)
		card.queue_redraw()


func _lane(data: Dictionary, index: int) -> void:
	var roster: Node = data.roster
	var squad: Dictionary = roster.squads[index]
	var color: Color = hud._squad_color(index)
	var lane := Control.new()
	lane.name = "SquadCard_" + str(squad.id)
	lane.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	lane.draw.connect(_draw_mark.bind(lane, str(squad.id)))
	lane.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_choose(str(squad.id)))
	lane.set_drag_forwarding(Callable(), func(_at, drop): return drop is Dictionary and drop.has("leader") and _can_change(data), func(_at, drop): set_leader(roster, str(squad.id), drop.leader))
	list.add_child(lane)
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_theme_stylebox_override("panel", Style.flat(Color(0.1, 0.06, 0.03, 0.78), 6 * k))
	lane.set_meta("plate", plate)
	lane.add_child(plate)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(row)
	var flag := Control.new()
	flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flag.custom_minimum_size = Vector2(30, 42) * k
	flag.draw.connect(_draw_flag.bind(flag, str(index + 1), color))
	row.add_child(flag)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", roundi(2 * k))
	row.add_child(column)
	var leader: String = roster.leader_name(squad)
	var note := str(data.notes.get(squad.elite_id, "")) if leader != "" else ""
	var where := "%s   ·   %s" % [squad.name, DefensePosts3D.name_of(DefensePosts3D.post_of_squad(squad))]
	if data.night and not leader.is_empty() and note.is_empty():
		where += "   ·   " + leader
	Kit.label(column, where, "Small", true)
	if note != "":
		Kit.label(column, "부대장 %s · %s" % [leader, note], "Accent", true)
	if not data.night:
		leader_picker(roster, squad, column)


## 고른 부대는 흰 선을 따라 금빛으로 두른다.
func _draw_mark(card: Control, id: String) -> void:
	var corners: PackedVector2Array = card.get_meta("corners", PackedVector2Array())
	if id != chosen or corners.is_empty():
		return
	card.draw_colored_polygon(corners, Color(Style.TORCH, 0.16))
	corners.append(corners[0])
	card.draw_polyline(corners, Style.TORCH, maxf(2.0, 3 * k), true)


func _draw_flag(node: Control, number: String, color: Color) -> void:
	var w := node.size.x
	var h := minf(node.size.y, 52 * k)
	node.draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(w / 2, h - 11 * k), Vector2(0, h)]), color)
	node.draw_string(Style.head(), Vector2(0, 26 * k), number, HORIZONTAL_ALIGNMENT_CENTER, w, roundi(20 * k), Style.DARK_TEXT)


func _choose(id: String) -> void:
	if chosen == id or _last.is_empty():
		return
	chosen = id
	for lane in list.get_children():
		lane.queue_redraw()
	_fill_detail(_last[0])
	fit.call_deferred()


func _fill_detail(data: Dictionary) -> void:
	Kit.clear(_detail)
	var roster: Node = data.roster
	var head := HBoxContainer.new()
	_detail.add_child(head)
	var squad: Dictionary = roster.get_squad(chosen)
	Kit.label(head, str(squad.get("name", "부대 없음")), "Title", true)
	var detail := Button.new()
	detail.name = "SquadDetails"
	detail.text = "요약" if _expanded else "상세"
	detail.tooltip_text = "병력 정원, 감시탑 배치와 대기 인원"
	detail.focus_mode = Control.FOCUS_NONE
	detail.pressed.connect(func():
		_expanded = not _expanded
		_fill_detail(data)
		_fill_side(data)
		fit.call_deferred())
	head.add_child(detail)
	_numbers.visible = not _expanded
	summary.visible = _expanded
	var plan := Button.new()
	plan.text = "작전판"
	plan.tooltip_text = "방어 진지를 바꾸는 작전판 (O)"
	plan.focus_mode = Control.FOCUS_NONE
	plan.pressed.connect(func():
		hud.toggle_squad_window()
		hud.toggle_operations_board())
	head.add_child(plan)
	Kit.close_button(head, "U", hud.toggle_squad_window)
	if squad.is_empty():
		Kit.label(_detail, "훈련장 레벨만큼 일반병이 %d명씩 부대로 모입니다." % roster.squad_size(), "", true)
	else:
		var out := "병사 %d / %d, %s" % [squad.soldiers, roster.squad_size(), DefensePosts3D.name_of(DefensePosts3D.post_of_squad(squad))]
		if data.night:
			out += ", 출전 %d명" % roster.get_actors(squad.id).size()
		Kit.label(_detail, out, "Small")
		if roster.leader_name(squad) != "":
			var bonus: Dictionary = roster.leader_bonus(squad)
			Kit.label(_detail, "부대장 효과: 병사 체력 +%d%%, 공격 +%d" % [roundi((float(bonus.hp_mult) - 1.0) * 100.0), int(bonus.attack)], "Good", true)
			var tactic: String = SquadTactics3D.describe(roster._elite_data(squad.elite_id))
			Kit.label(_detail, ("지상에 합류하면: " if data.notes.has(squad.elite_id) else "") + tactic, "", true)
		else:
			Kit.label(_detail, "부대장을 세우면 병사가 강해집니다.", "", true)
		if data.night:
			var orders := HBoxContainer.new()
			_detail.add_child(orders)
			for order in [["집결", false], ["퇴각", true]]:
				var b := Button.new()
				b.text = order[0]
				b.focus_mode = Control.FOCUS_NONE
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.pressed.connect(roster.command_squad.bind(squad.id, order[1]))
				orders.add_child(b)
	if _expanded:
		Kit.label(_detail, "훈련장 Lv.%d   ·   부대 %d/%d   ·   부대당 %d명" % [TrainingGround3D.level_of(TrainingGround3D.find(get_tree())), roster.squads.size(), TrainingGround3D.MAX_SQUADS, roster.squad_size()], "Small", true)


func _fill_side(data: Dictionary) -> void:
	Kit.clear(side)
	var names := func(people: Array) -> String: return ", ".join(people.map(func(m): return m.display_name)) if not people.is_empty() else "없음"
	var elite_names := Kit.label(side, "정예  " + names.call(data.elites), "Small", true)
	elite_names.name = "EliteRoster"
	elite_names.visible = _expanded
	var bench_names := Kit.label(side, "대기  " + names.call(data.bench), "Small", true)
	bench_names.name = "BenchRoster"
	bench_names.visible = _expanded and not data.bench.is_empty()
	if not data.bench.is_empty():
		Kit.label(side, "대기 용병 %d" % data.bench.size(), "Head")
		for m in data.bench:
			_merc(data, m)
	Kit.label(side, "개별 출전 정예", "Head")
	for m in data.elites:
		_merc(data, m)
	if _expanded:
		Kit.label(side, "성벽 수비대는 부대, 정예와 따로 움직입니다.", "Small", true)


func _merc(data: Dictionary, m: MercenaryData) -> void:
	var card := PanelContainer.new()
	side.add_child(card)
	var face := Style.portrait(Kit.look_of(get_tree(), m.id))
	if _can_change(data):
		card.mouse_default_cursor_shape = Control.CURSOR_DRAG
		card.tooltip_text = "왼쪽 부대로 끌어다 놓으면 부대장이 됩니다"
		card.set_drag_forwarding(func(_at):
			var ghost := Kit.picture(Control.new(), face, Vector2.ONE * 64 * k)
			var held := ghost.get_parent() as Control
			ghost.position = -Vector2.ONE * 32 * k
			ghost.size = Vector2.ONE * 64 * k
			card.set_drag_preview(held)
			return {"leader": m.id}, Callable(), Callable())
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	Kit.picture(row, face, Vector2.ONE * 50 * k)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	Kit.label(column, m.display_name)
	Kit.label(column, "%s %s, 레벨 %d" % [MercCandidates.GRADE_NAMES.get(str(m.get_meta("grade", "common")), "일반"), m.get_class_name_ko(), m.level], "Small")
	Kit.label(column, str(data.notes.get(m.id, "")), "Small", true)


func _can_change(data: Dictionary) -> bool:
	return not data.night and not data.fighting


func set_leader(roster: Node, squad_id: String, merc_id: String) -> void:
	if hud._reforming_after_battle(roster) or GameTime.get_phase() != GameTime.Phase.DAY:
		return
	if merc_id == "":
		roster.clear_elite(squad_id)
	else:
		roster.assign_elite(squad_id, merc_id)
	chosen = squad_id
	hud._squad_key = ""
	hud._refresh_squads()


func leader_picker(roster: Node, squad: Dictionary, parent: Node) -> void:
	var pick := OptionButton.new()
	pick.name = "LeaderPick"
	pick.focus_mode = Control.FOCUS_NONE
	pick.fit_to_longest_item = false
	pick.clip_text = true
	pick.custom_minimum_size.x = 150 * k
	pick.add_item("부대장 없음")
	pick.set_item_metadata(0, "")
	var choices: Array = roster.available_elites()
	var current: MercenaryData = MercenaryRoster.get_mercenary(squad.elite_id) if squad.elite_id != "" else null
	if current != null:
		choices.push_front(current)
	for m in choices:
		pick.add_item("%s (%s, %s%s)" % [m.display_name, MercCandidates.GRADE_NAMES.get(str(m.get_meta("grade", "common")), "일반"), m.get_class_name_ko(), {"elite": ", 정예", "bench": ", 대기"}.get(roster.role_of(m.id), "")])
		pick.set_item_metadata(pick.item_count - 1, m.id)
		if m == current:
			pick.select(pick.item_count - 1)
	pick.disabled = choices.is_empty() or hud._reforming_after_battle(roster)
	pick.tooltip_text = "부대장을 세우면 부대 병사가 강해집니다. 등급이 높을수록 더 강해집니다.\n정예를 세우면 대기 용병이 정예 자리로 올라갑니다." if not choices.is_empty() else "넣을 용병이 없습니다"
	if hud._reforming_after_battle(roster):
		pick.tooltip_text = "남은 적을 물리친 뒤 바꿀 수 있습니다"
	parent.add_child(pick)
	pick.item_selected.connect(func(index: int): set_leader(roster, str(squad.id), pick.get_item_metadata(index)))
