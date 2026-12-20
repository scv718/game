extends Control
class_name ShopInteriorUI

## 가게 내부(2026-11-20, 사용자: "대장간·연금술 길드·시장도 주점 형식으로. 연금술 길드는 가운데 대형 플라스크를 누르면 조합 창,
## 점원을 누르면 업그레이드나 구매. 대장간·룬 공방도 그렇게").
## - 배경: Blender 저폴리 단면 → PixelLab 픽셀아트 512x288(D:/game-art/pipeline/build_shop_interiors.py,
##   D:/game-art/mercs_ai/pixellab/gen_shop_bg.py). 점원 자리·작업대 영역은 같은 렌더에서 투영한 JSON.
## - 작업대(가운데)를 누르면 만드는 창, 점원(카운터 뒤, 상점 NPC 그림)을 누르면 업그레이드·구매 창.
##   연금술 길드: 플라스크 = 포션 제조 / 점원 = 물약 판매·길드 성장 (기존 물자 창 village_supply_ui를 그 부분만 열어 쓴다)
##   대장간: 모루 = 용병 무기·방어구 강화(Smithy3D) / 점원 = 대장간 업그레이드
##   룬 공방: 룬 제단 = 룬 새기기·합성(Runes3D) / 점원 = 업그레이드·보관 룬·룬 도감
##   주방: 스튜 솥·점원 = 요리 / 시장: 점원 = 자원 사고팔기 / 식료품점: 점원 = 식재료 사고팔기
## - 낮에는 가게 안에 있는 동안 시간이 멈춘다. Esc·나가기로 마을로 돌아간다.

const GROUP := "shop_interior_ui"
const ItemIcons := preload("res://scripts/item_icons.gd")
const DIR := "res://assets/production/shop_interiors/"
## 점원 그림: 정면을 보는 그림(2026-11-20, PixelLab rotate south-east → south). 마을 바깥 NPC는 없애고 안에만 둔다.
const KEEPER_DIR := "res://assets/production/npcs/shop_front/"
const GOLD := Color(0.93, 0.76, 0.36)
const WARM := Color(1.0, 0.9, 0.78)
## 시설 → [배경 이름, 제목, 점원 그림, 작업대 이름(없으면 ""), 작업대 설명, 점원 설명]
const SHOPS := {
	"svc_alchemy": ["alchemy", "연금술 길드", "svc_alchemy", "조합 플라스크", "포션 조합", "물약 판매 · 길드 성장"],
	"svc_smithy": ["smithy", "대장간", "svc_smithy", "모루", "무기 · 방어구 강화", "대장간 업그레이드"],
	"svc_runesmith": ["runesmith", "룬 공방", "svc_runesmith", "룬 제단", "룬 새기기 · 합성", "업그레이드 · 룬 보관함"],
	"svc_kitchen": ["kitchen", "주방", "svc_kitchen", "스튜 솥", "요리하기", "요리하기"],
	"svc_trading": ["market", "시장", "svc_trading", "", "", "자원 사고팔기"],
	"grocery": ["grocery", "식료품점", "svc_farm", "", "", "식재료 사고팔기"],
}

var kind := ""
var _bg: TextureRect
var _keeper: Control
var _keeper_sprite: TextureRect
var _keeper_tag: Label
var _station: Control
var _station_tag: Label
var _title: Label
var _status: Label
var _note: Label
var _panel: PanelContainer
var _panel_title: Label
var _body: VBoxContainer
var _info := {}
var _panel_mode := ""  # "station" / "keeper" / ""
var _saved_scale := -1.0
var _bob := 0.0
## 점원 그림 안에서 몸이 시작하는 높이(화면 px). 숨쉬기 흔들림의 기준.
var _keeper_base_y := 0.0
var _keeper_shadow: Panel
## 카운터 위로 보이는 몸 비율(머리부터 엉덩이 위까지). 나머지는 카운터 뒤에 가려진다.
const KEEPER_SHOW := 0.8
## 점원 그림 배율(배경 픽셀 기준). 배경을 512 원본 해상도로 다시 만들어(2026-11-20) 1배.
const AMBIENCE := {"kitchen": 1, "alchemy": 2, "smithy": 3, "runesmith": 4, "grocery": 5, "market": 6}
const KEEPER_SCALE := 1.0


