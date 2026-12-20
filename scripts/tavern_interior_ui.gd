extends Control
class_name TavernInteriorUI

## 주점 내부(2026-11-20, 사용자: "주점 누르면 주점 내부 화면으로 바뀌고, 바에 앉아 있는 용병이나 테이블 용병,
## 해당 캐릭터를 누르면 캐릭터 정보 UI가 나오면서 스탯·스킬·외형을 볼 수 있게").
## - 배경: Blender 저폴리 주점 단면을 게임과 같은 38도 정사영으로 640x360 렌더(D:/game-art/pipeline/build_tavern_interior.py).
##   자리 좌표(seats.json)는 같은 렌더에서 투영해 둔 값이라 그림의 의자 위치와 맞다.
## - 오늘의 후보(MercCandidates.today)가 바 앞·테이블 옆 자리에 선다(자리는 날짜로 섞여 하루 동안 고정).
##   앉은 자세 그림(assets/production/ai_mercs/sit/<외형>.png, 가로 프레임 띠)이 있으면 그것을 쓰고, 없으면 대기 자세.
## - 캐릭터를 누르면 오른쪽 정보 창: 큰 외형, 이름·등급·직업, 체력·공격·사거리, 등급 스킬, 비용, 고용.
##   고용은 기존 고용 게시판(TavernRecruitmentUI.hire_candidate)과 같은 경로를 쓴다. 고용한 용병은 주점을 떠난다.
## - 낮에는 주점에 있는 동안 시간이 멈춘다. Esc·나가기로 마을로 돌아간다.

const GROUP := "tavern_interior_ui"
const BG := preload("res://assets/production/tavern_interior/tavern_interior.png")
const SEATS_PATH := "res://assets/production/tavern_interior/seats.json"
const SIT_DIR := "res://assets/production/ai_mercs/sit/"
## 주점 자세(2026-11-20, 사용자: "정면만 보지 말고 바텐더 쪽도 보고, 다리 꼬고 턱 괴고, 마시고 먹고, 마주 보고 얘기").
## <외형>_<자세>.png(2프레임 띠). 옆모습 자세(drink·eat·talk)는 오른쪽을 보고 그려져 있어 왼쪽을 볼 땐 좌우 반전.
const POSE_DIR := "res://assets/production/ai_mercs/tavern/"
const SIDE_POSES := ["drink", "eat", "talk"]
## 2026-11-23 진짜 동작 그림(PixelLab animate-with-text-v3): 이 칸 수 이상이면 한 번 재생 → 첫 칸에서 쉬기.
const MOTION_MIN_FRAMES := 4
const MOTION_FPS := 7.0
const MOTION_REST_MIN := 1.5
const MOTION_REST_MAX := 4.0
## 자리 종류별로 할 수 있는 행동(같은 테이블에 둘이 앉으면 서로 보며 이야기한다)
const BAR_ACTS := ["back", "back", "drink", "chin", "talk"]
const TABLE_ACTS := ["drink", "eat", "chin"]
## 바텐더(주점 주인, PixelLab 상점 NPC 후보 8번). 바 뒤에 서고 카운터 아래는 가려진다.
const BARKEEPER := preload("res://assets/production/tavern_interior/barkeeper.png")
## 시트 한 칸(88px) 안에서 캐릭터 몸이 차지하는 대략의 높이(px). 사람 키(1.8m) 화면 높이에 맞춰 배율을 정한다.
const BODY_PX := 56.0
const INK := Color("#f3ebd7")
## 주점 등불·벽난로 빛에 맞춘 따뜻한 색(용병 그림에 곱한다)
const WARM := Color(1.0, 0.86, 0.68)
## 캐릭터 그림 배율(배경 픽셀 기준). 배경 도트가 캐릭터 시트의 약 2배 굵다.
const CHAR_SCALE := 1.0
const GOLD := Color(0.93, 0.76, 0.36)
const SKILL_TEXT := {
	"pierce": "일직선으로 %d명을 꿰뚫는다 (공격력 ×%.1f)",
	"multi": "가까운 적 %d명에게 동시에 쏜다 (공격력 ×%.1f)",
	"rain": "적이 가장 몰린 곳에 반경 %.0f 범위 공격 (공격력 ×%.1f)",
	"single": "한 명에게 큰 피해 (공격력 ×%.1f)",
	"chain": "번개가 적 %d명에게 튄다 (공격력 ×%.1f)",
	"nova": "반경 %.0f 피해와 둔화 (공격력 ×%.1f)",
	"meteor": "반경 %.0f 큰 범위 피해 (공격력 ×%.1f)",
}

