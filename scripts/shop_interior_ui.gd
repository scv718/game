extends Control
class_name ShopInteriorUI

## 가게 내부(2026-11-20, 사용자: "대장간·연금술 길드·시장도 주점 형식으로. 연금술 길드는 가운데 대형 플라스크를 누르면 조합 창,
## 점원을 누르면 업그레이드나 구매. 대장간·룬 공방도 그렇게").
## - 배경: Blender 저폴리 단면 → PixelLab 픽셀아트 512x288(D:/game-art/pipeline/build_shop_interiors.py,
##   D:/game-art/mercs_ai/pixellab/gen_shop_bg.py). 점원 자리·작업대 영역은 같은 렌더에서 투영한 JSON.
## - 작업대(가운데)를 누르면 만드는 창, 점원(카운터 뒤, 상점 NPC 그림)을 누르면 업그레이드·구매 창.
##   연금술 길드: 플라스크 = 포션 제조 / 점원 = 물약 판매·길드 성장 (기존 물자 창 village_supply_ui를 그 부분만 열어 쓴다)
##   대장간: 모루 = 용병 무기·방어구 강화(Smithy3D) / 점원 = 대장간 업그레이드
##   룬 공방: 룬 제단 = 룬 합치기·나누기·룬 도감(Runes3D) / 점원 = 업그레이드·보관 룬
##   주방: 스튜 솥·점원 = 요리 / 시장: 점원 = 자원 사고팔기 / 식료품점: 점원 = 식재료 사고팔기
## - 낮에는 가게 안에 있는 동안 시간이 멈춘다. Esc·나가기로 마을로 돌아간다.

const GROUP := "shop_interior_ui"
const ItemIcons := preload("res://scripts/item_icons.gd")
## 2026-12-23 방 안으로: 그림이 화면을 채우고, 간판·돈주머니·창은 매단 나무판이다.
const Kit := preload("res://scripts/window_kit.gd")
const Frame := preload("res://scripts/shop_frame.gd")
const Style := preload("res://scripts/board_style.gd")
## 점원과 거래하는 일밖에 없는 가게는 들어가면 바로 그 판을 편다.
## 그림 대신 3D 방을 쓰는 가게(주점과 같은 무대). 방 스크립트와 점원 모델만 적으면 된다.
const Stage := preload("res://scripts/tavern_stage_3d.gd")
const ROOMS := {
	"svc_trading": [preload("res://scripts/market_room_3d.gd"), "resident_housewife", "coin"],
	"svc_smithy": [preload("res://scripts/smithy_room_3d.gd"), "resident_porter", "blade"],
	"svc_alchemy": [preload("res://scripts/alchemy_room_3d.gd"), "resident_granny", "herb"],
	"svc_runesmith": [preload("res://scripts/runesmith_room_3d.gd"), "resident_elder", "magic"],
	"svc_kitchen": [preload("res://scripts/kitchen_room_3d.gd"), "resident_redhair", "mug"],
	"grocery": [preload("res://scripts/grocery_room_3d.gd"), "resident_farmer", "coin"],
}
const COUNTER_ONLY := ["svc_kitchen", "svc_trading", "grocery"]
const DIR := "res://assets/production/shop_interiors/"
## 점원 그림: 정면을 보는 그림(2026-11-20, PixelLab rotate south-east → south). 마을 바깥 NPC는 없애고 안에만 둔다.
const KEEPER_DIR := "res://assets/production/npcs/shop_front/"
const GOLD := Color(0.93, 0.76, 0.36)
const WARM := Color(1.0, 0.9, 0.78)
## 시설 → [배경 이름, 제목, 점원 그림, 작업대 이름(없으면 ""), 작업대 설명, 점원 설명]
const SHOPS := {
	"svc_alchemy": ["alchemy", "연금술 길드", "svc_alchemy", "조합 플라스크", "포션 조합", "물약 판매 · 길드 성장"],
	"svc_smithy": ["smithy", "대장간", "svc_smithy", "모루", "무기 · 방어구 강화", "대장간 업그레이드"],
	"svc_runesmith": ["runesmith", "룬 공방", "svc_runesmith", "룬 제단", "룬 합치기 · 나누기", "업그레이드 · 룬 보관함"],
	"svc_kitchen": ["kitchen", "주방", "svc_kitchen", "스튜 솥", "요리하기", "요리하기"],
	"svc_trading": ["market", "시장", "svc_trading", "", "", "자원 사고팔기"],
	"grocery": ["grocery", "식료품점", "svc_farm", "", "", "식재료 사고팔기"],
}