static func find(tree: SceneTree) -> ShopInteriorUI:
	return tree.get_first_node_in_group(GROUP) as ShopInteriorUI


static func is_open(tree: SceneTree) -> bool:
	var ui := find(tree)
	return ui != null and ui.visible


static func has_shop(shop_kind: String) -> bool:
	return SHOPS.has(shop_kind) and ResourceLoader.exists(DIR + str(SHOPS[shop_kind][0]) + ".png")


## 가게 안으로 들어간다. 화면이 없으면 고용 게시판과 같은 HUD에 만든다.
static func open_in(tree: SceneTree, shop_kind: String) -> ShopInteriorUI:
	var ui := find(tree)
	if ui == null:
		ui = ShopInteriorUI.new()
		ui.name = "ShopInteriorUI"
		var board := tree.get_first_node_in_group("recruitment_ui")
		var host: Node = board.get_parent() if board != null else tree.current_scene
		host.add_child(ui)
	ui.open_shop(shop_kind)
	return ui


func _ready() -> void:
	add_to_group(GROUP)
	theme = preload("res://scripts/command_theme.gd").create()
	z_index = 60
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.04, 0.04, 0.83)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_bg = TextureRect.new()
	var ambience := ShaderMaterial.new()
	ambience.shader = preload("res://shaders/interior_ambience.gdshader")
	_bg.material = ambience
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	add_child(_bg)
	# 작업대: 그림 위 투명 영역(마우스를 올리면 금빛 테두리)
	_station = Control.new()
	_station.name = "Station"
	_station.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_station.gui_input.connect(_hot_input.bind("station"))
	_station.mouse_entered.connect(func(): _hover(_station, true))
	_station.mouse_exited.connect(func(): _hover(_station, false))
	add_child(_station)
	var ring := Panel.new()
	ring.name = "Ring"
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 0.85, 0.4, 0.08)
	sb.border_color = GOLD
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(10)
	ring.add_theme_stylebox_override("panel", sb)
	ring.visible = false
	_station.add_child(ring)
	_station_tag = _tag()
	_station.add_child(_station_tag)
	# 점원: 카운터 뒤(카운터 아래는 잘라서 가려진 것처럼)
	_keeper = Control.new()
	_keeper.name = "Keeper"
	_keeper.clip_contents = true
	_keeper.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_keeper.gui_input.connect(_hot_input.bind("keeper"))
	_keeper.mouse_entered.connect(func(): _hover(_keeper, true))
	_keeper.mouse_exited.connect(func(): _hover(_keeper, false))
	add_child(_keeper)
	# 노점처럼 카운터 뒤 자리가 없는 가게는 점원이 옆에 서므로 발밑 그림자를 깐다.
	_keeper_shadow = Panel.new()
	_keeper_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shb := StyleBoxFlat.new()
	shb.bg_color = Color(0, 0, 0, 0.35)
	shb.set_corner_radius_all(40)
	_keeper_shadow.add_theme_stylebox_override("panel", shb)
	_keeper_shadow.visible = false
	_keeper.add_child(_keeper_shadow)
	_keeper_sprite = TextureRect.new()
	_keeper_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_keeper_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_keeper_sprite.stretch_mode = TextureRect.STRETCH_SCALE
	_keeper_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keeper_sprite.modulate = WARM
	_keeper.add_child(_keeper_sprite)
	_keeper_tag = _tag()
	add_child(_keeper_tag)
	# 위 띠
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 16
	bar.offset_right = -16
	bar.offset_top = 10
	bar.add_theme_constant_override("separation", 12)
	add_child(bar)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_title.add_theme_constant_override("outline_size", 6)
	bar.add_child(_title)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.add_theme_color_override("font_color", GOLD)
	_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_status.add_theme_constant_override("outline_size", 5)
	bar.add_child(_status)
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