var _bar: HBoxContainer
var _bg: TextureRect
var _stage: Control
var _panel: PanelContainer
var _portrait: TextureRect
var _title: Label
var _stats: RichTextLabel
var _hire: Button
var _note: Label
var _status: Label
var _seats: Array = []
var _keeper_spot := {}
var _keeper: Control
var _person_h := 0.25
var _chars := {}  # id -> Control
var _selected := ""
var _saved_scale := -1.0
var _bob := 0.0


static func find(tree: SceneTree) -> TavernInteriorUI:
	return tree.get_first_node_in_group(GROUP) as TavernInteriorUI


## 주점 내부를 연다. 없으면 고용 게시판 옆(같은 HUD)에 만든다.
static func open_in(tree: SceneTree) -> TavernInteriorUI:
	var ui := find(tree)
	if ui == null:
		ui = TavernInteriorUI.new()
		ui.name = "TavernInteriorUI"
		var board := tree.get_first_node_in_group("recruitment_ui")
		var host: Node = board.get_parent() if board != null else tree.current_scene
		host.add_child(ui)
	ui.open()
	return ui


func _ready() -> void:
	add_to_group(GROUP)
	theme = preload("res://scripts/command_theme.gd").create()
	z_index = 60
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SEATS_PATH))
	_seats = info.get("seats", [])
	_person_h = float(info.get("person_height", 0.25))
	_keeper_spot = info.get("barkeeper", {})
	var shade := ColorRect.new()
	shade.color = Color(0.045, 0.04, 0.035, 0.68)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_bg = TextureRect.new()
	var ambience := ShaderMaterial.new()
	ambience.shader = preload("res://shaders/interior_ambience.gdshader")
	_bg.material = ambience
	_bg.texture = BG
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	add_child(_bg)
	_keeper = Control.new()
	_keeper.name = "Barkeeper"
	_keeper.clip_contents = true
	_keeper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_keeper)
	var keeper_sprite := TextureRect.new()
	keeper_sprite.name = "Sprite"
	keeper_sprite.texture = BARKEEPER
	keeper_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	keeper_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	keeper_sprite.stretch_mode = TextureRect.STRETCH_SCALE
	keeper_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keeper_sprite.modulate = Color(1.0, 0.86, 0.68)
	_keeper.add_child(keeper_sprite)
	_stage = Control.new()
	_stage.name = "Stage"
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_stage)
	# 위 띠: 제목 · 상태 · 고용 게시판 · 나가기
	var bar := HBoxContainer.new()
	_bar = bar
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 16
	bar.offset_right = -16
	bar.offset_top = 10
	bar.add_theme_constant_override("separation", 12)
	add_child(bar)
	var heading := Label.new()
	heading.text = "주점"
	heading.add_theme_font_size_override("font_size", 26)
	heading.add_theme_color_override("font_outline_color", Color.BLACK)
	heading.add_theme_constant_override("outline_size", 6)
	bar.add_child(heading)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.add_theme_color_override("font_color", GOLD)
	_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_status.add_theme_constant_override("outline_size", 5)
	bar.add_child(_status)
	var list := Button.new()
	list.name = "BoardButton"
	list.text = "고용 게시판"
	list.focus_mode = Control.FOCUS_NONE
	list.pressed.connect(_open_board)
	bar.add_child(list)
	var leave := Button.new()
	leave.name = "LeaveButton"
	leave.text = "나가기  [Esc]"
	leave.focus_mode = Control.FOCUS_NONE
	leave.pressed.connect(close)
	bar.add_child(leave)
	_note = Label.new()
	_note.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_note.offset_top = -40
	_note.offset_left = 16
	_note.add_theme_color_override("font_outline_color", Color.BLACK)
	_note.add_theme_constant_override("outline_size", 5)
	add_child(_note)
	_build_panel()
	resized.connect(_layout)


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "MercInfo"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -400
	_panel.offset_right = -16
	_panel.offset_top = 60
	_panel.offset_bottom = -52
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.08, 0.07, 0.93)
	style.border_color = Color("#998157")
	style.set_border_width_all(2)
	style.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	var close_row := HBoxContainer.new()
	box.add_child(close_row)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 22)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	close_row.add_child(_title)
	var x := Button.new()
	x.text = "×"
	x.focus_mode = Control.FOCUS_NONE
	x.pressed.connect(func(): select(""))
	close_row.add_child(x)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(0, 150)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	box.add_child(_portrait)
	_stats = RichTextLabel.new()
	_stats.bbcode_enabled = true
	_stats.fit_content = true
	_stats.scroll_active = false
	_stats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats.add_theme_font_size_override("normal_font_size", 14)
	box.add_child(_stats)
	_hire = Button.new()
	_hire.name = "HireButton"
	_hire.custom_minimum_size = Vector2(0, 44)
	_hire.focus_mode = Control.FOCUS_NONE
	_hire.pressed.connect(func(): hire(_selected))
	box.add_child(_hire)
	_panel.visible = false


