extends Control

## 시간판(2026-12-22): 마을 위로 해와 달이 지나가고, 해 질 녘이 될수록 포탈이 커진다.
## 도트 한 칸을 px 배로 그린다. 글자와 단추는 HUD가 아래 판 위에 얹는다.

const Style := preload("res://scripts/board_style.gd")
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
const HOUSES := [[2, 7, 6], [11, 9, 10], [22, 7, 5], [31, 11, 8], [43, 7, 6]]
const RAMP := {"day": ["3f7391", "79a8a8", "d3cf9c"], "late": ["40518a", "b07d80", "f0bd78"],
	"dusk": ["29234e", "8b3d55", "f28b3e"], "night": ["0a0d1c", "1b1740", "4a2470"]}
const TOP := 14
const FRAME := 0.14

var px := 3
var sky := 27
var w := 134
var h := 66
var graves := 0
var enemies := 0
var boss := false
var night := false
var progress := 0.0
var _clock := 0.0
var _tick := 0
var _sky: ImageTexture
var _sky_key := ""


func setup(area: Vector2) -> void:
	px = maxi(2, roundi(area.x / 134.0))
	w = int(area.x / px)
	sky = int(area.y * 0.41 / px)
	h = int(area.y / px)
	custom_minimum_size = Vector2(w, h) * px
	size = custom_minimum_size


## 글자를 얹는 아래 판.
func face() -> Rect2:
	return Rect2(Vector2(7, TOP + sky + 2) * px, Vector2(w - 14, h - TOP - sky - 4) * px)


func set_state(is_night: bool, at: float, grave_count: int, enemy_count: int, has_boss: bool) -> void:
	night = is_night
	progress = clampf(at, 0.0, 1.0)
	graves = grave_count
	enemies = enemy_count
	boss = has_boss
	queue_redraw()


func _process(delta: float) -> void:
	_clock += delta
	if _clock >= FRAME:
		_clock = 0.0
		if Engine.time_scale > 0.0 and GameTime.get_time_scale() > 0.0:
			_tick += 1
			queue_redraw()


func _r(x: float, y: float, rw: float, rh: float, color: Color) -> void:
	draw_rect(Rect2(Vector2(x, y) * px, Vector2(rw, rh) * px), color)


static func _mix(stops: Array, at: float) -> Array:
	var i := mini(int(at * (stops.size() - 1)), stops.size() - 2)
	var f := at * (stops.size() - 1) - i
	return range(3).map(func(k): return Color(stops[i][k]).lerp(Color(stops[i + 1][k]), f))


func _sky_texture() -> ImageTexture:
	var key := "%s/%d/%d" % [night, int(progress * 180), w]
	if key == _sky_key:
		return _sky
	_sky_key = key
	var wide := w - 14
	var tones := RAMP.night.map(func(c): return Color(c)) if night else _mix([RAMP.day, RAMP.day, RAMP.late, RAMP.late, RAMP.dusk], progress)
	var sun := Vector2(lerpf(8, wide - 26, progress), 8) if night else Vector2(lerpf(18, wide - 15, progress), lerpf(6, 24, progress * progress))
	var glow := Color("e0e6f5") if night else Color("fff2c4").lerp(Color("ff9a4a"), progress)
	var image := Image.create(wide, sky, false, Image.FORMAT_RGBA8)
	for y in sky:
		for x in wide:
			var b: float = BAYER[(y & 3) * 4 + (x & 3)] / 16.0
			var q := clampf(y / 24.0 + b * 0.16, 0.0, 1.0) * 2.0
			var color: Color = tones[0].lerp(tones[1], roundf(q * 6) / 6.0) if q < 1.0 else tones[1].lerp(tones[2], roundf((q - 1.0) * 6) / 6.0)
			if night and y < 14 and fposmod(absf(sin(x * 91.7 + y * 47.3)) * 43758.0, 1.0) > 0.975:
				color = Color("e1e6ff")
			var d := Vector2(x, y).distance_to(sun)
			if d < 4.4 and not (night and Vector2(x - 2, y + 1).distance_to(sun) < 3.7):
				color = glow
			elif d < 11.0 and b > d / 11.0 - 0.6:
				color = color.lerp(glow, 0.25)
			image.set_pixel(x, y, color)
	_sky = ImageTexture.create_from_image(image)
	return _sky


