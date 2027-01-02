extends Control

## 전투 시작 때의 순번과 외형을 기억한다. 사망한 노드를 붙잡아 두지는 않는다.
const P := preload("res://ui/field_hud/ink.gd")
const Hit := preload("res://ui/field_hud/hud_button.gd")
const Badges := preload("res://ui/field_hud/badges.gd")
var hud
var heroes: Array[Hit] = []
var parties: Array[Hit] = []
var _fighting := false
var _order: Array[Dictionary] = []
var _party_order: Array[Dictionary] = []
var _drag: Hit
var _ghost: Hit
var _small := false
var _left_top := 0.0
var _right_top := 0.0
var _left_pitch := 93.0
var _right_pitch := 90.0
var _left_rows := 1
var _right_rows := 1


func _init(owner_hud) -> void:
	hud = owner_hud
	name = "Formation"
	mouse_filter = MOUSE_FILTER_IGNORE


func _hero(merc: MercenaryData) -> Dictionary:
	var actor = hud.roster.get_actor(merc.id)
	var hp: int = actor.current_hp if is_instance_valid(actor) else (merc.max_hp if merc.alive else 0)
	return {"id": merc.id, "name": merc.display_name, "look": hud._look_of(merc.id),
		"hp": hp, "max": merc.max_hp, "ratio": float(hp) / maxf(1, merc.max_hp),
		"dead": hp <= 0 or not merc.alive, "ready": is_instance_valid(actor) and actor.alive,
		"class": merc.get_class_name_ko(), "level": merc.level}


func _party(sr: Node, q: Dictionary, number: int, battle: bool) -> Dictionary:
	var men: Array = hud._squad_men(sr, q, battle)
	var count: int = men[0] + men[1]
	var alive: bool = sr.get_actors(q.id).any(func(a): return a.alive) if battle else count > 0 or q.elite_id != ""
	return {"id": q.id, "number": number, "name": Badges.ANIMALS[(number - 1) % 10] + " 부대",
		"leader": sr.leader_name(q), "post": DefensePosts3D.name_of(DefensePosts3D.post_of_squad(q)),
		"pikes": men[0], "bows": men[1], "dead": not alive, "capacity": sr.squad_size()}


func refresh(battle: bool) -> void:
	if not is_instance_valid(hud.roster):
		return
	var sr: Node = hud._squads()
	if not battle or not _fighting:
		_order.clear()
		_party_order.clear()
	_fighting = battle
	var pool: Array = sr.elite_list() if sr else hud.roster.get_mercenaries()
	var ids := {}
	for i in _order.size():
		var item := _order[i]
		ids[item.id] = true
		var merc: MercenaryData = hud.roster.get_mercenary(item.id)
		if merc == null or not merc.alive:
			item.ratio = 0.0
			item.hp = 0
			item.dead = true
		else:
			_order[i] = _hero(merc)
	for merc in pool:
		if ids.has(merc.id) or _order.size() >= 12:
			continue
		var card := _hero(merc)
		if not battle or card.ready or _order.size() < pool.size():
			_order.append(card)
	if sr:
		var present := {}
		for i in _party_order.size():
			var item := _party_order[i]
			present[item.id] = true
			var q: Dictionary = sr.get_squad(item.id)
			if q.is_empty():
				item.dead = true
				item.pikes = 0
				item.bows = 0
			else:
				_party_order[i] = _party(sr, q, item.number, battle)
		for i in sr.squads.size():
			var q: Dictionary = sr.squads[i]
			if present.has(q.id) or (q.soldiers == 0 and q.elite_id == "" and not battle):
				continue
			_party_order.append(_party(sr, q, i + 1, battle))
	bind_roster(_order, _party_order, battle)


