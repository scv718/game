extends Control

## 배치·전투 화면에 진지 깃발과 부대 위치, 적이 오는 길을 표시한다.

const Style := preload("res://scripts/board_style.gd")
const Timber := preload("res://scripts/timber.gd")
const P := preload("res://ui/field_hud/ink.gd")
const Badges := preload("res://ui/field_hud/badges.gd")
const RING := Vector2(78, 31)   # 땅에 놓인 고리의 반지름
const OFFSETS := [0, 22, -22, 44, -44, 66, -66, 92, -92]   # 이름판을 위아래로 비켜 거는 거리
const SETTLE := 350   # 밀리초
const FRONT := {"west": "front", "small": "front_small"}
var ui: Control
var k := 1.0
var flags := {}   # 진지 id → Button
var omens := {}   # 문("west"·"small") → 그 길의 적 표시
var marks: Control   # 땅에 놓인 고리
var _mark_rows: Array = []
var _spots := {}   # 진지 id → [이름판을 건 자리, 그 자리가 가장 좋았던 때]
var _omen_key := ""
var _omen_counts := {}   # 문 → 오늘 밤 그 길로 올 적
var _held: Array = []   # 그린 나무 그림을 붙든다
var _carried := false


func _init(hud: Control, unit: float) -> void:
	ui = hud
	k = unit
	name = "BoardTags"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for post in DefensePosts3D.POSTS:
		if DefensePosts3D.is_main(post):
			_add_flag(post)
	marks = Control.new()
	marks.name = "SquadMarks"
	marks.hide()
	marks.z_index = -1  # 성벽에 마우스를 올렸을 때 체력 숫자를 가리지 않는다.
	marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marks.draw.connect(_draw_marks)
	add_child(marks)
	move_child(marks, 0)
	for gate in FortressLayout3D.ENEMY_ROADS:
		var omen := Control.new()
		omen.name = "RoadOmen_" + gate
		omen.mouse_filter = Control.MOUSE_FILTER_IGNORE
		omen.draw.connect(_draw_omen.bind(omen, gate))
		add_child(omen)
		omens[gate] = omen


func refresh() -> void:
	_held.clear()
	for post in flags:
		flags[post].queue_redraw()
	for gate in omens:
		omens[gate].queue_redraw()
	_refresh_omen()


func _tag() -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for state in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	return b


func _text(on: Control, at: Vector2, text: String, points: float, color: Color, head := true, outline := 0) -> float:
	var font: Font = Style.head() if head else on.get_theme_default_font()
	if outline > 0:
		on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(points), outline, Color(0, 0, 0, 0.75))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(points), color)
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(points)).x


# ── 진지 이름판 ─────────────────────────────────────────────

func _add_flag(post: String) -> void:
	var b := _tag()
	b.name = "Flag_" + post
	b.draw.connect(_draw_flag.bind(b, post))
	b.pressed.connect(func(): ui.post_pressed(post))
	b.set_drag_forwarding(Callable(), func(_at, data): return ui.can_station(data), func(_at, data): ui.station(data, post))
	b.tooltip_text = "%s\n초상이나 방패를 끌어다 놓으면 이곳을 맡습니다" % DefensePosts3D.name_of(post)
	add_child(b)
	flags[post] = b


## 이름판(이름, 용병 수) 아래에 맡은 용병 얼굴과 부대 방패를 건다.
func _draw_flag(b: Button, post: String) -> void:
	var crew: Dictionary = ui.crew_of(post)
	var u := 1.2 * k
	var title := DefensePosts3D.name_of(post)
	var empty: bool = crew.elites.is_empty() and crew.squads.is_empty()
	var side: String = crew.note if crew.note != "" else "비었음" if empty else "용병 %d" % crew.elites.size() if not crew.elites.is_empty() else ""
	var moving: Variant = _holding()
	var ready: bool = moving is Dictionary and ui.can_station(moving)
	if ready:
		side = "놓기"
	var points := 14.0
	var wide := Style.head().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(points)).x + Style.BODY.get_string_size(side, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(12)).x + 34 * k
	wide = maxf(wide, 112 * k)
	var tall := 27.0 * k
	var tile := 30.0 * k
	var row: float = (crew.elites.size() + crew.squads.size()) * (tile + 3 * k)
	b.size = Vector2(maxf(wide, row), tall + (0.0 if empty else tile + 10 * k)).round()
	var flip: bool = b.get_meta("left", false)   # 고리 왼쪽에 걸리면 고리 쪽(오른쪽)에 붙인다
	b.draw_set_transform(Vector2(b.size.x - wide if flip else 0.0, 0))
	var lit := b.is_hovered() or ready and Rect2(Vector2.ZERO, b.size).has_point(b.get_local_mouse_position())
	Timber.paint(b.get_canvas_item(), Rect2(0, 0, wide, tall), "plaque_on" if lit else "plaque", u, Color.WHITE, 5 * k, _held)
	_text(b, Vector2(10 * k, 19 * k), title, points, Style.BONE)
	var tone := Style.BAD if crew.note != "" else Color("ffd98a") if ready else Color("cbb59a")
	_text(b, Vector2(wide - 10 * k - Style.BODY.get_string_size(side, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(12)).x, 18.5 * k), side, 12, tone, false)
	b.draw_set_transform(Vector2(b.size.x - row if flip else 0.0, 0))
	var x := 0.0
	var y := tall + 5 * k
	for look in crew.elites:
		var picture := Badges.face(look)
		Timber.paint(b.get_canvas_item(), Rect2(x, y, tile, tile), "socket", u * 0.8, Color.WHITE, 0.0, _held)
		if picture != null:
			b.draw_texture_rect(picture, Rect2(x + 2 * k, y + 2 * k, tile - 4 * k, tile - 4 * k), false)
		x += tile + 3 * k
	for chip in crew.squads:   # [번호, 색, 인원]
		var shield: Texture2D = P.art(Badges.crest(chip[0], false))
		var span := shield.get_size() * ((tile + 2 * k) / shield.get_height())
		b.draw_texture_rect(shield, Rect2(Vector2(x + (tile - span.x) / 2, y - k), span), false)
		x += tile + 3 * k