# ── 열고 닫기 ────────────────────────────────────────────────

func open() -> void:
	visible = true
	_selected = ""
	_note.text = "용병을 눌러 능력치와 스킬을 보세요."
	var time := _time()
	if time != null and time.get_phase() != time.Phase.NIGHT:
		_saved_scale = time.get_time_scale()
		time.set_time_scale(0.0)
	refresh()


func close() -> void:
	if not visible:
		return
	visible = false
	var time := _time()
	if _saved_scale >= 0.0 and time != null:
		time.set_time_scale(_saved_scale)
	_saved_scale = -1.0


func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _selected != "":
			select("")
		else:
			close()
		get_viewport().set_input_as_handled()


func _open_board() -> void:
	var board := get_tree().get_first_node_in_group("recruitment_ui")
	if board != null:
		close()
		board.open()


func _process(delta: float) -> void:
	if not visible:
		return
	# 숨 쉬는 듯한 작은 움직임(앉은 자세 그림이 있으면 그 프레임을 넘긴다).
	_bob += delta
	for id in _chars:
		var c: Control = _chars[id]
		var frames: int = c.get_meta("frames", 1)
		var sprite := c.get_node("Sprite") as TextureRect
		var phase := float(c.get_meta("phase", 0.0))
		if frames >= MOTION_MIN_FRAMES:
			# 2026-11-23 진짜 동작(PixelLab, 마시기·이야기): 한 번 재생하고 첫 칸에서 잠깐 쉬었다가 다시.
			var atlas := sprite.texture as AtlasTexture
			var cell: float = atlas.region.size.x
			var play := float(frames) / MOTION_FPS
			var rest := MOTION_REST_MIN + (MOTION_REST_MAX - MOTION_REST_MIN) * (0.5 + 0.5 * sin(phase * 3.7))
			var t := fmod(_bob + phase * 2.0, play + rest)
			atlas.region.position.x = cell * (mini(int(t * MOTION_FPS), frames - 1) if t < play else 0)
			sprite.position.y = 0.0
		else:
			# 움직임 그림이 없는 자세(뒷모습·턱 괴기 등): 숨 쉬듯 천천히 들썩인다.
			if frames > 1:
				var atlas2 := sprite.texture as AtlasTexture
				atlas2.region.position.x = 0.0
			sprite.position.y = -1.2 * absf(sin(_bob * 1.6 + phase))