func bind_roster(mercs: Array, groups: Array, battle: bool) -> void:
	_resize(heroes, mercs.size(), true)
	_resize(parties, groups.size(), false)
	for i in mercs.size():
		var b := heroes[i]
		var d: Dictionary = mercs[i]
		d.number = i + 1
		b.data = d
		b.disabled = d.dead or (battle and not d.ready)
		b.material = Badges.grayscale() if b.disabled else null
		b.mouse_default_cursor_shape = CURSOR_ARROW if b.disabled else CURSOR_POINTING_HAND
		var status := "전사" if d.dead else ("대기" if b.disabled else "체력 %d / %d" % [d.hp, d.max])
		b.describe(d.name, "%s\n%s  레벨 %d  ·  %s" % [d.name, d["class"], d.level, status])
		b.queue_redraw()
	for i in groups.size():
		var b := parties[i]
		var d: Dictionary = groups[i]
		b.data = d
		b.disabled = d.dead
		b.mouse_default_cursor_shape = CURSOR_ARROW if b.disabled else CURSOR_POINTING_HAND
		var leader := "부대장 없음" if d.leader.is_empty() else "부대장 " + String(d.leader)
		b.describe(d.name, "%d. %s  ·  %s\n%s  ·  %s" % [d.number, d.name, d.post,
				"전멸" if d.dead else Badges.caption(d), leader])
		b.queue_redraw()


func _resize(line: Array[Hit], count: int, hero: bool) -> void:
	while line.size() < count:
		var i := line.size()
		var at := ("Hero" if hero else "Squad") + str(i + 1)
		var span := Vector2(81, 81) if hero else Vector2(63, 78)
		var b := Hit.new(self, at, Vector2.ZERO, span, Badges.portrait if hero else Badges.shield, _pick.bind(i, hero))
		P.cast_shadow(b, "merc_frame" if hero else Badges.crest(i + 1, false))
		b.set_drag_forwarding(_lift.bind(b, hero), Callable(), Callable())
		line.append(b)
	while line.size() > count:
		var b: Hit = line.pop_back()
		b.hide()
		b.queue_free()


func select(actors: Array, battle: bool) -> void:
	var squad_ids: Array = hud._selected_squad_ids(actors) if battle else [hud.selected_squad]
	var chosen := []
	for a in actors:
		if not a.has_meta("squad_id") and a.get("merc_data") != null:
			chosen.append(a.merc_data.id)
	if not battle:
		chosen.append(hud.selected_id)
	for b in heroes:
		b.set_on(not b.disabled and chosen.has(b.data.id))
	for b in parties:
		b.set_on(not b.disabled and squad_ids.has(b.data.id))


## 공통 원화 비율 안에서 열을 나눈다. 12명은 6명씩, 작은 화면의 방패는 균등하게 나눈다.
func layout(span: Vector2, battle: bool, left_edge: float) -> void:
	var middle := span.y * 585.0 / 1080.0
	# 540p 낮에도 초상 크기를 유지해 한 열에 세 명을 놓는다.
	var compact_day := not battle and left_edge >= 360 and span.y < 660
	var top := left_edge + (14 if compact_day else 16)
	_left_pitch = 87.0 if compact_day else (89.0 if span.y < 660 else 93.0)
	var fit := maxi(1, floori((span.y - top - 5 - 81) / _left_pitch) + 1)
	_left_rows = clampi(heroes.size(), 1, mini(fit, 6))
	var bottom := span.y - 5 - 81 - (_left_rows - 1) * _left_pitch
	_left_top = clampf(middle - _left_rows * _left_pitch * 0.5, top, bottom)
	var dense := span.x < 1180.0 and heroes.size() > _left_rows * 2
	var start := 12 if dense else 16
	var step := 90 if dense else 92
	for i in heroes.size():
		var b := heroes[i]
		b.position = Vector2(start + step * (i / _left_rows) + int(b.active) * 8, _left_top + (i % _left_rows) * _left_pitch).round()
	_small = parties.size() >= 8
	_right_pitch = 75.0 if _small else 90.0
	var height := 66 if _small else 78
	var width := 54 if _small else 63
	var upper := 236.0 if battle else 230.0   # 밤에는 성문 둘의 상태판 아래부터
	var edge := span.y - (85.0 if battle else 185.0)
	if _small and edge - upper < 366:
		_right_pitch = 70.0
	if battle and not _small and parties.size() > 1:   # 낮은 화면에서는 한 줄에 들어가는 만큼만 좁힌다
		var tight := floorf((edge - upper - height) / (parties.size() - 1))
		if tight >= height + 1:
			_right_pitch = minf(_right_pitch, tight)
	fit = maxi(1, floori((edge - upper - height) / _right_pitch) + 1)
	_right_rows = maxi(1, ceili(float(parties.size()) / maxf(1, ceilf(float(parties.size()) / fit))))
	bottom = edge - height - (_right_rows - 1) * _right_pitch
	_right_top = clampf(middle - _right_rows * _right_pitch * 0.5 + 3, upper, bottom)
	for i in parties.size():
		var b := parties[i]
		var x := span.x - 12 - width - (width + 19) * (i / _right_rows) - int(b.active) * 8
		b.position = Vector2(x, _right_top + (i % _right_rows) * _right_pitch).round()
		b.size = Vector2(width, height)
		var mask: TextureRect = b.get_node("Silhouette")
		var tex := P.art(Badges.crest(b.data.number, _small))
		if mask.texture != tex:
			mask.texture = tex
			mask.size = tex.get_size() * 0.5


