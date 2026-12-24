extends Control

## 스킬이 어디를 때리는지 보여 주는 작은 칸 그림(2026-12-23). 아래 흰 칸이 시전자, 위가 적 쪽이다.
## 칸은 스킬 자료(kind·angle·count·width·radius)에서 만든다. 자료가 바뀌면 그림도 바뀐다.

const N := 9
const HIT := Color("e8615a")
const BOOST := Color("ffd27a")
const HELP := Color("86e6d6")
const CASTER := Vector2i(4, 8)
const MIDDLE := Vector2i(4, 4)
## 피해 대신 동료를 돕는 스킬.
const HELPING := ["low_smoke", "iron_standard", "shadow_decoy"]

var def := {}


static func is_centered(d: Dictionary) -> bool:
	return str(d.get("kind", "")) in ["self_aoe", "trigger", "behead", "iron_standard", "shadow_decoy"]


## 맞는 칸들.
static func cells(d: Dictionary) -> Array[Vector2i]:
	var kind := str(d.get("kind", "single"))
	var radius := clampf(float(d.get("radius", 0.0)) * 0.55, 1.0, 3.6)
	match kind:
		"passive":
			return _pick(func(p): return p.x == 4 and p.y in [2, 3, 4, 5, 6] or p.y == 3 and absi(p.x - 4) == 1 or p.y == 4 and absi(p.x - 4) == 2)
		"cone", "smash":
			var half := deg_to_rad(clampf(float(d.get("angle", 80.0)), 30.0, 170.0) / 2.0)
			var reach := 7.6 if d.has("reach") else 5.4
			return _pick(func(p):
				var v := Vector2(p - CASTER)
				return v.y < 0 and v.length() <= reach and absf(atan2(v.x, -v.y)) <= half)
		"line", "fixed_shot", "wave", "barrage":
			var wide := 1 if float(d.get("width", 0.0)) >= 1.3 else 0
			return _pick(func(p): return absi(p.x - 4) <= wide and p.y < 7)
		"split_ridge":
			return _pick(func(p): return p.y < 7 and p.y > 0 and absi(p.x - 4) == ceili((7 - p.y) / 2.0))
		"self_aoe", "trigger", "behead", "iron_standard", "shadow_decoy":
			return _pick(func(p): return p != MIDDLE and Vector2(p - MIDDLE).length() <= maxf(radius, 1.5) + 0.2)
		"wave_zone", "fire_barrier", "retreat_wedge", "volley_cordon":
			var deep := 4 if kind == "wave_zone" else 2
			return _pick(func(p): return p.x > 0 and p.x < 8 and p.y >= 2 and p.y < 2 + deep)
		"chain", "ember_transfer", "multi":
			var spots: Array[Vector2i] = [Vector2i(4, 3), Vector2i(2, 2), Vector2i(6, 2), Vector2i(1, 4), Vector2i(7, 4), Vector2i(4, 1)]
			return spots.slice(0, clampi(int(d.get("count", 2)), 2, 6))
		"area", "proj_aoe", "prison", "collapse", "compress", "judgment", "eclipse_suture", "low_smoke":
			return _pick(func(p): return Vector2(p - Vector2i(4, 3)).length() <= radius + 0.2)
	return [Vector2i(4, 3)]


static func _pick(test: Callable) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in N:
		for x in N:
			if test.call(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


func setup(d: Dictionary, side: float) -> void:
	def = d
	custom_minimum_size = Vector2(side, side)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("241c19"))
	var step := floorf(size.x / (N + 0.6))
	var from := ((size - Vector2.ONE * step * N) / 2).floor()
	for y in N:
		for x in N:
			draw_rect(Rect2(from + Vector2(x, y) * step, Vector2.ONE * (step - 1)), Color("3b312c"))
	var kind := str(def.get("kind", ""))
	var color := BOOST if kind == "passive" else HELP if kind in HELPING else HIT
	for p in cells(def):
		draw_rect(Rect2(from + Vector2(p) * step, Vector2.ONE * (step - 1)), color)
	if kind != "passive":
		draw_rect(Rect2(from + Vector2(MIDDLE if is_centered(def) else CASTER) * step, Vector2.ONE * (step - 1)), Color.WHITE)