# ── 자리 · 캐릭터 ─────────────────────────────────────────────

## 배경 그림이 화면에서 차지하는 사각형(가로세로비 유지, 가운데).
func bg_rect() -> Rect2:
	var tex_size := BG.get_size()
	var s := minf(2.0, minf(size.x / tex_size.x, size.y / tex_size.y))
	var draw := tex_size * s
	return Rect2((size - draw) * 0.5, draw)


## 오늘 후보 → 자리 번호. 날짜(와 게임 시드)로 섞어 하루 동안 고정. 바 자리를 먼저 채운다.
func seat_plan(candidates: Array) -> Dictionary:
	var order: Array = []
	for i in _seats.size():
		order.append(i)
	var rng := RandomNumberGenerator.new()
	var day: int = _time().get_day_number() if _time() != null else 1
	rng.seed = 7727 * day + 104729 * MercCandidates.game_seed
	var bar := order.filter(func(i): return _seats[i].kind == "bar")
	var table := order.filter(func(i): return _seats[i].kind != "bar")
	_shuffle(bar, rng)
	_shuffle(table, rng)
	var mixed: Array = []
	# 바 둘, 테이블 하나 순으로 번갈아(바만 가득 차지 않게)
	while not bar.is_empty() or not table.is_empty():
		for k in 2:
			if not bar.is_empty():
				mixed.append(bar.pop_front())
		if not table.is_empty():
			mixed.append(table.pop_front())
	var plan := {}
	for i in mini(candidates.size(), mixed.size()):
		plan[str(candidates[i].id)] = mixed[i]
	return plan


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t


func _candidates() -> Array:
	var roster := get_node_or_null("/root/MercenaryRoster")
	return MercCandidates.today(get_tree()).filter(func(c): return roster == null or roster.get_mercenary(str(c.id)) == null)


func refresh() -> void:
	var roster := get_node_or_null("/root/MercenaryRoster")
	var inn := get_node_or_null("/root/InnCapacity")
	var res := get_node_or_null("/root/VillageResources")
	var time := _time()
	_status.text = "%d일차  ·  용병 %d / %d  ·  골드 %d" % [time.get_day_number() if time != null else 1,
		roster.get_count() if roster != null else 0, inn.get_mercenary_capacity() if inn != null else 0,
		res.get_amount("gold") if res != null else 0]
	for c in _stage.get_children():
		_stage.remove_child(c)
		c.queue_free()
	_chars.clear()
	var candidates := _candidates()
	var plan := seat_plan(candidates)
	# 화면 위쪽(뒤) 자리부터 그려 앞사람이 뒷사람을 가리게 한다.
	candidates.sort_custom(func(a, b): return float(_seats[plan.get(str(a.id), 0)].y) < float(_seats[plan.get(str(b.id), 0)].y))
	for c in candidates:
		if not plan.has(str(c.id)):
			continue
		_add_character(c, _seats[plan[str(c.id)]], act_for(c, plan[str(c.id)], plan))
	if candidates.is_empty():
		_note.text = "오늘은 주점에 남은 용병이 없습니다. 내일 아침 새 용병이 찾아옵니다."
	_layout()
	if _selected != "" and not _chars.has(_selected):
		select("")
	elif _selected != "":
		_show_info(_selected)


## 이 자리의 짝(같은 테이블 반대편, 바는 바로 옆 자리). 없으면 -1.
func _partner_seat(index: int) -> int:
	var seat: Dictionary = _seats[index]
	var best := -1
	var best_d := INF
	for j in _seats.size():
		if j == index or _seats[j].kind != seat.kind:
			continue
		var d := Vector2(float(_seats[j].x) - float(seat.x), (float(_seats[j].y) - float(seat.y)) * 3.0).length()
		if d < best_d:
			best_d = d
			best = j
	# 테이블 짝은 같은 테이블(가까운 거리)만
	return best if best_d < 0.16 else -1