var kind := ""
var _bg: TextureRect
var _stage := Stage.new()
var _shade: TextureRect
var _keeper: Control
var _keeper_sprite: TextureRect
var _keeper_tag: Label
var k := 1.0
var _sign: Array
var _purse: PanelContainer
var leave_button := Button.new()
var _bench_label := Control.new()
var _station: Control
var _station_tag: Label
var _title: Label
var _status: Label
var _note: Label
var _panel := Frame.new()
var _body: VBoxContainer
var _into: Container   # 지금 채우는 칸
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
	return ROOMS.has(shop_kind) or SHOPS.has(shop_kind) and ResourceLoader.exists(DIR + str(SHOPS[shop_kind][0]) + ".png")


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
	set_meta("own_theme", true)
	z_index = 60
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg = TextureRect.new()
	var ambience := ShaderMaterial.new()
	ambience.shader = preload("res://shaders/interior_ambience.gdshader")
	_bg.material = ambience
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	add_child(_bg)
	_stage.name = "ShopStage"
	_stage.board_requested.connect(func(id: String): _use("station" if id == Stage.BOARD else "keeper"))
	_stage.picked.connect(close_panel.unbind(1))   # 판이 펴진 채 빈 곳을 누름
	_stage.hide()
	add_child(_stage)
	# 작업대 명패는 투영한 물건의 바깥에 그린다. 클릭은 같은 작업대로 전달한다.
	_bench_label.name = "StationLabel"
	_bench_label.mouse_filter = MOUSE_FILTER_PASS
	_bench_label.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_stage.notice.add_child(_bench_label)
	_stage.notice.resized.connect(_align_bench_label)
	_stage.notice.visibility_changed.connect(_align_bench_label)
	_shade = Kit.shade(0.5, 0.5)
	add_child(_shade)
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
	_keeper_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_keeper_sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_keeper_sprite.stretch_mode = TextureRect.STRETCH_SCALE
	_keeper_sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_keeper_sprite.modulate = WARM
	_keeper.add_child(_keeper_sprite)
	_keeper_tag = _tag()
	add_child(_keeper_tag)
	_sign = Kit.signboard(self, "", "")
	_title = _sign[1]
	_note = _sign[2]
	_purse = Kit.board(self, "Sign")
	var bar := HBoxContainer.new()
	_purse.add_child(bar)
	_status = Kit.label(bar, "", "Head")
	leave_button.name = "LeaveButton"
	leave_button.text = "나가기"
	leave_button.tooltip_text = "마을로 나가기 (Esc)"
	leave_button.focus_mode = Control.FOCUS_NONE
	leave_button.pressed.connect(close)
	bar.add_child(leave_button)
	_build_panel()
	resized.connect(_layout)
	var resources := get_node_or_null("/root/VillageResources")
	if resources != null:
		resources.changed.connect(_on_balance_changed)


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
	_panel.name = "ShopPanel"
	add_child(_panel)
	_panel.setup(close_panel)
	_body = VBoxContainer.new()
	_panel.body.add_child(_body)
	_panel.visible = false


# ── 열고 닫기 ────────────────────────────────────────────────

func open_shop(shop_kind: String) -> void:
	if visible:
		close()
	kind = shop_kind
	_forge_id = ""
	var def: Array = SHOPS[kind]
	_purse.show()
	_note.show()
	_leave_room()
	var solid := ROOMS.has(kind)
	_stage.visible = solid
	_bg.visible = not solid
	_shade.visible = not solid
	_keeper.visible = not solid
	_keeper_tag.visible = not solid
	_info = {}
	if solid:
		_stage.scene = ROOMS[kind][0]
		_stage.host = {
			"name": "점원 (%s)" % def[5], "look": ROOMS[kind][1], "icon": ROOMS[kind][2], "mug": false,
			"bench": "%s (%s)" % [def[3], def[4]] if def[3] != "" and kind not in COUNTER_ONLY else "",
		}
		_stage.enter()
	else:
		(_bg.material as ShaderMaterial).set_shader_parameter("room", AMBIENCE[def[0]])
		_bg.texture = load(DIR + str(def[0]) + ".png")
		_info = JSON.parse_string(FileAccess.get_file_as_string(DIR + str(def[0]) + ".json"))
		var keeper_path := KEEPER_DIR + str(def[2]) + ".png"
		_keeper_sprite.texture = load(keeper_path) if ResourceLoader.exists(keeper_path) else null
	_title.text = str(def[1])
	_station.visible = str(def[3]) != "" and _info.has("station")
	_station_tag.text = "%s\n%s" % [def[3], def[4]]
	_keeper_tag.text = "점원\n%s" % def[5]
	_note.text = ("%s 또는 점원을 누르세요" % def[3]) if _station.visible or solid and def[3] != "" else "점원을 누르세요"
	if kind in COUNTER_ONLY:
		_note.text = str(def[5])
	visible = true
	close_panel()
	var time := _time()
	if time != null and time.get_phase() != time.Phase.NIGHT and _saved_scale < 0.0:
		_saved_scale = time.get_time_scale()
		time.set_time_scale(0.0)
	_refresh_status()
	_layout.call_deferred()
	if kind in COUNTER_ONLY:
		talk_to_keeper()


func close() -> void:
	if not visible:
		return
	visible = false
	_leave_room()
	var supply := get_tree().get_first_node_in_group("village_supply_ui")
	if supply != null and supply.visible:
		supply.close()
	var time := _time()
	if _saved_scale >= 0.0 and time != null:
		time.set_time_scale(_saved_scale)
	_saved_scale = -1.0


func _leave_room() -> void:
	if _stage.room != null:
		_stage.leave()


func close_panel() -> void:
	if _panel_mode != "" and kind in ["svc_smithy", "svc_runesmith"]:
		_note.text = "%s 또는 점원을 누르세요" % SHOPS[kind][3]
		_note.show()
	_panel_mode = ""
	_panel.visible = false
	_purse.show()
	_look()


## 3D 방: 펴진 판이 다루는 작업대나 점원 쪽으로 카메라를 옮긴다. 비우면 방 전체를 본다.
func _look(id := "", instant := false) -> void:
	if _stage.room == null:
		return
	var span := 0.0
	if id != "":   # 가게 창과 물자 창은 같은 자리에 걸린다
		span = size.x - _panel.position.x
	if id != _stage._chosen or not is_equal_approx(span, _stage._focus_width):
		_stage.focus(id, span, instant)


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
	var s := maxf(size.x / tex_size.x, size.y / tex_size.y)
	var draw := tex_size * s
	return Rect2((size - draw) * 0.5, draw)


