extends Node3D

## 낮의 배치 화면에서 정예와 부대가 밤에 설 자리를 미리 보여 준다. 보기만 하는 모습이라 싸우지도 부딪히지도 않는다.
## 실제 병력은 출전할 때 SquadRoster3D가 같은 자리 계산(claim_spot, formation, elite_spot)으로 세운다.

const COLORS: Array = preload("res://scripts/command_hud_3d.gd").SQUAD_COLORS
const ELITE_DISC := Color("e8b45a")
## 네 진지를 한 화면에 담으면 사람이 작아져서, 미리보기만 크게 넓게 세운다.
const BIG := 1.8
const SPREAD := 1.7

var _key := ""
var marks: Array = []   # 부대 번호 깃발 자리 [번호, 색, 월드 위치]
var _models: Array[MercModel3D] = []


## 배치가 바뀌었을 때만 다시 세운다.
func sync(on: bool) -> void:
	visible = on
	set_process(on)
	if not on:
		return
	var tree := get_tree()
	var sr := tree.get_first_node_in_group("squad_roster_3d")
	if sr == null:
		return
	var elites: Array = sr.elite_list().filter(func(m): return m.alive)
	var key := str([NavigationServer3D.map_get_iteration_id(get_world_3d().navigation_map) > 0, elites.map(func(m): return [m.id, DefensePosts3D.post_of_merc(m), MercSwords3D.borrowed(m)]),
		sr.squads.map(func(q): return [q.id, q.soldiers, q.elite_id, DefensePosts3D.post_of_squad(q), MercSwords3D.borrowed_by_id(q.elite_id)])])
	if key == _key:
		return
	_key = key
	_models.clear()
	marks.clear()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for m in elites:
		var home := DefensePosts3D.rally(tree, m.defense_zone, str(m.get_meta("post", "")))
		_stand(MercSprite3D.look_for(m.id), home + (DefensePosts3D.merc_spot(tree, m) - home) * SPREAD, int(m.defense_zone), ELITE_DISC, MercSwords3D.borrowed(m))
	for i in sr.squads.size():
		var q: Dictionary = sr.squads[i]
		var post := DefensePosts3D.post_of_squad(q)
		var zone := DefensePosts3D.zone_of(post)
		var looks := []
		var ranks := []
		var leader: MercenaryData = MercenaryRoster.get_mercenary(q.elite_id) if q.elite_id != "" else null
		if leader != null and leader.alive:
			looks.append(MercSprite3D.look_for(q.elite_id))
			ranks.append(1)
		for n in int(q.soldiers):
			var archer := SquadRoster3D.is_archer_slot(n)
			looks.append(SquadRoster3D.soldier_look(archer))
			ranks.append(2 if archer else 0)
		var center: Vector2 = sr._block_center(sr.claim_spot(q.id, "squad " + post))
		var slots := SquadRoster3D.formation(ranks)
		var home := DefensePosts3D.rally(tree, zone, post)
		var color: Color = COLORS[i % COLORS.size()]
		if not looks.is_empty():
			marks.append([i + 1, color, DefensePosts3D.spot(tree, home, zone, center * SPREAD)])
		for n in looks.size():
			_stand(looks[n], DefensePosts3D.spot(tree, home, zone, (center + slots[n]) * SPREAD), zone, color, MercSwords3D.borrowed(leader) if ranks[n] == 1 else "")


func _stand(look: String, at: Vector3, zone: int, color: Color, sword := "") -> void:
	var facing: Vector3 = DefensePosts3D.FACING.get(zone, Vector3.LEFT)
	var visual := Node3D.new()
	add_child(visual)
	visual.global_position = at
	visual.scale = Vector3.ONE * BIG
	var disc := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.top_radius = 1.25
	shape.bottom_radius = 1.25
	shape.height = 0.02
	disc.mesh = shape
	disc.position.y = 0.08
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_color = Color(color, 0.6)
	disc.material_override = paint
	visual.add_child(disc)
	var soldier := MilitiaDisplay3D.attach(visual, null, look)
	if soldier != null:
		soldier.station(facing, WorldCoords3D.ACTOR_SCALE)
		return
	var body := Node3D.new()
	visual.add_child(body)
	body.rotation.y = atan2(-facing.x, -facing.z)
	var model := MercModel3D.attach(body, null, look, sword)
	if model != null:
		_models.append(model)
	else:
		MercSprite3D.update(MercSprite3D.attach(body, null, look), facing, 0.0)


func _process(delta: float) -> void:
	for model in _models:
		model.update(0.0, delta)