## 오늘 이 용병이 하는 행동: {"pose": 자세, "flip": 왼쪽을 보는지}. 날짜·용병으로 정해져 하루 동안 같다.
func act_for(c: Dictionary, index: int, plan: Dictionary) -> Dictionary:
	var seat: Dictionary = _seats[index]
	var rng := RandomNumberGenerator.new()
	var day: int = _time().get_day_number() if _time() != null else 1
	rng.seed = hash([str(c.id), day, MercCandidates.game_seed])
	var partner := _partner_seat(index)
	var partner_here := partner >= 0 and plan.values().has(partner)
	var pose: String
	if seat.kind == "bar":
		pose = BAR_ACTS[rng.randi() % BAR_ACTS.size()]
		if pose == "talk" and not partner_here:
			pose = "drink"
	else:
		# 같은 테이블에 둘이면 대개 마주 보고 이야기한다
		pose = "talk" if partner_here and rng.randf() < 0.65 else TABLE_ACTS[rng.randi() % TABLE_ACTS.size()]
	var flip := false
	if pose in SIDE_POSES:
		var toward: float
		if partner_here and (pose == "talk" or seat.kind != "bar"):
			toward = float(_seats[partner].x)
		elif seat.kind == "bar":
			toward = float(_keeper_spot.get("x", 0.6))
		else:
			toward = float(_seats[partner].x) if partner >= 0 else 0.5
		flip = toward < float(seat.x)
	if not ResourceLoader.exists(POSE_DIR + "%s_%s.png" % [str(c.look), pose]):
		pose = "sit"
		flip = false
	return {"pose": pose, "flip": flip}


func _add_character(c: Dictionary, seat: Dictionary, act := {"pose": "sit", "flip": false}) -> void:
	var node := Control.new()
	node.name = "Merc_" + str(c.id)
	node.set_meta("candidate", c)
	node.set_meta("seat", seat)
	node.set_meta("phase", randf() * TAU)
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.tooltip_text = ""
	var sprite := TextureRect.new()
	sprite.name = "Sprite"
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_SCALE
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := str(c.look)
	var atlas := AtlasTexture.new()
	var sit_path := SIT_DIR + look + ".png"
	if str(act.get("pose", "sit")) != "sit":
		sit_path = POSE_DIR + "%s_%s.png" % [look, str(act.pose)]
	sprite.flip_h = bool(act.get("flip", false))
	node.set_meta("act", act)
	if ResourceLoader.exists(sit_path):
		atlas.atlas = load(sit_path)
		var h: float = atlas.atlas.get_height()
		atlas.region = Rect2(0, 0, h, h)
		node.set_meta("frames", int(atlas.atlas.get_width() / h))
		node.set_meta("bottom", TownNpcs3D._bottom_margin(atlas.atlas))
	else:
		atlas.atlas = load(MercSprite3D.sheet_path(look))
		atlas.region = Rect2(0, 0, MercSprite3D.cell_of(atlas.atlas), MercSprite3D.cell_of(atlas.atlas))
		node.set_meta("frames", 1)
	sprite.texture = atlas
	# 발밑 그림자(바닥에 붙어 보이게) — 그림보다 먼저 그린다
	var shadow := Panel.new()
	shadow.name = "Shadow"
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.04, 0.02, 0.45)
	sb.set_corner_radius_all(64)
	shadow.add_theme_stylebox_override("panel", sb)
	node.add_child(shadow)
	sprite.modulate = WARM
	node.add_child(sprite)
	var tag := Label.new()
	tag.name = "Tag"
	tag.text = str(c.name)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_font_size_override("font_size", 14)
	tag.add_theme_color_override("font_color", Color(str(MercCandidates.GRADE_COLORS.get(str(c.grade), "c9c2b0"))))
	tag.add_theme_color_override("font_outline_color", Color.BLACK)
	tag.add_theme_constant_override("outline_size", 5)
	node.add_child(tag)
	node.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			select(str(c.id)))
	node.mouse_entered.connect(func(): sprite.modulate = Color(1.2, 1.1, 0.95))
	node.mouse_exited.connect(func(): sprite.modulate = WARM)
	_stage.add_child(node)
	_chars[str(c.id)] = node