func _layout() -> void:
	if kind == "":
		return
	k = Kit.scale_for(size)
	theme = Kit.theme(Kit.ROOM, k)
	_sign[0].position = Vector2(28, 26) * k
	_sign[0].size = Vector2.ZERO
	_place_purse.call_deferred()
	if _panel.k != k and _panel.visible:   # 배율이 바뀌면 창 안쪽도 다시 만든다
		_panel.place(size, k)
		_redraw_panel()
	_panel.place(size, k)
	for tag in [_station_tag, _keeper_tag]:
		tag.add_theme_font_size_override("font_size", roundi(16 * k))
	if ROOMS.has(kind):
		_look(_stage._chosen, true)
		return
	var r := bg_rect()
	_bg.position = r.position
	_bg.size = r.size
	var px := r.size.y / float(_bg.texture.get_height())
	if _info.has("station"):
		var st: Dictionary = _info.station
		_station.position = r.position + Vector2(float(st.x), float(st.y)) * r.size - Vector2(8, 8)
		_station.size = Vector2(float(st.w), float(st.h)) * r.size + Vector2(16, 16)
		_station_tag.size = Vector2(_station.size.x + 120, 0)
		_station_tag.position = Vector2(-60, -54 * k)
	var tex := _keeper_sprite.texture
	if tex != null and _info.has("keeper"):
		var spot: Dictionary = _info.keeper
		# 가게 배경은 주점보다 가구가 약 2배 크게(도트도 2배 굵게) 그려져 있어 점원 그림 1px = 배경 2px로 그린다
		# (2026-11-20 사용자: "캐릭터만 고화질"). 정수 배율이라 도트가 고르게 커진다.
		var kp := px * KEEPER_SCALE
		var draw := tex.get_size() * kp
		# counter_y = 카운터 윗면의 뒤쪽 모서리. 점원은 그 뒤에 서서 엉덩이 위만 보인다
		# (예전엔 발 위치에 세우고 허리에서 잘라 카운터와 사이가 떠 보였다).
		var used := _keeper_used(tex)
		var body_h := used.size.y * kp
		var cx := r.position.x + float(spot.x) * r.size.x
		var counter := r.position.y + float(spot.counter_y) * r.size.y
		var top := counter - body_h * KEEPER_SHOW
		var bottom := counter
		# stand: 카운터 뒤 공간이 안 보이는 가게(시장 노점: 위에서 본 차양이 뒤를 덮는다)는
		# 점원을 가판대 옆 바닥(y = 발)에 온몸으로 세운다.
		var standing := bool(spot.get("stand", false))
		_keeper_shadow.visible = standing
		if standing:
			bottom = r.position.y + float(spot.y) * r.size.y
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
		_keeper_tag.size = Vector2(draw.x + 160, 0)
		_keeper_tag.position = Vector2(feet.x - _keeper_tag.size.x * 0.5, top - 52 * k)


## 글자 크기가 바뀐 뒤의 폭으로 오른쪽 끝에 맞춘다.
func _align_bench_label() -> void:
	var notice := _stage.notice
	_bench_label.visible = not notice.caption.is_empty()
	if _bench_label.visible:
		_bench_label.size = Vector2(Stage.Badge.span(notice.caption), 29) * notice.factor
		_bench_label.position = Vector2((notice.size.x - _bench_label.size.x) * 0.5, -38 * notice.factor)


func _place_purse() -> void:
	_sign[0].size = Vector2.ZERO
	_purse.size = Vector2.ZERO
	_purse.position = Vector2(size.x - _purse.get_combined_minimum_size().x - 28 * k, 14 * k)


## 물자 판이 펴져 있는 동안은 가게 안의 말풍선을 감춘다.
func show_tags(on: bool) -> void:
	_purse.visible = on
	_note.visible = on
	_station_tag.visible = on
	_keeper_tag.visible = on and not ROOMS.has(kind)
	if on:
		_look()
	_layout.call_deferred()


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
		_use(which)


func _use(which: String) -> void:
	if which == "station":
		use_station()
	else:
		talk_to_keeper()


func _on_balance_changed(id: String, _amount: int) -> void:
	if visible and id in ["gold", "stone"]:
		_refresh_status()


func _refresh_status() -> void:
	var res := get_node_or_null("/root/VillageResources")
	var level := ""
	match kind:
		"svc_alchemy":
			var g := AlchemyGuild3D.find(get_tree())
			level = "레벨 %d   " % AlchemyGuild3D.level_of(g) if g != null else ""
		"svc_smithy":
			level = "레벨 %d   " % Smithy3D.level(get_tree())
		"svc_runesmith":
			level = "레벨 %d   " % Runes3D.smith_level(get_tree())
	var wallet := "골드 %d" % [res.get_amount("gold") if res != null else 0]
	if kind in ["svc_alchemy", "svc_smithy", "svc_runesmith"]:
		wallet += "   석재 %d" % [res.get_amount("stone") if res != null else 0]
	_status.text = level + wallet
	_layout.call_deferred()


# ── 작업대 · 점원 ────────────────────────────────────────────

## 작업대를 쓴다(가운데 플라스크·모루·제단·솥).
func use_station() -> void:
	match kind:
		"svc_alchemy":
			_open_supply("alchemy", ["제조"], Stage.BOARD)
		"svc_kitchen":
			_open_supply("cooking", [], Stage.KEEP)
		"svc_smithy":
			_show_forge()
		"svc_runesmith":
			_altar_made = ""
			_show_rune_altar()