func _pick(i: int, hero: bool) -> void:
	var b := heroes[i] if hero else parties[i]
	if b.disabled or hud._modal_open() or not b.is_visible_in_tree():
		return
	var id := String(b.data.id)
	if not _fighting:
		if hero:
			hud.selected_squad = ""
			hud.selected_building = null
			hud.selected_id = "" if hud.selected_id == id else id
			hud._refresh_context()
		else:
			hud._select_squad(id)
		hud._layout()
		return
	var cmd: Node = hud.unit_command
	if not is_instance_valid(cmd):
		return
	var list: Array = [hud.roster.get_actor(id)] if hero else hud._squads().get_actors(id)
	list = list.filter(func(u): return is_instance_valid(u) and u.alive)
	if list.is_empty():
		return
	hud._cancel_point()
	if b.shift:
		cmd.toggle(list[0])
	else:
		cmd.select(list)


func _lift(_at: Vector2, b: Hit, hero: bool) -> Variant:
	if _fighting or b.disabled or hud._modal_open():
		return null
	var data := {"elite": b.data.id} if hero else {"squad": b.data.id}
	var preview := Control.new()
	_ghost = Hit.new(preview, "Emblem", Vector2(14, -b.size.y * 0.5), b.size, Badges.portrait if hero else Badges.shield)
	_ghost.data = b.data.duplicate()
	_ghost.mouse_filter = MOUSE_FILTER_IGNORE
	preview.scale = get_global_transform().get_scale()
	b.set_drag_preview(preview)
	_drag = b
	b.modulate.a = 0.38
	get_parent().show_posts(data)
	return data


## 끄는 그림은 커서에 붙되 놓을 진지의 글자와 겹치지 않는 쪽에 그린다.
func move_preview(p: Vector2, span: Vector2, target: Rect2) -> void:
	if not is_instance_valid(_ghost) or not p.is_finite():
		return
	var art := _ghost.size
	var left := minf(p.x, target.position.x) if target.has_area() else p.x
	var right := maxf(p.x, target.end.x) if target.has_area() else p.x
	var x := right + 14.0
	if x + art.x + 3 > span.x:
		x = left - 14.0 - art.x
	var y := clampf(p.y - art.y * 0.5, 14.0, span.y - art.y - 4.0)
	_ghost.position = (Vector2(x, y) - p).round()


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and is_instance_valid(_drag):
		_drag.modulate.a = 1.0
		_drag = null
		_ghost = null
		get_parent().hide_posts()
