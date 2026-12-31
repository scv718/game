extends RefCounted

const P := preload("res://ui/field_hud/ink.gd")
const Hit := preload("res://ui/field_hud/hud_button.gd")
const GREY := preload("res://ui/field_hud/memorial.gdshader")
const CRESTS := ["01_wolf", "02_eagle", "03_stag", "04_lion", "05_raven", "06_snake", "07_bear", "08_ram", "09_griffin", "10_dragon"]
const ANIMALS := ["늑대", "독수리", "사슴", "사자", "까마귀", "뱀", "곰", "산양", "그리핀", "용"]
const COLORS := ["8a4a3c", "3b6c8c", "7d6a86", "6a4a86", "3f6b52", "6d5a3f"]
static var _shades := {}
static var _faces := {}
static var _grey: ShaderMaterial


static func grayscale() -> ShaderMaterial:
	if not _grey:
		_grey = ShaderMaterial.new()
		_grey.shader = GREY
	return _grey


static func _back(number: int) -> Texture2D:
	var key: String = COLORS[(number - 1) % COLORS.size()]
	if not _shades.has(key):
		var t := GradientTexture2D.new()
		t.gradient = Gradient.new()
		t.gradient.colors = PackedColorArray([Color(key), Color("171a2d")])
		t.width = 66
		t.height = 66
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.50, 0.46)
		t.fill_to = Vector2(1.32, 0.46)
		_shades[key] = t
	return _shades[key]


static func face(look: String) -> Texture2D:
	if not _faces.has(look):
		var path := "res://ui/portraits/" + look + ".png"
		_faces[look] = load(path) if ResourceLoader.exists(path) else P.Style.portrait(look)
	return _faces[look]


static func caption(q: Dictionary) -> String:
	var kinds := PackedStringArray()
	if q.pikes > 0:
		kinds.append("창병 %d" % q.pikes)
	if q.bows > 0:
		kinds.append("궁수 %d" % q.bows)
	return " · ".join(kinds) + "명" if not kinds.is_empty() else "병사 없음"


static func crest(number: int, small: bool) -> String:
	return "squad_" + CRESTS[(number - 1) % CRESTS.size()] + ("_small" if small else "")


static func portrait(b: Hit) -> void:
	if b.data.is_empty():
		return
	var d := b.data
	var dip := Vector2(0, 2 if b.button_pressed else 0)
	P.stamp(b, "merc_frame" + b.suffix())
	b.draw_texture(_back(d.number), Vector2(8, 7))
	var tex := face(d.look)
	if tex != null:
		# 머리만 윗틀 앞에 내민다. 옆면과 체력 줄 아래로는 그리지 않는다.
		if tex is AtlasTexture:
			P.image(b, tex, Vector2(40, 31) + dip, 65)
		else:
			var rect := Rect2(Vector2(-3, -22) + dip, Vector2(87, 87))
			var crop := Rect2(6, -12, 69, 77)
			var factor := tex.get_size() / rect.size
			b.draw_texture_rect_region(tex, crop, Rect2((crop.position - rect.position) * factor, crop.size * factor))
	var hp := clampf(d.ratio, 0, 1)
	var danger: bool = hp < 0.30 and not d.dead
	var fill := Color("d8483c") if danger else Color("7fb653")
	b.draw_rect(Rect2(6, 63, 69, 12), P.BLACK)
	b.draw_rect(Rect2(8, 66, 65, 7), Color("3a1d24"))
	if hp > 0:
		var w := maxf(1, roundf(65 * hp))
		b.draw_rect(Rect2(8, 66, w, 7), fill)
		b.draw_rect(Rect2(8, 66, w, 1.5), fill.lerp(Color.WHITE, 0.45))
		b.draw_rect(Rect2(8, 72, w, 1.5), fill.lerp(P.BLACK, 0.35))
	if b.active or danger:
		var col := P.EDGE if b.active else Color("ff5a48")
		var thickness := 3.0 if b.active else 1.5
		b.draw_polyline(PackedVector2Array([Vector2(0, 10), Vector2(0, 80), Vector2(80, 80), Vector2(80, 10)]), col, thickness)
		if danger and b.active:
			b.draw_polyline(PackedVector2Array([Vector2(3, 10), Vector2(3, 77), Vector2(77, 77), Vector2(77, 10)]), Color("ff5a48"), 2.0)


static func shield(b: Hit) -> void:
	if b.data.is_empty():
		return
	var d := b.data
	var small := b.size.x < 60
	var suffix := b.suffix()
	var asset := crest(d.number, small)
	if b.active:
		P.stamp(b, asset + "_selected")
	if not b.active or b.button_pressed:
		P.stamp(b, asset + suffix)
	var w := 54 if small else 63
	var h := 57 if small else 69
	var count: int = d.pikes + d.bows
	b.draw_rect(Rect2(0, h, w, 9), P.BLACK)
	# 여섯 칸을 넘는 고레벨 훈련장은 부대 정원에 비례해 채운다. 정확한 수는 이름표에 남는다.
	var filled := ceili(6.0 * count / maxi(6, int(d.get("capacity", 6))))
	for i in 6:
		var chip := "pip_empty" if i >= filled else ("pip_low" if count <= 2 else "pip_ok")
		var x := roundf(1.5 + i * (w - 1.5) / 6.0)
		var edge := roundf(1.5 + (i + 1) * (w - 1.5) / 6.0)
		b.draw_texture_rect(P.art(chip), Rect2(x, h + 1.5, edge - x - 1.5, 6), false)
	var bw := 20 if d.number < 10 else 25
	var badge := P.art("num_badge")
	if bw == 20:
		b.draw_texture_rect(badge, Rect2(-6, -5, 20, 21), false)
	else:
		b.draw_texture_rect_region(badge, Rect2(-6, -5, 14, 21), Rect2(0, 0, 28, 42))
		b.draw_texture_rect_region(badge, Rect2(8, -5, 11, 21), Rect2(18, 0, 22, 42))
	P.label(b, Vector2(-6 + bw * 0.5, 5.5), str(d.number), 14, Color("fff6dc"), 800)