## 점원에게 말을 건다(업그레이드·구매).
func talk_to_keeper() -> void:
	match kind:
		"svc_alchemy":
			_open_supply("alchemy", ["물약 판매", "길드 성장"], Stage.KEEP)
		"svc_kitchen":
			_open_supply("cooking", [], Stage.KEEP)
		"svc_trading":
			_open_supply("trade", [], Stage.KEEP)
		"grocery":
			_open_supply("grocery", [], Stage.KEEP)
		"svc_smithy":
			_show_smith_counter()
		"svc_runesmith":
			_show_rune_counter()


func _open_supply(section: String, modes: Array = [], at := "") -> void:
	close_panel()
	_look(at)
	var supply := get_tree().get_first_node_in_group("village_supply_ui")
	if supply != null:
		supply.open_section(section, modes)


func _open_panel(mode: String, title: String, wallet: Array) -> void:
	if mode != _panel_mode:
		_note.hide()
		_sign[0].reset_size.call_deferred()
	_purse.hide()
	_panel_mode = mode
	_panel.place(size, k)
	_panel.set_title(title)
	_panel.set_wallet(wallet)
	Kit.clear(_body)
	_into = _body
	Kit.clear(_panel.tabs)
	_panel.visible = true
	_look(Stage.BOARD if mode in ["forge", "rune_altar"] or mode == "rune_codex" and _at_altar else Stage.KEEP)


func _line(text: String, variation := "") -> Label:
	return Kit.label(_into, text, variation, true)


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
		ItemIcons.add_icon(chip, id, roundi(24 * k))
		var have: int = res.get_amount(id) if res != null else 0
		var l := Label.new()
		var need := int(cost[id])
		l.text = "%s ×%d (보유 %d)" % [Runes3D.label_of(id), need, have] if need > 0 else "%s 보유 %d" % [Runes3D.label_of(id), have]
		l.tooltip_text = "%s: 필요 %d · 보유 %d" % [Runes3D.label_of(id), need, have] if need > 0 else ""
		l.mouse_filter = Control.MOUSE_FILTER_PASS  # 툴팁이 뜨게
		l.theme_type_variation = "Small" if have >= need else "Bad"
		chip.add_child(l)
		row.add_child(chip)
	_into.add_child(row)
	return row


func _button(text: String, block: String, action: Callable, node_name := "") -> Button:
	var b := Button.new()
	b.text = text if block == "" else "%s  ·  %s" % [text, block]
	b.disabled = block != ""
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 42 * k)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if node_name != "":
		b.name = node_name
	b.pressed.connect(action)
	_into.add_child(b)
	return b


func _day_block() -> String:
	var t := _time()
	return "낮에만" if t != null and t.get_phase() == t.Phase.NIGHT else ""


func _after_action(message: String) -> void:
	SoundBank.play(self, "ui_confirm")   # 대장간·룬 공방 구매·강화 성공
	_note.text = message
	_note.show()
	_refresh_status()
	_redraw_panel()


func _redraw_panel() -> void:
	match _panel_mode:
		"forge":
			_show_forge()
		"smith_counter":
			_show_smith_counter()
		"rune_altar":
			_show_rune_altar()
		"rune_counter":
			_show_rune_counter()
		"rune_codex":
			_show_rune_codex()


# ── 대장간 ───────────────────────────────────────────────────

var _forge_id := ""


func _show_forge() -> void:
	var tree := get_tree()
	_open_panel("forge", "모루", ["gold", "stone"])
	var roster := get_node_or_null("/root/MercenaryRoster")
	var mercs: Array = roster.get_mercenaries().filter(func(m): return m.alive) if roster != null else []
	if mercs.is_empty():
		_line("강화할 용병이 없습니다. 주점에서 용병을 고용하세요.")
		return
	if not mercs.any(func(m): return m.id == _forge_id):
		_forge_id = mercs.front().id
	var selected: MercenaryData = roster.get_mercenary(_forge_id)
	_body.add_theme_constant_override("separation", roundi(12 * k))
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", roundi(16 * k))
	_body.add_child(top)
	var roll := ScrollContainer.new()
	roll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.custom_minimum_size.x = minf(mercs.size() * 70 - 6, 412) * k + 2
	top.add_child(roll)
	var faces := HBoxContainer.new()
	faces.name = "ForgeRoster"
	faces.add_theme_constant_override("separation", roundi(8 * k))
	roll.add_child(faces)
	for m: MercenaryData in mercs:
		var b := Button.new()
		b.name = "ForgePick_" + m.id
		b.theme_type_variation = "Tile"
		b.tooltip_text = "%s  ·  %s" % [m.display_name, m.get_class_name_ko()]
		b.custom_minimum_size = Vector2.ONE * 62 * k
		b.toggle_mode = true
		b.button_pressed = m == selected
		b.focus_mode = Control.FOCUS_NONE
		var face := Kit.picture(b, Style.portrait(Kit.look_of(tree, m.id)), Vector2.ZERO)
		face.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, roundi(4 * k))
		b.pressed.connect(func():
			_forge_id = m.id
			_note.hide()
			_show_forge())
		faces.add_child(b)
		if m == selected:
			roll.ensure_control_visible.call_deferred(b)
	var names := VBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 0)
	top.add_child(names)
	var who := Kit.label(names, selected.display_name, "Title")
	who.clip_text = true
	Kit.label(names, "%s, 공격력 %d, 체력 %d" % [selected.get_class_name_ko(), selected.attack_damage, selected.max_hp], "Small").clip_text = true
	var pair := HBoxContainer.new()
	pair.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pair.add_theme_constant_override("separation", roundi(12 * k))
	_body.add_child(pair)
	for part in Smithy3D.PARTS:
		_forge_part(pair, selected, part)


