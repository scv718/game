extends SceneTree

## 대륙 지도에서 광장, 상인, 교역, 지도 순으로 실제 클릭과 Esc를 보낸다.
const Data := preload("res://scripts/world_roads_data.gd")
const Roads := preload("res://scripts/world_roads.gd")
const Stage := preload("res://scripts/trade_square_stage_3d.gd")
const Kit := preload("res://scripts/window_kit.gd")
const ROUTE := ["old_beacon", "river_store", "fork_inn", "wind_gate", "laden", "mirse", "capital"]

var overlay: Control
var map: Control
var roads: Node
var resources: Node

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	checks += 1
	failures += int(not ok)
	print(("PASS " if ok else "FAIL ") + message)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _click(at: Vector2) -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = at
	hover.global_position = at
	root.push_input(hover, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = at
		click.global_position = at
		click.pressed = down
		root.push_input(click, true)
	await _frames(3)


func _key(code := KEY_ESCAPE) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		root.push_input(key, true)
	await _frames(3)


func _start() -> void:
	root.size = Vector2i(1280, 720)
	root.get_node("GameTime").set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await _frames(40)


func _press(parent: Node, key: String) -> void:
	var button := parent.find_child(key, true, false) as Button
	_check(button != null and button.is_visible_in_tree(), key + " exists")
	if button != null:
		await _click(button.get_global_rect().get_center())


func _select(site: String) -> void:
	await _click(map.global_position + map.to_screen(Data.SITES[site][1]))


func _check_city(site: String) -> void:
	roads.from_snapshot({"linked": ROUTE})
	await _frames(2)
	map.select("")
	var offset: Vector2 = map._offset
	var zoom: float = map._zoom
	await _select(site)
	var square: Control = map._square
	_check(square != null and square.is_visible_in_tree() and square.site == site, "enter " + site)
	if square == null or square.site != site:
		return
	var stage: Control = square.stage
	stage._process(1.0)
	_check(square.get_global_rect().size.is_equal_approx(root.get_visible_rect().size), site + " fills map window")
	_check(stage.room != null and stage.camera != null and stage.world.own_world_3d, "live isolated view")
	_check(not square.counter.visible and stage.targets.has(Stage.KEEP), "merchant is available before opening counter")
	resources.spend("gold", resources.get_amount("gold"))
	await _click(stage.targets[Stage.KEEP].get_global_rect().get_center())
	stage._process(1.0)
	var send := square.rows.get_node_or_null("SendButton") as Button
	_check(square.counter.visible and send != null, "clicking merchant opens trade")
	if send == null:
		return
	var eye: Vector2 = stage.project(stage.actors[Stage.KEEP].global_position + Vector3.UP * 1.36)
	_check(eye.x > 10 and eye.x < square.counter.position.x - 20, "merchant stays visible")
	_check(send.disabled and send.text == roads.send_block(site, map._sell_to, map._stake), "funds block matches trade service")
	resources.add("gold", Data.STAKES[-1])
	await _frames(2)
	_check(not send.disabled, "changes in village gold enable the same button")
	await _press(square.rows, "Sell_home")
	await _press(square.rows, "Stake_100")
	var quote: Dictionary = roads.quote(site, Data.HOME, 100)
	var gold: int = resources.get_amount("gold")
	await _press(square.rows, "SendButton")
	var trip: Dictionary = roads.caravan
	_check(not quote.is_empty() and trip.get("from") == site and trip.get("to") == Data.HOME, "existing journey to our village")
	_check(trip.get("stake") == 100 and resources.get_amount("gold") == gold - 100, "charged once")
	for key in ["payout", "back", "risk"]:
		_check(trip.has(key) and trip.get(key) == quote.get(key), "unchanged " + key)
	_check(not square.rows.has_node("SendButton"), "no second dispatch while out")
	await _key()
	_check(square.visible and not square.counter.visible, "Esc returns to square")
	await _press(square, "ReturnToMap")
	_check(map.is_visible_in_tree() and not square.visible and map._caravan_note.visible, "back to map with caravan visible")
	_check(map._offset.is_equal_approx(offset) and is_equal_approx(map._zoom, zoom), "kept map view")
	_check(stage.room == null and stage.world.render_target_update_mode == SubViewport.UPDATE_DISABLED, "released square")
	await _press(map, "VisitSquare")
	stage._process(1.0)
	await _click(stage.targets[Stage.KEEP].get_global_rect().get_center())
	_check(square.counter.visible and not square.rows.has_node("SendButton"), "running caravan survives a second visit")
	roads.from_snapshot({"linked": [site]})
	await _frames(2)
	_check(not square.visible and stage.room == null and not map._info.has_node("VisitSquare"), "no orphaned square after route loss")


func _run() -> void:
	await _start()
	overlay = get_first_node_in_group("world_map_overlay")
	map = overlay._continent
	roads = Roads.service(self)
	resources = root.get_node("VillageResources")
	await _key(KEY_M)
	overlay.show_continent(true)
	await _frames(4)
	_check(overlay.is_open() and map.is_visible_in_tree(), "continent open")
	roads.from_snapshot({"linked": ["old_beacon", "river_store", "fork_inn", "wind_gate"]})
	await _select("laden")
	_check(map._info.has_node("LinkButton") and not map._info.has_node("VisitSquare") and map._square == null, "frontier offers only a road party")
	map.select("wind_gate")
	_check(not map._info.has_node("VisitSquare") and not map._info.has_node("SendButton"), "waypoint stays ordinary")
	for site in Stage.SQUARES:
		await _check_city(site)
	roads.from_snapshot({"linked": ROUTE})
	map.select("laden")
	var square: Control = map._square
	if square != null and square.visible:
		overlay.show_continent(false)
		_check(not square.visible and square.stage.room == null, "region tab releases square")
		overlay.show_continent(true)
		map.select("laden")
		await _key(KEY_M)
		_check(not overlay.is_open() and square.stage.room == null, "map hotkey releases square")
		overlay.open()
		overlay.show_continent(true)
		map.select("laden")
		await _frames(3)
		square.stage._process(1.0)
		await _click(square.stage.targets[Stage.KEEP].get_global_rect().get_center())
		var clock := root.get_node("GameTime")
		clock.advance(clock.get_phase_duration() + 0.1)
		await _frames(4)
		_check(square.counter.visible and square.theme == Kit.theme(Kit.ROOM, Kit.scale_for(square.size)), "open counter follows night palette")
		var send := square.rows.get_node_or_null("SendButton") as Button
		_check(send != null and send.disabled and send.text.contains("낮"), "night blocks departure")
		await _key()
		await _key()
		_check(overlay.is_open() and not square.visible, "second Esc returns to continent")
		await _key()
		_check(not overlay.is_open(), "third Esc returns to village")
	print("TRADE_SQUARE_ASSERTIONS=%d/%d" % [checks - failures, checks])
	quit(int(failures > 0))