func _tag() -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color("#f3ebd7"))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	return l


func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "ShopPanel"
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -420
	_panel.offset_right = -16
	_panel.offset_top = 60
	_panel.offset_bottom = -52
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.08, 0.07, 0.94)
	style.border_color = Color("#998157")
	style.set_border_width_all(2)
	style.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_panel_title = Label.new()
	_panel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel_title.add_theme_font_size_override("font_size", 21)
	head.add_child(_panel_title)
	var x := Button.new()
	x.text = "×"
	x.focus_mode = Control.FOCUS_NONE
	x.pressed.connect(close_panel)
	head.add_child(x)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_panel.visible = false


# ── 열고 닫기 ────────────────────────────────────────────────

func open_shop(shop_kind: String) -> void:
	kind = shop_kind
	var def: Array = SHOPS[kind]
	(_bg.material as ShaderMaterial).set_shader_parameter("room", AMBIENCE[def[0]])
	_bg.texture = load(DIR + str(def[0]) + ".png")
	_info = JSON.parse_string(FileAccess.get_file_as_string(DIR + str(def[0]) + ".json"))
	var keeper_path := KEEPER_DIR + str(def[2]) + ".png"
	_keeper_sprite.texture = load(keeper_path) if ResourceLoader.exists(keeper_path) else null
	_title.text = str(def[1])
	_station.visible = str(def[3]) != "" and _info.has("station")
	_station_tag.text = "%s\n%s" % [def[3], def[4]]
	_keeper_tag.text = "점원\n%s" % def[5]
	_note.text = ("%s이나 점원을 눌러 보세요." % def[3]) if _station.visible else "점원을 눌러 보세요."
	visible = true
	close_panel()
	var time := _time()
	if time != null and time.get_phase() != time.Phase.NIGHT and _saved_scale < 0.0:
		_saved_scale = time.get_time_scale()
		time.set_time_scale(0.0)
	_refresh_status()
	_layout.call_deferred()


func close() -> void:
	if not visible:
		return
	visible = false
	var supply := get_tree().get_first_node_in_group("village_supply_ui")
	if supply != null and supply.visible:
		supply.close()
	var time := _time()
	if _saved_scale >= 0.0 and time != null:
		time.set_time_scale(_saved_scale)
	_saved_scale = -1.0


func close_panel() -> void:
	_panel_mode = ""
	_panel.visible = false


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		return
	var supply := get_tree().get_first_node_in_group("village_supply_ui")
	if supply != null and supply.visible:
		return  # 물자 창이 먼저 닫힌다
	if _panel.visible:
		close_panel()
	else:
		close()
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_bob += delta
	_keeper_sprite.position.y = _keeper_base_y - 1.5 * absf(sin(_bob * 1.8))


# ── 배치 ─────────────────────────────────────────────────────

func bg_rect() -> Rect2:
	if _bg.texture == null:
		return Rect2(Vector2.ZERO, size)
	var tex_size := _bg.texture.get_size()
	var s := minf(2.0, minf(size.x / tex_size.x, size.y / tex_size.y))
	var draw := tex_size * s
	return Rect2((size - draw) * 0.5, draw)


