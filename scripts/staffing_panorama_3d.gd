extends Control

signal picked(payload: Dictionary)
signal destination(kind: String, payload: Dictionary)

const LAND := preload("res://ui/staffing_panorama.png")
const MINER := preload("res://assets/production/ai_workers/miner.png")
const LOGGER := preload("res://assets/production/ai_workers/lumberjack.png")
const GUARD := preload("res://assets/production/ai_mercs/sheets/militia_spear.png")
const SITES := preload("res://scripts/medieval_quarry_site_3d.gd")
const CENTERS := {"west_gate": 125, "square": 358, "quarry": 602, "lumber": 845}
const NAMES := {"west_gate": DefensePosts3D.POSTS["west_gate"][0], "square": "광장", "quarry": "채석장", "lumber": "벌목장"}
var people := {}
var selection := {}
var hovered := ""
var phase := 0
var elapsed := 0.0
var night := false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_exited.connect(func(): hovered = ""; queue_redraw())

func sync(data: Dictionary, is_night: bool, squads: Node) -> void:
	selection = data
	night = is_night
	people = {"west_gate": [], "square": [], "quarry": [], "lumber": []}
	for worker in get_node("/root/WorkerRoster").get_workers():
		var site: Object = worker.get_workplace()
		if site != null and not site.has_meta("work_site"):
			continue
		var place := str(site.get_meta("work_site")) if site != null else "square"
		if people.has(place):
			people[place].append({"look": "miner" if worker.job == WorkerData.Job.MINER else "lumberjack", "kind": "worker", "id": worker.id})
	if squads != null:
		var on_tower := WatchTower3D.garrisoned_ids(get_tree())
		for squad in squads.squads:
			var post := DefensePosts3D.post_of_squad(squad)
			if post in ["west_gate", "square"]:
				for i in mini(int(squad.soldiers), 3):
					people[post].append({"look": "guard", "kind": "squad", "id": squad.id})
		for merc in squads.elite_list():
			var post := DefensePosts3D.post_of_merc(merc)
			if post in ["west_gate", "square"] and not on_tower.has(merc.id):
				people[post].append({"look": "guard", "kind": "merc", "id": merc.id})
	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	elapsed += delta
	if elapsed >= 0.15:
		elapsed = 0
		phase = (phase + 1) % 6
		queue_redraw()

func place_at(pos: Vector2) -> String:
	var at := pos / size * LAND.get_size()
	if at.y < 100 or at.y > 303:
		return ""
	var best := ""
	var distance := INF
	for place in CENTERS:
		var dx := absf(at.x - float(CENTERS[place]))
		if dx < distance and dx < 120:
			distance = dx
			best = place
	return best

func _feet(place: String, index: int) -> Vector2:
	return Vector2(float(CENTERS[place]) - 28 + (index % 4) * 20, 237 + floori(index / 4.0) * 11 + index % 2 * 4)

func _person_at(pos: Vector2) -> Dictionary:
	var place := place_at(pos)
	var crew: Array = people.get(place, [])
	var local := pos / size * LAND.get_size()
	for i in range(mini(crew.size(), 12) - 1, -1, -1):
		if Rect2(_feet(place, i) - Vector2(10,26), Vector2(20,29)).has_point(local):
			return {"kind": crew[i].kind, "id": crew[i].id}
	return {}

func _get_drag_data(pos: Vector2) -> Variant:
	var data := _person_at(pos)
	if data.is_empty():
		return null
	if selection != data:
		picked.emit(data)
	return data

func _get_tooltip(pos: Vector2) -> String:
	var place := place_at(pos)
	if place in ["quarry", "lumber"]:
		var site := SITES.find_site(get_tree(), place)
		if site != null:
			return "%s  ·  배치 %d/%d명" % [NAMES[place], site.get_filled_slots(), site.get_slot_capacity()]
	return str(NAMES.get(place, ""))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hovered = place_at(event.position)
		queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var person := _person_at(event.position)
		if selection.is_empty() and not person.is_empty():
			picked.emit(person)
			return
		var place := place_at(event.position)
		if place != "":
			destination.emit(place, selection)

func _can_drop_data(pos: Vector2, data: Variant) -> bool:
	hovered = place_at(pos)
	queue_redraw()
	return data is Dictionary and _compatible(hovered, data)

func _drop_data(pos: Vector2, data: Variant) -> void:
	destination.emit(place_at(pos), data)

func _compatible(place: String, data: Dictionary) -> bool:
	if data.get("kind") == "worker":
		if night:
			return false
		var worker: WorkerData = get_node("/root/WorkerRoster").get_worker(str(data.id))
		if worker == null:
			return false
		if place == "square":
			return worker.is_assigned()
		if place in ["quarry", "lumber"]:
			var site := SITES.find_site(get_tree(), place)
			return site != null and site != worker.get_workplace() and site.has_available_slot()
		return false
	return data.get("kind") in ["squad", "merc"] and place in ["square", "west_gate"]

func _draw() -> void:
	var stretch := size / LAND.get_size()
	draw_texture_rect(LAND, Rect2(Vector2.ZERO, size), false, Color("#8191ad") if night else Color.WHITE)
	for place in CENTERS:
		var crew: Array = people.get(place, [])
		for i in mini(crew.size(), 12):
			_person(place, i, crew[i].look, stretch, false)
		if hovered == place and _compatible(place, selection):
			var look := "guard"
			if selection.get("kind") == "worker":
				look = "miner" if place == "quarry" else "lumberjack"
			_person(place, mini(crew.size(), 12), look, stretch, true)
		var pos := Vector2(CENTERS[place], 292) * stretch
		var font := ThemeDB.fallback_font
		var label := str(NAMES[place])
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		pos.x -= width * 0.5
		draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color("#20271d"))
		draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#ffe3a1") if hovered == place else Color("#f0e7cb"))

func _person(place: String, index: int, look: String, stretch: Vector2, ghost: bool) -> void:
	var sheet := GUARD if look == "guard" else (MINER if look == "miner" else LOGGER)
	var cell := sheet.get_height() / 8
	var working := not night and place in ["quarry", "lumber"]
	var col := 7 + (phase + index) % 6 if working else 0
	var at := _feet(place, index) * stretch
	var extent := Vector2.ONE * 49 * minf(stretch.x, stretch.y)
	draw_texture_rect_region(sheet, Rect2(at - extent * Vector2(0.5,0.82), extent), Rect2(col * cell, cell, cell, cell), Color(1,1,1,0.48) if ghost else Color.WHITE)