## 직업마다 드는 무기 그림.
static func _weapon_icon(merc: MercenaryData) -> String:
	return {MercenaryData.MercClass.ARCHER: "bow", MercenaryData.MercClass.WARRIOR: "axe"}.get(merc.merc_class, "sword")


func _forge_part(parent: Control, merc: MercenaryData, part: String) -> void:
	var tree := get_tree()
	var def: Dictionary = Smithy3D.PARTS[part]
	var stage := Smithy3D.stage_of(merc, part)
	var block := Smithy3D.enhance_block(tree, merc, part)
	var stat: int = merc.attack_damage if part == "weapon" else merc.max_hp
	var frame := Kit.board(parent, "Card")
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(10 * k))
	frame.add_child(column)
	_panel.middle(Kit.label(column, def.name.trim_suffix(" 강화"), "Head"))
	var sheet: VBoxContainer = _panel.paper(column)
	sheet.alignment = BoxContainer.ALIGNMENT_CENTER
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet.add_theme_constant_override("separation", roundi(12 * k))
	_panel.socket(sheet, ItemIcons.texture_for(_weapon_icon(merc) if part == "weapon" else "armor"), 104)
	_panel.pips(sheet, Smithy3D.MAX_LEVEL, stage)
	_panel.middle(Kit.label(sheet, "아직 강화하지 않음" if stage == 0 else "%d단계" % stage, "Small"))
	var change := HBoxContainer.new()
	change.alignment = BoxContainer.ALIGNMENT_CENTER
	change.add_theme_constant_override("separation", roundi(14 * k))
	column.add_child(change)
	Kit.label(change, def.stat, "Small")
	Kit.label(change, str(stat), "Title").add_theme_color_override("font_color", Kit.ROOM.MUTED if stage < Smithy3D.MAX_LEVEL else Kit.CREAM)
	if stage < Smithy3D.MAX_LEVEL:
		Kit.label(change, "→", "Head")
		Kit.label(change, str(stat + int(def.per)), "Title").add_theme_color_override("font_color", Kit.ROOM.GOOD)
	var cost := HBoxContainer.new()
	cost.alignment = BoxContainer.ALIGNMENT_CENTER
	cost.custom_minimum_size.y = 26 * k
	cost.add_theme_constant_override("separation", roundi(14 * k))
	column.add_child(cost)
	if stage < Smithy3D.MAX_LEVEL:
		_panel.costs(cost, Smithy3D.enhance_cost(merc, part))
	var action: Button = _panel.primary(column, "강화하기" if block == "" else block, func():
		if Smithy3D.enhance(tree, merc, part):
			_after_action("%s  ·  %s %d단계 완료" % [merc.display_name, def.name.trim_suffix(" 강화"), Smithy3D.stage_of(merc, part)]))
	action.name = "Forge_%s_%s" % [merc.id, part]
	action.custom_minimum_size.y = 50 * k
	action.disabled = block != ""


func _show_smith_counter() -> void:
	var tree := get_tree()
	_open_panel("smith_counter", "대장간 점원", ["gold", "stone", "wood"])
	var block := _day_block()
	if block == "":
		block = Smithy3D.upgrade_block(tree)
	_growth("대장간 키우기", "더 높은 단계까지 강화할 수 있습니다.", Smithy3D.LEVEL_EFFECTS, Smithy3D.level(tree), Smithy3D.next_cost(tree), block,
		func(): if Smithy3D.upgrade(tree): _after_action("대장간 Lv.%d" % Smithy3D.level(tree)), "SmithyUpgrade")


func _growth(heading: String, words: String, effects: Dictionary, now: int, cost: Dictionary, block: String, action: Callable, node_name: String) -> void:
	_panel.growth(_body, heading, words, effects.keys().map(func(lv): return ["레벨 %d" % lv, effects[lv], lv]), now, cost, block, action, node_name)
	_body.get_child(0).size_flags_vertical = Control.SIZE_EXPAND_FILL


# ── 룬 공방 ───────────────────────────────────────────────────

## 제단에 올린 룬들과 방금 만든 룬. 기본 룬이든 합성 룬이든 한 칸이다.
var _altar: Array = []
var _altar_made := ""
var _altar_asked := ""   # 큰 룬이 풀린다고 알린 조합
var _codex_page := "f"


func _show_rune_altar() -> void:
	var tree := get_tree()
	var stock := Runes3D.stock(tree)
	_altar = _altar.filter(func(id): return stock.has(id))
	_open_panel("rune_altar", "룬 제단", ["gold", "runebloom", "mana_crystal"])
	_at_altar = true
	_rune_tabs(false)
	var columns := _panel.columns(_body)
	columns[0].get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ring := RuneRing.new()
	ring.k = k
	ring.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns[0].add_child(ring)
	var open := Runes3D.altar_slots(tree)
	for i in Runes3D.MAX_LEVEL + 1:
		if i < _altar.size():
			var id: String = _altar[i]
			_altar_slot(ring.slots, id, "%s\n누르면 내려놓습니다" % Runes3D.name_of(id), func():
				_altar.remove_at(i)
				_show_rune_altar()).name = "AltarRune%d" % i
		elif i < open:
			_altar_slot(ring.slots, "+", "아래에서 룬을 고르세요")
		else:
			_altar_slot(ring.slots, "Lv.%d" % i, Runes3D.LOCK_REASON % (i + 1)).name = "AltarLocked%d" % (i + 1)
	ring.filled = _altar.size()
	var strip := Kit.board(columns[0], "Card")
	strip.custom_minimum_size.y = 168 * k
	_into = VBoxContainer.new()
	strip.add_child(_into)
	var head := HBoxContainer.new()
	_into.add_child(head)
	Kit.label(head, "가진 룬", "Head").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Kit.label(head, "누르면 제단에 오릅니다", "Small")
	var roll := ScrollContainer.new()
	roll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_into.add_child(roll)
	var grid := GridContainer.new()
	grid.name = "AltarStock"
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", roundi(6 * k))
	grid.add_theme_constant_override("v_separation", roundi(6 * k))
	roll.add_child(grid)
	for id in stock:
		var left: int = stock[id] - _altar.count(id)
		var b := _rune_tile(grid, id, "%s %d" % [Runes3D.short_name(id), left], left > 0 and _altar.size() < open, func():
			_altar.append(id)
			_altar_made = ""
			_show_rune_altar())
		b.name = "AltarAdd_" + id
		b.tooltip_text = Runes3D.describe([id])
	if stock.is_empty():
		_line("기본 룬은 던전의 정예나 보스를 쓰러뜨리면 얻습니다.", "Small").name = "RuneSourceHint"
	_altar_result(tree, ring, columns[1])


