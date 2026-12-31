extends StyleBox

## 나무판(재질은 timber.gd). 낮과 밤에 같은 나무를 쓴다.
## 글꼴·초상·작은 버튼 모양처럼 HUD 조각들이 함께 쓰는 것도 여기 둔다.

const Self := preload("res://scripts/board_style.gd")
const Timber := preload("res://scripts/timber.gd")
const BODY: Font = preload("res://ui/fonts/IBMPlexSansKR-Medium.ttf")
const HEAD_FILE: Font = preload("res://ui/fonts/Hahmlet.ttf")
const WOOD := {
	false: {"d": Color("2a1810"), "m": Color("6b4226"), "l": Color("96633a"), "h": Color("c08a52"), "b": Color("e0b45c")},
	true: {"d": Color("2a1810"), "m": Color("6b4226"), "l": Color("96633a"), "h": Color("c08a52"), "b": Color("e0b45c")},
}
const BONE := Color("f5ecd8")
const TORCH := Color("ffd27a")
const GHOST := Color("86e6d6")
const GOOD := Color("c9e8a4")
const BAD := Color("ff9d8c")
const DARK_TEXT := Color("23140b")
const RAID := {"d": Color("2a0d12"), "m": Color("6d2029"), "h": Color("a84450")}
const GRADES := {"common": Color("b9ad98"), "rare": Color("6fa8dc"), "unique": Color("a87fe0"), "epic": Color("e0793f"), "legendary": Color("e8615a")}

static var night := false
static var _head: FontVariation
static var _faces := {}   # 직접 그리는 휘장이 다음 다시 그리기까지 그림을 붙들고 있어야 한다
static var _boxes: Array[WeakRef] = []

## 판 무늬 없이 한 색으로 칠한다(정보 창). 알파가 0이면 나뭇결.
var plain := Color.TRANSPARENT
var raid := false
## 위 판에 매단 것처럼 고리 두 개를 그린다.
var pins := false
var line := 3.0
## 0보다 크면 천장에서 내려온 밧줄 두 가닥의 길이(건물 안에 매단 판).
var rope := 0.0
var _held: Array = []


static func wood(pad: float, thick := 3.0) -> StyleBox:
	var box := Self.new()
	box.line = maxf(2.0, thick)
	box.content_margin_left = pad
	box.content_margin_right = pad
	box.content_margin_top = pad + box.line
	box.content_margin_bottom = pad
	_boxes.append(weakref(box))
	return box


## 낮밤이 바뀌면 이미 붙어 있는 판을 모두 다시 그린다.
static func set_night(value: bool) -> void:
	night = value
	_boxes = _boxes.filter(func(ref): return ref.get_ref() != null)
	for ref in _boxes:
		ref.get_ref().emit_changed()


static func tone(key: String) -> Color:
	return WOOD[night][key]


static func head() -> Font:
	if _head == null:
		_head = FontVariation.new()
		_head.base_font = HEAD_FILE
		_head.fallbacks = [BODY]   # 함렛에 없는 드문 한글(이름 바꾸기)
		_head.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 720}
	return _head


static func flat(color: Color, pad := 4.0, edge := Color.TRANSPARENT, width := 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_content_margin_all(pad)
	box.set_corner_radius_all(3)
	return box


## 3D로 찍은 얼굴이 있으면 그것, 없으면 도트 시트의 얼굴.
static func portrait(look: String) -> Texture2D:
	if not _faces.has(look):
		_faces[look] = _load_portrait(look)
	return _faces[look]


static func _load_portrait(look: String) -> Texture2D:
	var path := "res://ui/portraits/%s.png" % look
	var atlas := AtlasTexture.new()
	if ResourceLoader.exists(path):
		atlas.atlas = load(path)
		atlas.region = Rect2(26, 14, 140, 140)   # 192칸 그림에서 얼굴만
		return atlas
	if not ResourceLoader.exists(MercSprite3D.sheet_path(look)):
		return null
	atlas.atlas = load(MercSprite3D.sheet_path(look))
	atlas.region = MercSprite3D.portrait_region(atlas.atlas)
	return atlas


## 큰 판은 모서리에 무쇠를 댄 판, 낮은 판은 얇은 틀.
func _draw(item: RID, rect: Rect2) -> void:
	var unit := line * 0.42
	_held.clear()
	Timber.paint(item, rect, "board" if rect.size.y >= 60.0 * unit else "plaque", unit, Color("ff9a8c") if raid else Color.WHITE, 8.0 * unit, _held)