func _layout() -> void:
	if _bg.texture == null:
		return
	var r := bg_rect()
	_bg.position = r.position
	_bg.size = r.size
	var bar := _title.get_parent() as HBoxContainer
	bar.offset_left = r.position.x + 12
	bar.offset_right = r.end.x - size.x - 12
	bar.offset_top = maxf(4, r.position.y - 44)
	_note.offset_left = r.position.x + 12
	_note.offset_top = minf(-36, r.end.y - size.y + 2)
	_panel.offset_right = r.end.x - size.x - 8
	_panel.offset_left = _panel.offset_right - minf(404, r.size.x - 16)
	_panel.offset_top = r.position.y + 40
	_panel.offset_bottom = r.end.y - size.y - 10
	var px := r.size.y / float(_bg.texture.get_height())
	if _info.has("station"):
		var st: Dictionary = _info.station
		_station.position = r.position + Vector2(float(st.x), float(st.y)) * r.size - Vector2(8, 8)
		_station.size = Vector2(float(st.w), float(st.h)) * r.size + Vector2(16, 16)
		_station_tag.size = Vector2(_station.size.x + 120, 44)
		_station_tag.position = Vector2(-60, -48)
	var tex := _keeper_sprite.texture
	if tex != null and _info.has("keeper"):
		var k: Dictionary = _info.keeper
		# 가게 배경은 주점보다 가구가 약 2배 크게(도트도 2배 굵게) 그려져 있어 점원 그림 1px = 배경 2px로 그린다
		# (2026-11-20 사용자: "캐릭터만 고화질"). 정수 배율이라 도트가 고르게 커진다.
		var kp := px * KEEPER_SCALE
		var draw := tex.get_size() * kp
		# counter_y = 카운터 윗면의 뒤쪽 모서리. 점원은 그 뒤에 서서 엉덩이 위만 보인다
		# (예전엔 발 위치에 세우고 허리에서 잘라 카운터와 사이가 떠 보였다).
		var used := _keeper_used(tex)
		var body_h := used.size.y * kp
		var cx := r.position.x + float(k.x) * r.size.x
		var counter := r.position.y + float(k.counter_y) * r.size.y
		var top := counter - body_h * KEEPER_SHOW
		var bottom := counter
		# stand: 카운터 뒤 공간이 안 보이는 가게(시장 노점: 위에서 본 차양이 뒤를 덮는다)는
		# 점원을 가판대 옆 바닥(y = 발)에 온몸으로 세운다.
		var standing := bool(k.get("stand", false))
		_keeper_shadow.visible = standing
		if standing:
			bottom = r.position.y + float(k.y) * r.size.y
			top = bottom - body_h
		# 누르는 칸은 그림의 투명 여백을 빼고 몸 폭만큼(몸 가운데 = cx).
		var body_w := used.size.x * kp
		_keeper.position = Vector2(cx - body_w * 0.5, top)
		_keeper.size = Vector2(body_w, bottom - top + (4.0 * kp if standing else 0.0))
		if standing:
			_keeper_shadow.size = Vector2(body_w * 0.9, 5.0 * kp)
			_keeper_shadow.position = Vector2(body_w * 0.05, bottom - top - 2.5 * kp)
		_keeper_base_y = -used.position.y * kp
		_keeper_sprite.position = Vector2(-used.position.x * kp, _keeper_base_y)
		var feet := Vector2(cx, counter)
		_keeper_sprite.size = draw
		_keeper_tag.size = Vector2(draw.x + 160, 44)
		_keeper_tag.position = Vector2(feet.x - _keeper_tag.size.x * 0.5, top - 46)


static var _used_cache := {}


## 그림에서 불투명한 부분(몸)이 차지하는 칸.
static func _keeper_used(tex: Texture2D) -> Rect2i:
	if not _used_cache.has(tex):
		var img := tex.get_image()
		if img.is_compressed():
			img.decompress()
		_used_cache[tex] = img.get_used_rect()
	return _used_cache[tex]


func _hover(node: Control, on: bool) -> void:
	if node == _station:
		(_station.get_node("Ring") as Panel).visible = on
	else:
		_keeper_sprite.modulate = Color(1.2, 1.1, 0.95) if on else WARM


func _hot_input(event: InputEvent, which: String) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if which == "station":
			use_station()
		else:
			talk_to_keeper()