## 룬 그림 칸 하나와 아래 이름.
func _rune_tile(parent: Control, id: String, caption: String, ready: bool, action: Callable, known := true) -> Button:
	var b := Button.new()
	b.theme_type_variation = "Tile"
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = not ready
	b.custom_minimum_size = Vector2(58, 72) * k
	b.pressed.connect(action)
	parent.add_child(b)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, roundi(4 * k))
	column.add_theme_constant_override("separation", 0)
	b.add_child(column)
	if known:
		var art := Kit.picture(column, ItemIcons.texture_for(Runes3D.res_key(id)), Vector2.ZERO)
		art.size_flags_vertical = Control.SIZE_EXPAND_FILL
		art.modulate = Color.WHITE if ready else Color(0.6, 0.57, 0.57)
	else:
		var mark := _panel.middle(Kit.label(column, "?", "Title"))
		mark.size_flags_vertical = Control.SIZE_EXPAND_FILL
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark.add_theme_color_override("font_color", Kit.ROOM.DISABLED_TEXT)
	var words := _panel.middle(Kit.label(column, caption, "Small"))
	words.clip_text = true
	if ready and known:
		words.add_theme_color_override("font_color", Kit.CREAM)
	return b


func _altar_slot(row: Control, id: String, tip: String, action := Callable()) -> Button:
	var b := Button.new()
	b.theme_type_variation = "Plate"
	b.tooltip_text = tip
	b.disabled = not action.is_valid()
	b.focus_mode = Control.FOCUS_NONE
	if action.is_valid():
		b.toggle_mode = true
		b.button_pressed = true
		b.pressed.connect(action)
		var art := Kit.picture(b, ItemIcons.texture_for(Runes3D.res_key(id)), Vector2.ZERO)
		art.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, roundi(13 * k))
	else:
		b.text = id
		if id != "+":
			b.add_theme_font_size_override("font_size", maxi(12, roundi(13 * k)))
	row.add_child(b)
	return b


## 룬 그림 옆에 이름과 설명. 모르는 룬은 이름 대신 ???와 성격만 보인다.
func _rune_card(id: String, known: bool) -> Control:
	var card := VBoxContainer.new()
	card.add_theme_constant_override("separation", roundi(6 * k))
	_into.add_child(card)
	if known:
		_panel.socket(card, ItemIcons.texture_for(Runes3D.res_key(id)), 78)
		_panel.middle(Kit.label(card, Runes3D.name_of(id), "Title"))
		_panel.middle(Kit.label(card, Runes3D.DEFS[id].use + "에 좋음", "Good"))
		_panel.rule(card)
		Kit.label(card, Runes3D.desc_of(id), "", true)
		Kit.label(card, "스킬에 붙이면", "Accent")
		Kit.label(card, Runes3D.skill_of(id), "", true)
	else:
		_panel.middle(Kit.label(card, "???", "Title"))
		_panel.middle(Kit.label(card, Runes3D.hint(id), "", true))
	return card