func _holding() -> Variant:
	var hand: Variant = get_viewport().gui_get_drag_data() if get_viewport().gui_is_dragging() else null
	return hand if hand is Dictionary else ui.picked()


## 진지마다 땅에 놓인 고리. 놓을 수 있는 동안 밝아진다.
func _draw_marks() -> void:
	for row in _mark_rows:   # [화면 위치, 비었는지, 밝은지, 고리 크기, 이름판 쪽 끝]
		var side: Vector2 = RING * k * row[3]
		var from: Vector2 = row[0] + side * ((row[4] - row[0]) / side).normalized()
		marks.draw_line(from, row[4], Color(0.08, 0.04, 0.03, 0.5), 5 * k, true)
		marks.draw_line(from, row[4], Color("fff1d5", 0.8), 2 * k, true)
		var ink := Color("fff1d5", 0.95 if row[2] else 0.55 if row[1] else 0.8)
		for i in 18:
			var arc := PackedVector2Array()
			for j in 5:
				var a := TAU * (i + j * (0.25 if row[2] else 0.16)) / 18.0
				arc.append(row[0] + Vector2(cos(a), sin(a)) * side)
			marks.draw_polyline(arc, Color(0.08, 0.04, 0.03, 0.5), 6 * k, true)
			marks.draw_polyline(arc, ink, 3.2 * k, true)


# ── 적이 오는 길 ──────────────────────────────────────────

func _refresh_omen() -> void:
	_omen_counts = ui.raid_gates()
	if str(_omen_counts) != _omen_key:
		_omen_key = str(_omen_counts)
		for gate in omens:
			omens[gate].queue_redraw()


func _draw_omen(omen: Control, gate: String) -> void:
	if int(_omen_counts.get(gate, 0)) == 0:
		return
	for i in 3:   # 길 위의 화살표
		var y := (38 + i * 24) * k
		var chevron := PackedVector2Array([Vector2(-15, y / k), Vector2(0, y / k + 11), Vector2(15, y / k)])
		for p in chevron.size():
			chevron[p] *= k
		omen.draw_polyline(chevron, Color("2a0d10"), 9 * k, true)
		omen.draw_polyline(chevron, Color("e2553f").lightened(i * 0.08), 5 * k, true)
	var words := "적 %d명" % _omen_counts[gate]
	var wide := Style.head().get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, ui.fs(14)).x + 24 * k
	var from := -24 * k - wide if omen.get_meta("left", false) else 24 * k
	Timber.paint(omen.get_canvas_item(), Rect2(from, 2 * k, wide, 27 * k), "plaque", 1.2 * k, Color.WHITE, 5 * k, _held)
	_text(omen, Vector2(from + 12 * k, 21 * k), words, 14, Style.BONE)
	Timber.paint(omen.get_canvas_item(), Rect2(-17 * k, -2 * k, 34 * k, 34 * k), "round", 1.2 * k, Color.WHITE, 0.0, _held)
	omen.draw_texture_rect(ui._icon("threat"), Rect2(-10 * k, 5 * k, 20 * k, 20 * k), false)


# ── 화면 위치 ─────────────────────────────────────────────