func _refresh_status() -> void:
	var res := get_node_or_null("/root/VillageResources")
	var level := ""
	match kind:
		"svc_alchemy":
			var g := AlchemyGuild3D.find(get_tree())
			level = "Lv.%d  ·  " % AlchemyGuild3D.level_of(g) if g != null else ""
		"svc_smithy":
			level = "Lv.%d  ·  " % Smithy3D.level(get_tree())
		"svc_runesmith":
			level = "Lv.%d  ·  " % Runes3D.smith_level(get_tree())
	_status.text = "%s골드 %d  ·  석재 %d" % [level, res.get_amount("gold") if res != null else 0, res.get_amount("stone") if res != null else 0]


# ── 작업대 · 점원 ────────────────────────────────────────────

## 작업대를 쓴다(가운데 플라스크·모루·제단·솥).
func use_station() -> void:
	match kind:
		"svc_alchemy":
			_open_supply("alchemy", ["제조"])
		"svc_kitchen":
			_open_supply("cooking")
		"svc_smithy":
			_show_forge()
		"svc_runesmith":
			_show_rune_altar()


## 점원에게 말을 건다(업그레이드·구매).
func talk_to_keeper() -> void:
	match kind:
		"svc_alchemy":
			_open_supply("alchemy", ["물약 판매", "길드 성장"])
		"svc_kitchen":
			_open_supply("cooking")
		"svc_trading":
			_open_supply("trade")
		"grocery":
			_open_supply("grocery")
		"svc_smithy":
			_show_smith_counter()
		"svc_runesmith":
			_show_rune_counter()


func _open_supply(section: String, modes: Array = []) -> void:
	close_panel()
	var supply := get_tree().get_first_node_in_group("village_supply_ui")
	if supply != null:
		supply.open_section(section, modes)


func _open_panel(mode: String, title: String) -> void:
	_panel_mode = mode
	_panel_title.text = title
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_panel.visible = true


func _line(text: String, size := 14, color := Color("#e6dabe")) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	_body.add_child(l)
	return l


## 재료 칸 한 줄: [아이콘 이름 ×필요 (보유 n)] … (룬 제단). 필요 0이면 보유만. 아이콘이 없는 재료는 이름만.
func _materials(cost: Dictionary, node_name := "") -> HFlowContainer:
	var res := get_tree().root.get_node_or_null("VillageResources")
	var row := HFlowContainer.new()
	if node_name != "":
		row.name = node_name
	row.add_theme_constant_override("h_separation", 10)
	for id in cost:
		var chip := HBoxContainer.new()
		chip.name = "Mat_" + str(id)
		ItemIcons.add_icon(chip, id, 20)
		var have: int = res.get_amount(id) if res != null else 0
		var l := Label.new()
		var need := int(cost[id])
		l.text = "%s ×%d (보유 %d)" % [Runes3D.label_of(id), need, have] if need > 0 else "%s 보유 %d" % [Runes3D.label_of(id), have]
		l.tooltip_text = "%s: 필요 %d · 보유 %d" % [Runes3D.label_of(id), need, have] if need > 0 else ""
		l.mouse_filter = Control.MOUSE_FILTER_PASS  # 툴팁이 뜨게
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", Color("#e6dabe") if have >= need else Color("#e0705a"))
		chip.add_child(l)
		row.add_child(chip)
	_body.add_child(row)
	return row


func _button(text: String, block: String, action: Callable, node_name := "") -> Button:
	var b := Button.new()
	b.text = text if block == "" else "%s  ·  %s" % [text, block]
	b.disabled = block != ""
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 38)
	if node_name != "":
		b.name = node_name
	b.pressed.connect(action)
	_body.add_child(b)
	return b


func _day_block() -> String:
	var t := _time()
	return "낮에만" if t != null and t.get_phase() == t.Phase.NIGHT else ""