func _altar_result(tree: SceneTree, ring: RuneRing, side: VBoxContainer) -> void:
	var sheet := _panel.paper(side)
	_into = sheet
	if _altar.is_empty():
		if _altar_made != "":
			ring.show_rune(_altar_made)
			_panel.middle(_line("완성했습니다", "Accent"))
			_rune_card(_altar_made, true).name = "AltarMade"
		else:
			_panel.middle(_line("룬을 올리세요", "Title"))
			_panel.rule(sheet)
			_line("둘 넘게 올리면 하나로 합칩니다. 순서는 상관없습니다." if not Runes3D.stock(tree).is_empty() else "보관 중인 룬이 없습니다.")
			_line("이미 합친 룬을 하나만 올리면 다시 나눌 수 있습니다.", "Small")
		return
	var request := Runes3D.craft_id()
	if _altar.size() == 1:
		var id: String = _altar[0]
		_rune_card(id, true)
		if Runes3D.elements_of(id).size() > 1:
			_into = side
			_materials(Runes3D.SPLIT_COST, "MatsSplit")
			var block := Runes3D.split_block(tree, id)
			var part: Button = _panel.primary(side, "나누기" if block == "" else block, func():
				if Runes3D.split(tree, id, request):
					_altar.clear()
					_after_action("%s을 나눴습니다" % Runes3D.name_of(id)))
			part.name = "RuneSplit"
			part.disabled = block != ""
			_panel.middle(_line("%s을 돌려받습니다" % _names(Runes3D.recipe_of(id)), "Small"))
		return
	var letters: Array = []
	for part in _altar:
		letters.append_array(Runes3D.elements_of(part))
	var made := Runes3D.mix(_altar)
	if made.is_empty():
		_line(Runes3D.NOT_READY, "Head").name = "AltarNotReady"
		_line("룬과 골드는 쓰지 않습니다.", "Small")
		_orbs("든 원소", letters).name = "AltarElements"
		return
	var id: String = made.id
	var known := Runes3D.is_known(tree, id)
	var seen := Runes3D.is_seen(tree, _altar)
	ring.show_rune(id if seen else "?")
	_rune_card(id, seen).name = "AltarResult"
	_panel.rule(sheet)
	_orbs("든 원소", letters).name = "AltarElements"
	_orbs("돌려받는 원소", made.left).name = "AltarLeft"
	var warn: bool = not made.opened.is_empty()
	var asked := _altar_asked == Runes3D.mix_key(_altar)
	if warn:
		_line("%s이 풀립니다. 원소는 돌려받지만 다시 만들어야 합니다." % ", ".join(PackedStringArray(made.opened.map(func(p): return Runes3D.name_of(p)))), "Bad").name = "AltarOpens"
	_into = side
	var cost := Runes3D.fuse_cost(tree, _altar)
	if cost.is_empty():
		_panel.middle(_line("처음 해 보는 조합은 재료가 들지 않습니다.", "Good"))
	else:
		_materials(cost, "MatsFuse")
	var block := Runes3D.fuse_block(tree, _altar)
	var fuse: Button = _panel.primary(side, block if block != "" else "그래도 합치기" if warn and asked else "합치기", func():
		if warn and not asked:   # 큰 룬이 풀리는 조합은 한 번 더 묻는다
			_altar_asked = Runes3D.mix_key(_altar)
			_show_rune_altar()
			return
		if Runes3D.fuse(tree, _altar, request) != "":
			_altar.clear()
			_altar_asked = ""
			_altar_made = id
			_after_action("%s 완성%s" % [Runes3D.name_of(id), "" if known else " · 새 룬을 알아냈습니다"]))
	fuse.name = "RuneFuse"
	fuse.disabled = block != ""


static func _names(ids: Array) -> String:
	return " + ".join(PackedStringArray(ids.map(func(part): return Runes3D.short_name(part))))


## 원소 구슬 한 줄: 이름표와 기본 룬 그림 ×개수.
func _orbs(title: String, letters: Array) -> Control:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", roundi(6 * k))
	_into.add_child(row)
	Kit.label(row, title + (": 없음" if letters.is_empty() else ""), "Small")
	for c in Runes3D.BASE:
		if letters.has(c):
			var orb := HBoxContainer.new()
			orb.add_theme_constant_override("separation", roundi(2 * k))
			row.add_child(orb)
			Kit.picture(orb, ItemIcons.texture_for(Runes3D.res_key(c)), Vector2.ONE * 24 * k)
			Kit.label(orb, "%s %d" % [Runes3D.ELEMENTS[c].name, letters.count(c)], "Small")
	return row


var _codex_pick := ""


var _at_altar := false   # 도감을 제단에서 폈는가, 점원에게서 폈는가


## 제단은 합치기와 도감, 점원은 공방 키우기와 도감. 두 쪽을 깃발로 오간다.
func _rune_tabs(codex: bool) -> void:
	var grow := _panel.add_tab("룬 합치기" if _at_altar else "공방 키우기", _show_rune_altar if _at_altar else _show_rune_counter)
	grow.name = "OpenRuneAltar" if _at_altar else "OpenRuneGrowth"
	var book := _panel.add_tab("룬 도감", _show_rune_codex)
	book.name = "OpenRuneCodex"
	_panel.choose_tab(book if codex else grow)


## 도감: 가장 많은 원소로 나눈 다섯 쪽. 아는 룬을 고르면 만드는 법이 보이고 제단에 올릴 수 있다.
func _show_rune_codex() -> void:
	var tree := get_tree()
	_open_panel("rune_codex", "룬 제단" if _at_altar else "공방 점원", ["gold", "runebloom"])
	_rune_tabs(true)
	var ids := Runes3D.live_ids()
	var known := ids.filter(func(id): return Runes3D.is_known(tree, id))
	var page: Array = ids.filter(func(id): return Runes3D.page_of(id) == _codex_page)
	if _codex_pick not in page:
		var first: Array = page.filter(func(id): return id in known)
		_codex_pick = first[0] if not first.is_empty() else page[0] if not page.is_empty() else ""
	var columns := _panel.columns(_body)
	columns[0].get_parent().size_flags_vertical = Control.SIZE_EXPAND_FILL
	var shelf := Kit.board(columns[0], "Card")
	shelf.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", roundi(10 * k))
	shelf.add_child(left)
	var head := HBoxContainer.new()
	left.add_child(head)
	Kit.label(head, "알아낸 룬", "Head").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Kit.label(head, "%d / %d" % [known.size(), ids.size()], "Num").name = "RuneCodexCount"
	var tabs := HBoxContainer.new()
	left.add_child(tabs)
	_into = tabs
	for entry in Runes3D.BASE + ["="]:
		var b := _button("균형" if entry == "=" else Runes3D.ELEMENTS[entry].name, "", func():
			_codex_page = entry
			_show_rune_codex(), "CodexPage_" + ("even" if entry == "=" else entry))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 34 * k
		b.toggle_mode = true
		b.button_pressed = entry == _codex_page
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", roundi(8 * k))
	grid.add_theme_constant_override("v_separation", roundi(8 * k))
	left.add_child(grid)
	for id in page:
		var tile := _rune_tile(grid, id, Runes3D.short_name(id) if id in known else "", true, func():
			_codex_pick = id
			_show_rune_codex(), id in known)
		tile.name = "Codex_" + id
		tile.custom_minimum_size = Vector2(114, 122) * k
		tile.toggle_mode = true
		tile.button_pressed = id == _codex_pick
	if _codex_pick == "":
		return
	var sheet := _panel.paper(columns[1])
	_into = sheet
	var id := _codex_pick
	_rune_card(id, id in known)
	var need := Runes3D.recipe_of(id).duplicate()
	if id not in known or need.size() < 2:
		return
	_panel.rule(sheet)
	Kit.label(sheet, "만드는 법", "Accent")
	var recipe := HBoxContainer.new()
	recipe.alignment = BoxContainer.ALIGNMENT_CENTER
	recipe.add_theme_constant_override("separation", roundi(6 * k))
	sheet.add_child(recipe)
	for i in need.size():
		if i > 0:
			Kit.label(recipe, "+", "Head")
		var one := VBoxContainer.new()
		one.add_theme_constant_override("separation", 0)
		recipe.add_child(one)
		_panel.socket(one, ItemIcons.texture_for(Runes3D.res_key(need[i])), 38 if need.size() > 2 else 48)
		_panel.middle(Kit.label(one, Runes3D.short_name(need[i]), "Small"))
	var found := Runes3D.found_mixes(tree, id)
	if not found.is_empty():
		_line("내가 찾은 다른 조합: " + ", ".join(PackedStringArray(found.map(_names))), "Small").name = "CodexFound_" + id
	var short := need.any(func(part): return Runes3D.stock(tree).get(part, 0) < need.count(part))
	var block := "제단 칸이 모자랍니다" if need.size() > Runes3D.altar_slots(tree) else "룬이 모자랍니다" if short else ""
	var load_button: Button = _panel.primary(columns[1], "제단에 올리기" if block == "" else block, func():
		_altar = need
		_altar_made = ""
		_show_rune_altar())
	load_button.name = "CodexLoad_" + id
	load_button.disabled = block != ""