func _layout() -> void:
	var r := bg_rect()
	_bg.position = r.position
	_bg.size = r.size
	_bar.offset_left = r.position.x + 12
	_bar.offset_right = r.end.x - size.x - 12
	_bar.offset_top = maxf(4, r.position.y - 44)
	_note.offset_left = r.position.x + 12
	_note.offset_top = minf(-36, r.end.y - size.y + 2)
	_panel.offset_right = r.end.x - size.x - 8
	_panel.offset_left = _panel.offset_right - minf(370, r.size.x - 16)
	_panel.offset_top = r.position.y + 40
	_panel.offset_bottom = r.end.y - size.y - 10
	# 2026-11-20 사용자: "따로 논다" → 용병 그림 1픽셀 = 배경 그림 1픽셀(같은 픽셀 크기), 위치도 배경 픽셀 격자에 맞춘다.
	var px := r.size.y / float(BG.get_height())
	# 2026-11-20 사용자: "캐릭터만 고화질" → 배경 도트·가구가 캐릭터의 약 2배 굵어서 캐릭터 1px = 배경 2px(정수 배율).
	# 1배일 땐 바에 앉은 용병 머리가 바 윗면에 겨우 닿아 아이처럼 보였다.
	var kp := px * CHAR_SCALE
	_layout_keeper(r, px, kp)
	for id in _chars:
		var node: Control = _chars[id]
		var seat: Dictionary = node.get_meta("seat")
		var feet := r.position + (Vector2(float(seat.x), float(seat.y)) * BG.get_size()).round() * px
		var sprite := node.get_node("Sprite") as TextureRect
		var cell: float = (sprite.texture as AtlasTexture).region.size.y
		var draw := cell * kp
		# 앉은 자세 그림(의자 포함)은 그림 아래 투명 여백만큼, 서 있는 시트는 시트 발 여백만큼 내린다.
		var margin: float = float(node.get_meta("bottom", 0.0)) if int(node.get_meta("frames", 1)) > 1 else MercSprite3D.FEET_OFFSET
		node.position = feet - Vector2(draw * 0.5, draw - margin * kp)
		node.size = Vector2(draw, draw)
		sprite.size = Vector2(draw, draw)
		var shadow := node.get_node("Shadow") as Panel
		shadow.size = Vector2(draw * 0.55, draw * 0.14)
		shadow.position = Vector2(draw * 0.225, draw - margin * kp - shadow.size.y * 0.6)
		var tag := node.get_node("Tag") as Label
		tag.size = Vector2(draw, 20)
		tag.position = Vector2(0, draw * 0.1)


## 바텐더: 발은 바 뒤 바닥, 카운터 윗면 앞 모서리 아래는 잘라 낸다(카운터에 가려진 것처럼).
func _layout_keeper(r: Rect2, px: float, kp: float) -> void:
	_keeper.visible = not _keeper_spot.is_empty()
	if not _keeper.visible:
		return
	var draw := BARKEEPER.get_size() * kp
	var feet := r.position + (Vector2(float(_keeper_spot.x), float(_keeper_spot.y)) * BG.get_size()).round() * px
	var counter := r.position.y + float(_keeper_spot.counter_y) * r.size.y
	var top := feet.y - (BARKEEPER.get_height() - TownNpcs3D._bottom_margin(BARKEEPER)) * kp
	_keeper.position = Vector2(feet.x - draw.x * 0.5, top)
	_keeper.size = Vector2(draw.x, maxf(0.0, counter - top))
	var sprite := _keeper.get_node("Sprite") as TextureRect
	sprite.position = Vector2.ZERO
	sprite.size = draw