func _after_action(message: String) -> void:
	SoundBank.play(self, "ui_confirm")   # 대장간·룬 공방 구매·강화 성공
	_note.text = message
	_refresh_status()
	match _panel_mode:
		"forge":
			_show_forge()
		"smith_counter":
			_show_smith_counter()
		"rune_altar":
			_show_rune_altar()
		"rune_counter":
			_show_rune_counter()


# ── 대장간 ───────────────────────────────────────────────────

func _show_forge() -> void:
	var tree := get_tree()
	_open_panel("forge", "모루 · 무기·방어구 강화")
	_line("강화 단계 상한: 대장간 Lv.%d → %d단계" % [Smithy3D.level(tree), Smithy3D.level(tree)], 13, Color("#9aa39a"))
	var roster := get_node_or_null("/root/MercenaryRoster")
	var mercs: Array = roster.get_mercenaries().filter(func(m): return m.alive) if roster != null else []
	if mercs.is_empty():
		_line("강화할 용병이 없습니다. 주점에서 용병을 고용하세요.")
		return
	for m: MercenaryData in mercs:
		_line("%s  ·  %s  (공격 %d · 체력 %d)" % [m.display_name, m.get_class_name_ko(), m.attack_damage, m.max_hp], 15, GOLD)
		for part in Smithy3D.PARTS:
			var def: Dictionary = Smithy3D.PARTS[part]
			var stage := Smithy3D.stage_of(m, part)
			var block := Smithy3D.enhance_block(tree, m, part)
			var cost := TownBuilder3D.cost_text(Smithy3D.enhance_cost(m, part)) if stage < Smithy3D.MAX_LEVEL else ""
			_button("%s %d단계 → %d (%s +%d)  %s" % [def.name, stage, stage + 1, def.stat, def.per, cost], block,
				func(): if Smithy3D.enhance(tree, m, part): _after_action("%s의 %s %d단계" % [m.display_name, def.name, Smithy3D.stage_of(m, part)]),
				"Forge_%s_%s" % [m.id, part])


func _show_smith_counter() -> void:
	var tree := get_tree()
	_open_panel("smith_counter", "대장간 점원")
	var lv := Smithy3D.level(tree)
	_line("%s Lv.%d  ·  %s" % [Smithy3D.NAME, lv, Smithy3D.LEVEL_EFFECTS.get(lv, "")], 15, GOLD)
	var cost := Smithy3D.next_cost(tree)
	if cost.is_empty():
		_line("최고 레벨입니다.")
		return
	_line("다음 Lv.%d: %s" % [lv + 1, Smithy3D.LEVEL_EFFECTS.get(lv + 1, "")])
	_line("비용: " + TownBuilder3D.cost_text(cost), 13, Color("#9aa39a"))
	var block := _day_block()
	if block == "":
		block = Smithy3D.upgrade_block(tree)
	_button("Lv.%d로 올리기" % (lv + 1), block, func(): if Smithy3D.upgrade(tree): _after_action("대장간 Lv.%d" % Smithy3D.level(tree)), "SmithyUpgrade")


# ── 룬 공방 ───────────────────────────────────────────────────