func _show_rune_counter() -> void:
	var tree := get_tree()
	_open_panel("rune_counter", "공방 점원", ["gold", "stone", "arcane_dust"])
	_at_altar = false
	_rune_tabs(false)
	var lv := Runes3D.smith_level(tree)
	var block := _day_block()
	if block == "":
		block = Runes3D.upgrade_block(tree)
	_growth("공방 키우기", "제단에 룬을 더 많이 올릴 수 있습니다." if lv <= Runes3D.ready_level() else "지금은 제단 %d칸만 쓸 수 있습니다. 남은 칸은 그 룬이 준비되면 열립니다." % Runes3D.altar_slots(tree),
		Runes3D.LEVEL_EFFECTS, lv, Runes3D.next_cost(tree), block, func(): if Runes3D.upgrade(tree): _after_action("룬 공방 Lv.%d" % Runes3D.smith_level(tree)), "RunesmithUpgrade")


## 둥근 제단: 네 자리가 고리 위에 놓이고 가운데에 나올 룬이 뜬다.
class RuneRing extends PanelContainer:
	const GLOW := Color(0.5, 0.82, 1.0)
	var k := 1.0
	var filled := 0
	var slots := Control.new()
	var _center: TextureRect
	var _mystery: Label

	func _init() -> void:
		theme_type_variation = "Socket"
		slots.name = "AltarSlots"
		add_child(slots)
		slots.draw.connect(_paint)
		slots.resized.connect(_place)
		_center = Kit.picture(self, null, Vector2.ZERO)
		_mystery = Kit.label(self, "?", "Title")
		_mystery.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_mystery.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_mystery.hide()

	func show_rune(id: String) -> void:
		_mystery.visible = id == "?"
		_center.texture = ItemIcons.texture_for(Runes3D.res_key(id)) if id != "?" else null

	func _radius() -> float:
		return minf(slots.size.x, slots.size.y) * 0.5 - 38 * k

	func _spot(i: int) -> Vector2:
		return slots.size * 0.5 + Vector2.UP.rotated(TAU * i / 4.0) * _radius()

	func _place() -> void:
		for i in slots.get_child_count():
			var b: Control = slots.get_child(i)
			b.size = Vector2.ONE * 66 * k
			b.position = _spot(i) - b.size * 0.5
		slots.queue_redraw()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_SORT_CHILDREN and _center != null:
			_center.custom_minimum_size = Vector2.ONE * 84 * k
			for child in [_center, _mystery]:
				child.size_flags_horizontal = SIZE_SHRINK_CENTER
				child.size_flags_vertical = SIZE_SHRINK_CENTER
			_mystery.add_theme_font_size_override("font_size", roundi(44 * k))

	func _paint() -> void:
		var c := slots.size * 0.5
		slots.draw_rect(Rect2(Vector2.ZERO, slots.size), Color(0.13, 0.17, 0.36, 0.55))
		for i in 6:
			slots.draw_circle(c, _radius() * (1.15 - i * 0.16), Color(0.3, 0.45, 0.95, 0.05))
		for ring in [_radius(), 56 * k]:
			slots.draw_arc(c, ring, 0, TAU, 96, Color(GLOW, 0.16), 11 * k, true)
			slots.draw_arc(c, ring, 0, TAU, 96, Color(GLOW, 0.75), 2.2 * k, true)
		for i in filled:
			var to := _spot(i)
			slots.draw_line(c + (to - c).normalized() * 56 * k, to, Color(GLOW, 0.2), 9 * k, true)
			slots.draw_line(c + (to - c).normalized() * 56 * k, to, Color(0.85, 0.96, 1.0, 0.9), 2.4 * k, true)


func _time() -> Node:
	return get_node_or_null("/root/GameTime")