# ── 정보 창 ─────────────────────────────────────────────────

func select(id: String) -> void:
	_selected = id
	_panel.visible = id != ""
	for key in _chars:
		(_chars[key].get_node("Tag") as Label).add_theme_font_size_override("font_size", 17 if key == id else 14)
	if id != "":
		_show_info(id)


func _candidate(id: String) -> Dictionary:
	for c in MercCandidates.today(get_tree()):
		if str(c.id) == id:
			return c
	return {}


## 직업 설명(정보 창 첫 줄)
const CLASS_DESC := {
	MercenaryData.MercClass.SWORDSMAN: "근접 전사. 방어선 앞에서 적을 막아 세우고 정면으로 싸운다.",
	MercenaryData.MercClass.ARCHER: "원거리 사수. 멀리서 화살을 쏘고, 감시탑에 올리면 더 멀리 쏜다.",
	MercenaryData.MercClass.MAGE: "원거리 마법사. 마력탄으로 공격하고, 감시탑에서 범위 마법을 쓴다.",
	MercenaryData.MercClass.WARRIOR: "근접 전사. 도끼로 느리지만 크게 친다. 체력이 높다.",
	MercenaryData.MercClass.LANCER: "근접 창병. 긴 창으로 방어선을 지킨다. 체력이 조금 높다.",
	MercenaryData.MercClass.ROGUE: "근접 도적. 체력은 낮지만 빠르게 연달아 찌른다.",
	MercenaryData.MercClass.HEALER: "후방 힐러. 사거리 안에서 가장 많이 다친 아군을 치료한다. 다친 아군이 없으면 약한 마력탄을 쏜다.",
}


## 정보 창 내용(테스트에서도 읽는다). 직업·등급 → 능력치 → 스킬 → 부대장 효과 → 비용 순.
func info_text(c: Dictionary) -> String:
	var merc_class := int(c.get("merc_class", MercenaryData.MercClass.SWORDSMAN))
	var grade := str(c.grade)
	var ranged := MercenaryData.class_is_ranged(merc_class)
	var shooter := MercenaryData.class_is_shooter(merc_class)
	var gold := "#eac46a"
	var dim := "#9aa39a"
	var lines: Array[String] = []
	lines.append("[font_size=18][color=#%s]%s[/color]  %s[/font_size]" % [MercCandidates.GRADE_COLORS.get(grade, "c9c2b0"), MercCandidates.GRADE_NAMES.get(grade, grade), MercenaryData.CLASS_NAMES_KO.get(merc_class, "검사")])
	lines.append("[color=%s]%s[/color]" % [dim, CLASS_DESC.get(merc_class, "")])
	lines.append("")
	lines.append("[color=%s]능력치[/color]" % gold)
	lines.append("체력  %d" % int(c.max_hp))
	lines.append("공격력  %d" % int(c.attack_damage))
	var proto := MercenaryData.new("", "", merc_class)
	lines.append("공격 간격  %.1f초" % proto.attack_interval)
	lines.append("사거리  %s" % ("원거리 %.0f" % RangedSkills3D.range_for(merc_class) if ranged else "근접"))
	lines.append("감시탑  %s" % ("올릴 수 있음 (사거리 %.0f)" % RangedSkills3D.TOWER_RANGE if shooter else "올릴 수 없음"))
	lines.append("")
	lines.append("[color=%s]스킬[/color]" % gold)
	var skill: Dictionary = RangedSkills3D.skill_of(merc_class, grade)
	var look := str(c.get("look", ""))
	var element := ElementSkills3D.element_of_look(look)
	var skill_rows := ElementSkills3D.describe(element, grade, look, merc_class)
	if not skill_rows.is_empty():
		if not element.is_empty():
			lines.append("%s 속성" % ElementSkills3D.ELEMENT_NAMES[element])
		for row in skill_rows:
			lines.append("[color=%s]%s[/color]" % [dim, row])
		lines.append("[color=%s]밤을 넘길 때마다 Lv+1 · %s[/color]" % [dim, "땅·감시탑에서 자동" if shooter else "지상 전투에서 자동"])
	elif not skill.is_empty():
		lines.append("%s" % skill.name)
		lines.append("[color=%s]%s[/color]" % [dim, _skill_desc(skill)])
		lines.append("[color=%s]재사용 %.0f초 · 감시탑에서 자동으로 쓴다[/color]" % [dim, float(skill.cooldown)])
	elif merc_class == MercenaryData.MercClass.HEALER:
		lines.append("치료")
		lines.append("[color=%s]공격 대신 아군 체력을 공격력 x %.1f만큼 회복[/color]" % [dim, MercenaryData.HEAL_POWER])
	elif ranged:
		lines.append("[color=%s]없음 (레어 등급부터 스킬을 쓴다)[/color]" % dim)
	else:
		lines.append("[color=%s]없음 · 근접 전투[/color]" % dim)
	lines.append("")
	var bonus: Array = SquadRoster3D.GRADE_BONUS.get(grade, SquadRoster3D.GRADE_BONUS["common"])
	lines.append("[color=%s]부대장으로 넣으면[/color]" % gold)
	lines.append("병사 체력 +%d%% · 병사 공격 +%d [color=%s](주점 레벨마다 더 오른다)[/color]" % [roundi(float(bonus[0]) * 100.0), int(bonus[1]), dim])
	lines.append("")
	lines.append("고용 비용  [color=%s]골드 %d[/color]" % [gold, int(c.cost)])
	return "\n".join(lines)


