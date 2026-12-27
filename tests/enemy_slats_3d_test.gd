extends SceneTree

## 전투 중 왼쪽 적 목록(2026-12-25): 이미 있는 줄은 다시 쓰고, 그 모습이 처음부터 새로 만든 줄과 똑같은지 본다.

var ui: Control
var spawner: Node
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	failures += int(not ok)
	print("PASS: " if ok else "FAIL: ", message)


## 목록 전체의 모습과 동작을 값으로 옮긴다.
func _look() -> Array:
	var out := []
	for b: Button in ui.slat_list.get_children():
		var box := b.get_theme_stylebox("normal") as StyleBoxFlat
		var row := [b.name, b.text, b.icon, b.texture_filter, b.mouse_filter, b.custom_minimum_size, b.get_combined_minimum_size(), box.bg_color, box.border_color, box.border_width_left, box.content_margin_right, b.get_child_count(),
			b.pressed.get_connections().map(func(c): return c.callable)]
		if b.get_child_count() > 0:
			var tab: Control = b.get_child(0)
			row.append_array([tab.get_child(0).text, tab.offset_left, tab.offset_right, tab.offset_top, tab.offset_bottom, tab.anchor_left, tab.anchor_top])
		out.append(row)
	return out


func _foe(look: String) -> Node:
	var foe := Node3D.new()
	var code := GDScript.new()
	code.source_code = "extends Node3D\nvar alive := true\nvar sprite_look := \"%s\"\n" % look
	code.reload()
	foe.set_script(code)
	root.add_child(foe)
	foe.set_meta("tier", MonsterSprite3D.LOOKS[look][0])
	foe.add_to_group("enemies_3d")
	return foe


## 지금 상태를 다시 쓰기로 그린 모습과, 비우고 처음부터 만든 모습이 같은가.
func _same_as_fresh() -> bool:
	ui._refresh_slats(true)
	var expected: int = ui.slat_list.get_child_count()
	var reused := _look()
	for child in ui.slat_list.get_children():
		ui.slat_list.remove_child(child)
		child.queue_free()
	ui._slat_key = ""
	ui._refresh_slats(true)
	var fresh := _look()
	if reused.size() != expected or reused != fresh:
		print("다시 씀 ", reused, "\n새로   ", fresh)
	return reused.size() == expected and reused == fresh


func _run() -> void:
	root.size = Vector2i(1600, 900)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 20:
		await process_frame
	ui = get_first_node_in_group("command_hud_3d")
	spawner = get_first_node_in_group("first_encounter_spawner_3d")
	time.advance(time.get_phase_duration() + 0.1)
	for i in 5:
		await process_frame
	# 여기부터는 한 프레임 안에서 끝낸다(가짜 적이 실제 게임에 닿지 않게).
	for e in get_nodes_in_group("enemies_3d"):
		e.remove_from_group("enemies_3d")
	seed(3)
	var looks := MonsterSprite3D.pool("common") + MonsterSprite3D.pool("elite") + MonsterSprite3D.pool("boss")
	var foes := []
	for i in 160:
		foes.append(_foe(looks[randi() % looks.size()]))
	ui._refresh_slats(true)
	_check(ui.slat_list.get_child_count() >= 5, "종류가 많아 목록이 넘쳐도 많은 순서로 다섯 줄까지 보인다")
	var first: Array = ui.slat_list.get_children()
	var key: String = ui._slat_key
	for i in 20:
		foes.pop_back().free()
	ui._refresh_slats(true)
	_check(ui._slat_key != key, "스무 마리가 죽으면 목록이 바뀐다")
	_check(ui.slat_list.get_children().filter(func(b): return b in first).size() >= 4, "그때 줄을 새로 만들지 않고 다시 쓴다")
	var waiting := _foe("goblin_warrior")   # 다음 습격을 기다리는 적
	waiting.remove_from_group("enemies_3d")
	var bad := 0
	var steps := 0
	while not foes.is_empty():
		# 한두 마리씩, 가끔은 한꺼번에 많이 죽고, 가끔은 새 무리가 온다. 성문 내구도와 다음 습격 줄도 나타났다 사라진다.
		for i in mini(foes.size(), [1, 2, 25][randi() % 3]):
			foes.pop_at(randi() % foes.size()).free()
		if steps in [6, 12]:
			for i in 40:
				foes.append(_foe(looks[randi() % looks.size()]))
		var gate: Node = get_first_node_in_group("gates_3d")
		gate.current_hp = maxi(1, int(gate.max_hp * [1.0, 0.63, 0.08][randi() % 3]))
		spawner._surge_wait = {1: [waiting]} if steps % 5 < 3 else {}
		spawner._surge_released = 1
		spawner._surge_clock = float(steps)
		bad += int(not _same_as_fresh())
		steps += 1
	_check(bad == 0, "다시 쓴 목록이 새로 만든 목록과 같다 (%d번 견줌, 다름 %d)" % [steps, bad])
	_check(ui.slat_list.get_children().all(func(b): return not str(b.name).begins_with("Slat_foe")), "적이 다 죽으면 적 줄도 사라진다")
	ui._slat_key = ""
	ui._refresh_slats(false)
	_check(ui.slat_list.get_children().all(func(b): return not b.has_meta("fight")), "낮 목록으로 돌아가면 전투 줄은 남지 않는다")
	print("RESULT failures=%d" % failures)
	quit(1 if failures else 0)