func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var shown: bool = camera != null and ui.world_view_ready() and not ui.build_open and ui.elites_visible() and not UnitCommand3D.battle_on(get_tree())
	visible = shown
	marks.visible = shown and GameTime.get_phase() == GameTime.Phase.DAY
	if not shown:
		return
	var taken := _place_omens(camera)
	var room := get_viewport_rect()
	var moving: Variant = _holding()
	var carrying: bool = moving is Dictionary and ui.can_station(moving)
	var rings := []
	var spots := {}
	for post in flags:
		spots[post] = camera.unproject_position(DefensePosts3D.point_of(get_tree(), post)).round()
	for post in flags:
		var b: Button = flags[post]
		var at: Vector2 = spots[post]
		var ring := _ring_scale(post, spots)
		var others := []
		for other in spots:
			if other != post:
				var half: Vector2 = RING * k * _ring_scale(other, spots)
				others.append(Rect2(spots[other] - half, half * 2.0))
		var rect := _find_room(post, at, RING.x * k * ring, b.size, taken, others, room)
		b.visible = rect != Rect2()
		if not b.visible:
			continue
		b.position = rect.position
		taken.append(rect.grow(3 * k))
		var left := rect.get_center().x < at.x
		if left != bool(b.get_meta("left", false)):
			b.set_meta("left", left)
			b.queue_redraw()
		# 이름판 높이(아래 방패 줄은 빼고)에서 고리와 잇는다
		rings.append([at, b.size.y < 40 * k, carrying, ring, Vector2(rect.end.x if left else rect.position.x, rect.position.y + 13.5 * k)])
		if carrying or _carried:
			b.queue_redraw()
	_carried = carrying
	if str(rings) != str(_mark_rows):
		_mark_rows = rings
		marks.queue_redraw()


## 이웃 진지와 고리가 겹치지 않게 줄이는 비율. 고리와 같은 납작한 비율로 거리를 잰다.
func _ring_scale(post: String, spots: Dictionary) -> float:
	var near := 2.0
	for other in spots:
		if other != post:
			near = minf(near, ((spots[other] - spots[post]) / (RING * k)).length())
	return clampf(near * 0.48, 0.35, 1.0)


## 이름판 자리. 오른쪽·왼쪽을 가까운 높이부터 본다. 다른 이름판과 적 표시는 절대 덮지 않고, 다른 고리를 덮는 자리는
## 달리 없을 때만 쓴다. 지금 자리가 아직 괜찮으면 더 나은 자리가 SETTLE초 이어질 때만 옮긴다(화면이 움직일 때 떨지 않게).
## 빈 Rect2 = 자리 없음.
func _find_room(post: String, at: Vector2, reach: float, wide: Vector2, taken: Array, others: Array, room: Rect2) -> Rect2:
	var now := Time.get_ticks_msec()
	var last: Array = _spots.get(post, [-1, now])   # [자리 번호, 그 자리가 가장 좋았던 마지막 때]
	for strict in [true, false]:
		var best := -1
		var rects := {}
		for i in OFFSETS.size() * 2:
			var x := reach + 12 * k if i % 2 == 0 else -reach - 12 * k - wide.x
			var rect := Rect2((at + Vector2(x, (OFFSETS[i / 2] - 14) * k)).round(), wide)
			if room.encloses(rect) and not taken.any(func(r): return r.intersects(rect)) \
					and not (strict and others.any(func(r): return r.intersects(rect))) and not ui.covered(rect):
				rects[i] = rect
				if best < 0:
					best = i
		if best < 0:
			continue
		if best != last[0] and rects.has(last[0]) and now - int(last[1]) < SETTLE:
			return rects[last[0]]
		_spots[post] = [best, now]
		return rects[best]
	return Rect2()


## 두 길의 적 표시를 앞 목책 위쪽, 그 높이에서 길이 지나는 곳에 세운다. 창이 가리면 글을 왼쪽에 걸고,
## 그래도 가리면 앞 목책과 문 사이로 내린다. 차지한 자리를 돌려준다.
func _place_omens(camera: Camera3D) -> Array:
	var out := []
	for gate in omens:
		var omen: Control = omens[gate]
		omen.visible = false
		if not marks.visible or int(_omen_counts.get(gate, 0)) == 0:
			continue
		var post := camera.unproject_position(DefensePosts3D.point_of(get_tree(), FRONT[gate]))
		for spot in [[maxf(14 * k, post.y - 168 * k), false], [maxf(14 * k, post.y - 168 * k), true], [post.y + 42 * k, false], [post.y + 42 * k, true]]:
			var at := Vector2(_road_x(camera, gate, spot[0] + 64 * k, post.x), spot[0]).round()   # 64 = 화살표 가운데
			var rect := Rect2(at + Vector2(-100 if spot[1] else -18, -3) * k, Vector2(118, 104) * k)
			if (spot[0] < post.y - 90 * k or spot[0] > post.y) and get_viewport_rect().encloses(rect) and not ui.covered(rect) \
					and not out.any(func(r): return r.intersects(rect)):
				omen.visible = true
				omen.position = at
				out.append(rect)
				if spot[1] != bool(omen.get_meta("left", false)):
					omen.set_meta("left", spot[1])
					omen.queue_redraw()
				break
	return out


## 화면 높이 y에서 그 문으로 가는 길의 가로 자리.
func _road_x(camera: Camera3D, gate: String, y: float, fallback: float) -> float:
	var x := fallback
	var road: Array = FortressLayout3D.ENEMY_ROADS[gate][0]
	for i in road.size() - 1:
		var a := camera.unproject_position(Vector3(road[i].x, 0, road[i].y))
		var b := camera.unproject_position(Vector3(road[i + 1].x, 0, road[i + 1].y))
		if y >= minf(a.y, b.y) and y <= maxf(a.y, b.y) and a.y != b.y:
			x = lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))
	return x