static func _skill_desc(skill: Dictionary) -> String:
	var fmt: String = SKILL_TEXT.get(str(skill.kind), "%s")
	var power := float(skill.get("power", 1.0))
	match str(skill.kind):
		"pierce", "multi", "chain":
			return fmt % [int(skill.get("count", 1)), power]
		"rain", "nova", "meteor":
			return fmt % [float(skill.get("radius", 0.0)), power]
		"single":
			return fmt % power
	return str(skill.get("name", ""))


func _show_info(id: String) -> void:
	var c := _candidate(id)
	if c.is_empty():
		select("")
		return
	_title.text = str(c.name)
	_title.add_theme_color_override("font_color", Color(str(MercCandidates.GRADE_COLORS.get(str(c.grade), "c9c2b0"))))
	var atlas := AtlasTexture.new()
	atlas.atlas = load(MercSprite3D.sheet_path(str(c.look)))
	atlas.region = Rect2(12, 4, 64, 64)
	_portrait.texture = atlas
	_stats.text = info_text(c)
	var block := hire_block(c)
	_hire.disabled = block != ""
	_hire.text = block if block != "" else "고용 · 골드 %d" % int(c.cost)


## 고용할 수 없으면 이유, 할 수 있으면 "".
func hire_block(c: Dictionary) -> String:
	var roster := get_node_or_null("/root/MercenaryRoster")
	var inn := get_node_or_null("/root/InnCapacity")
	var res := get_node_or_null("/root/VillageResources")
	if roster != null and roster.get_mercenary(str(c.id)) != null:
		return "고용됨"
	if roster != null and inn != null and roster.get_count() >= inn.get_mercenary_capacity():
		return "정원 부족 (여관을 올리세요)"
	if res != null and res.get_amount("gold") < int(c.cost):
		return "골드 부족"
	return ""


func hire(id: String) -> bool:
	var board := get_tree().get_first_node_in_group("recruitment_ui")
	if id == "" or board == null:
		return false
	var c := _candidate(id)
	var ok: bool = board.hire_candidate(id)
	_note.text = ("%s이(가) 합류했습니다." % str(c.get("name", "용병"))) if ok else hire_block(c)
	if ok:
		_selected = ""
		_panel.visible = false
	refresh()
	return ok


func _time() -> Node:
	return get_node_or_null("/root/GameTime")