func _show_rune_altar() -> void:
	var tree := get_tree()
	_open_panel("rune_altar", "룬 제단 · 새기기·합성")
	_line("룬 새기기", 15, GOLD)
	_materials(Runes3D.CARVE_COST)
	for id in Runes3D.BASE:
		var request := Runes3D.craft_id()
		var b := _button(Runes3D.name_of(id), Runes3D.carve_block(tree, id), func(): if Runes3D.carve(tree, id, request): _after_action("%s을(를) 새겼다" % Runes3D.name_of(id)), "Carve_" + id)
		b.tooltip_text = Runes3D.describe([id])
		b.add_theme_color_override("font_color", Runes3D.color_of(id))
		b.icon = ItemIcons.texture_for(Runes3D.res_key(id))
		b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_line("룬 합성 (Lv.2)", 15, GOLD)
	for rx in Runes3D.REACTIONS + Runes3D.UPPER:
		var short := func(id: String) -> String: return Runes3D.name_of(id).trim_suffix("의 룬")
		var text := "%s + %s → %s" % [short.call(rx[0]), short.call(rx[1]), short.call(rx[2])]
		if rx == Runes3D.UPPER.front():
			_line("상위 합성 (Lv.3) · 사용할 재료를 선택하세요", 15, GOLD)
		var recipe := [rx[0], rx[1]]
		var suffix: String = rx[2] if recipe == Runes3D.recipe_of(rx[2]) else "_".join([rx[2], rx[0], rx[1]])
		if Runes3D.UPPER.has(rx):
			if not Runes3D.is_known(tree, rx[0]) or not Runes3D.is_known(tree, rx[1]):
				text = "??? · 중급 두 종류 발견 필요"
		elif not Runes3D.is_known(tree, rx[2]):
			text = "??? (반응을 발견하세요)"
		var block := Runes3D.fuse_block(tree, rx[2], recipe)
		var request := Runes3D.craft_id()
		var b := _button(text, block, func(): if Runes3D.fuse(tree, rx[2], recipe, request): _after_action("%s 합성 완료" % Runes3D.name_of(rx[2])), "Fuse_" + suffix)
		b.tooltip_text = block if text.begins_with("???") else Runes3D.describe([rx[2]]) + "\n" + block
		if not text.begins_with("???"):
			b.icon = ItemIcons.texture_for(Runes3D.res_key(rx[2]))
			b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		# 재료 줄: 재료 룬(미발견 반응은 숨김) + 비용. 모자란 재료는 붉게.
		var need := {} if text.begins_with("???") else {Runes3D.res_key(rx[0]): 1, Runes3D.res_key(rx[1]): 1}
		_materials(need.merged(Runes3D.price(rx[2])), "Mats_" + suffix)


func _show_rune_counter() -> void:
	var tree := get_tree()
	_open_panel("rune_counter", "룬 공방 점원")
	var lv := Runes3D.smith_level(tree)
	_line("%s Lv.%d  ·  %s" % [Runes3D.SMITH_NAME, lv, Runes3D.LEVEL_EFFECTS.get(lv, "")], 15, GOLD)
	var stock := Runes3D.stock(tree)
	var parts := PackedStringArray()
	for id in stock:
		parts.append("%s ×%d" % [Runes3D.name_of(id), stock[id]])
	_line("보관 룬: " + (", ".join(parts) if not parts.is_empty() else "없음"))
	_materials({"runebloom": 0, "mana_crystal": 0}, "RuneMaterialStock")
	_line("룬 도감", 15, GOLD)
	var tiers := [Runes3D.BASE, Runes3D.FUSED.slice(0, 6), Runes3D.FUSED.slice(6)]
	for tier in tiers.size():
		_line(["기본", "중급", "상위"][tier], 14, GOLD)
		for id in tiers[tier]:
			if tier == 0 or Runes3D.is_known(tree, id):
				_line(Runes3D.describe([id]), 13, Runes3D.color_of(id))
			else:
				_line("미발견 · " + ("기본 룬 두 개 장착" if tier == 1 else "제단에서 중급 두 종류 합성"), 13)
	var cost := Runes3D.next_cost(tree)
	if cost.is_empty():
		_line("최고 레벨입니다.")
		return
	_line("다음 Lv.%d: %s" % [lv + 1, Runes3D.LEVEL_EFFECTS.get(lv + 1, "")])
	_line("비용: " + TownBuilder3D.cost_text(cost), 13, Color("#9aa39a"))
	var block := _day_block()
	if block == "":
		block = Runes3D.upgrade_block(tree)
	_button("Lv.%d로 올리기" % (lv + 1), block, func(): if Runes3D.upgrade(tree): _after_action("룬 공방 Lv.%d" % Runes3D.smith_level(tree)), "RunesmithUpgrade")


func _time() -> Node:
	return get_node_or_null("/root/GameTime")