func _draw() -> void:
	var c: Dictionary = Style.WOOD[night]
	for x in [16, w - 18]:   # 매단 줄
		for y in 9:
			_r(x + (y >> 1 & 1), y, 2, 1, c.h if y % 2 else c.l)
	var wide := w - 14
	draw_texture_rect(_sky_texture(), Rect2(Vector2(7, TOP) * px, Vector2(wide, sky) * px), false)
	var ground := TOP + sky - 5
	var dark := Color("0c0b1a") if night else Color("2c2438")
	var hill := Color("1a1730") if night else Color("4a3a48")
	var lit := Color("ffc861") if night or progress > 0.55 else Color("c9a27a")
	for x in wide:
		_r(7 + x, ground - 3 - roundf(sin(x * 0.09) * 2 + sin(x * 0.23)), 1, 8, hill)
	_r(7, ground, wide, 5, dark)
	for house in HOUSES:
		var x: int = 7 + house[0]
		_r(x, ground - house[2], house[1], house[2], dark)
		for r in ceili(house[1] / 2.0) + 1:
			_r(x - 1 + r, ground - house[2] - 1 - r, maxi(1, house[1] + 2 - r * 2), 1, dark)
		_r(x + 2, ground - house[2] + 2, 1, 2, lit)
		_r(x + house[1] - 3, ground - house[2] + 2, 1, 2, lit)
	_r(62, ground - 10, 5, 10, dark)
	for x in [61, 64, 66]:
		_r(x, ground - 12, 2 if x != 64 else 1, 2, dark)
	_r(64, ground - 7, 1, 2, lit)
	_draw_portal(ground, wide)
	_draw_frame(c)
	for i in mini(4, graves):   # 돌아올 망령
		var x := w - 13 - i * 9
		var y := TOP + sky + 4
		_r(x - 1, y + 3, 8, 8, c.d)
		_r(x, y + 2, 6, 8, Color("8d93a3"))
		_r(x + 1, y + 1, 4, 1, Color("8d93a3"))
		_r(x + 2, y + 4, 2, 4, Color("565c6e"))
		_r(x + 1, y + 5, 4, 1, Color("565c6e"))
		var lick := (_tick + i) % 3
		_r(x + 2, y - 3 + lick % 2, 2, 4 - lick % 2, Color("6fe0cf"))
		_r(x + 2 + lick % 2, y - 4 + lick, 1, 2, Color("e6fff9"))


func _draw_portal(ground: int, wide: int) -> void:
	var open := 1.0 if night else 0.35 + 0.4 * clampf((progress - 0.6) / 0.4, 0.0, 1.0)
	var ph := roundi(8 + open * 8)
	var pw := roundi(3 + open * 4)
	var cx := 7 + wide - 15
	for y in range(-ph, 1):
		for x in range(-pw - 1, pw + 2):
			var e := pow(float(x) / pw, 2) + pow((y + ph * 0.42) / (ph * 0.58), 2)
			var low := y > -ph * 0.42
			if low and absi(x) <= pw or e < 1.02:
				var rim: bool = absi(x) >= pw if low else e > 0.68
				var color := Color("a44bf0") if posmod(x + y + _tick, 3) else Color("f0b4ff")
				if not rim:
					color = Color("1c0a30") if posmod(x * 3 + y + _tick, 5) else Color("3d1568")
				_r(cx + x, ground + y, 1, 1, color)
	if not night:
		return
	var count := mini(26, enemies)
	for i in count:
		var x := cx - pw - 4 - (count - 1 - i) * (1.75 if count > 18 else 2.0)
		var bob := (i + _tick) % 2
		if boss and i == count - 1:
			_r(x - 3, ground - 8, 5, 8, Color("e6a4ff"))
			_r(x - 2, ground - 7, 4, 7, Color("150a24"))
		else:
			_r(x - 1, ground - 4 - bob, 2, 4, Color("d58bff"))
			_r(x, ground - 3 - bob, 1, 3, Color("150a24"))


func _draw_frame(c: Dictionary) -> void:
	_r(2, 9, w - 4, 5, c.d)
	_r(3, 10, w - 6, 3, c.l)
	_r(3, 10, w - 6, 1, c.h)
	for x in [2, w - 7]:
		_r(x, TOP, 5, sky, c.d)
		_r(x + 1, TOP, 3, sky, c.l)
	var y := TOP + sky
	_r(2, y, w - 4, h - y, c.d)
	_r(3, y + 1, w - 6, h - y - 2, c.m)
	_r(3, y + 1, w - 6, 1, c.h)
	for i in 14:
		_r(5 + i * 37 % (w - 24), y + 4 + i * 5 % 16, 5 + i * 3 % 8, 1, c.m.lerp(c.l, 0.33) if i % 2 else c.m.lerp(c.d, 0.27))
	for p in [Vector2(4, 11), Vector2(w - 6, 11), Vector2(4, h - 5), Vector2(w - 6, h - 5)]:
		_r(p.x, p.y, 2, 2, c.b)
	var cx := w / 2
	_r(cx - 5, 7, 10, 9, c.d)
	if night:   # 가운데 문장: 밤은 포탈 보석, 낮은 해
		_r(cx - 4, 8, 8, 7, c.h)
		_r(cx - 3, 9, 6, 5, Color("1c0a30"))
		_r(cx - 2, 9, 4, 5, Color("a44bf0") if _tick % 6 < 3 else Color("c987ff"))
		_r(cx - 1, 10, 1, 2, Color("f7d8ff"))
	else:
		_r(cx - 4, 8, 8, 7, c.b)
		_r(cx - 2, 9, 4, 5, Color("fff0b0"))
		_r(cx - 7, 11, 2, 1, c.b)
		_r(cx + 5, 11, 2, 1, c.b)
		_r(cx - 1, 5, 2, 2, c.b)
