extends SubViewportContainer

## 던전 전투창(창 안 3D 무대). 방은 DungeonRoom3D(방 메시·카메라·조명·자리)가 맡고,
## 여기서는 용병(MercModel3D)·몬스터(MonsterModel3D)를 세우고 전투 신호에 맞춰 연출만 한다.
## 3D 모델이 없는 외형은 예전 도트 스프라이트로 세운다.

const Room := preload("res://scripts/dungeon_room_3d.gd")
const ENEMY_LOOKS := {
	"skeleton": "skeleton_warrior",
	"shield": "hollow_armor",
	"archer": "goblin_archer",
	"knight": "headless_knight",
	"warden": "ragged_flesh_golem",
	"wraith": "rift_stalker",
}
## 캐릭터는 마을 크기 그대로, 방이 Room.UNIT배 크다(방 단위 거리는 U를 곱한다).
const U := Room.UNIT
## 큰 몬스터(기사·수호자)가 창 높이를 넘지 않게 하는 키 상한(월드).
const MAX_ENEMY_HEIGHT := 3.4 * U

var _battle: DungeonPanelBattle
var _arena: Node3D
var _actors := {"party": [], "enemy": []}


func setup(battle: DungeonPanelBattle, dungeon_id := "ne_ruins", place := "", boss := false) -> void:
	_battle = battle
	custom_minimum_size.y = 300.0
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	viewport.gui_disable_input = true
	add_child(viewport)
	_arena = Room.new()
	_arena.name = "DungeonRoom"
	_arena.kind = dungeon_id
	_arena.variant = "boss" if boss else Room.PLACES.get(place, "")
	viewport.add_child(_arena)
	var front := 0
	var rear := 0
	var front_count := battle.party.filter(func(unit): return unit.front).size()
	for unit in battle.party:
		var lane := front if unit.front else rear
		var count := front_count if unit.front else battle.party.size() - front_count
		_add_actor(unit, Room.party_spot(unit.front, lane, count), MercSprite3D.look_for(str(unit.merc_id)))
		if unit.front:
			front += 1
		else:
			rear += 1
	for index in battle.enemies.size():
		var unit: Dictionary = battle.enemies[index]
		_add_actor(unit, Room.enemy_spot(index), ENEMY_LOOKS.get(unit.get("kind", ""), "skeleton_warrior"))
	battle.acted.connect(_on_acted)
	_refresh_actors()


func _add_actor(unit: Dictionary, origin: Vector3, look: String) -> void:
	var enemy: bool = unit.side == "enemy"
	var facing := Vector3.LEFT if enemy else Vector3.RIGHT
	var actor := Node3D.new()   # 돌진(앞으로 나갔다 오기)
	_arena.add_child(actor)
	actor.position = origin
	var visual := Node3D.new()   # 정면 -Z.
	visual.rotation.y = atan2(-facing.x, -facing.z)
	actor.add_child(visual)
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.7, 1.05, 0.5)
	body.mesh = box
	body.material_override = Room._material(Color("#bd786c") if enemy else Color("#8db8bf"))
	visual.add_child(body)
	body.position.y = 0.55 * U
	body.scale = Vector3.ONE * U
	var model: Node3D = MonsterModel3D.attach(visual, body, look) if enemy else MercModel3D.attach(visual, body, look)
	var sprite: AnimatedSprite3D = null
	if model is MonsterModel3D:
		visual.scale = Vector3.ONE * minf(1.0, MAX_ENEMY_HEIGHT / maxf(0.01, model.display_height))
	elif model == null:
		body.position.y = 0.0
		sprite = MonsterSprite3D.attach(visual, body, look) if enemy else MercSprite3D.attach(visual, body, look)
		if sprite != null:
			sprite.play(StringName("idle_" + MercSprite3D.dir_name(facing, 0.0)))
	var marker := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.56
	ring.outer_radius = 0.63
	marker.mesh = ring
	marker.material_override = Room._material(Color("#ffd180"))
	marker.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	actor.add_child(marker)
	marker.position.y = 0.1 * U
	marker.scale = Vector3.ONE * U
	marker.hide()
	_actors[unit.side].append({"actor": actor, "model": model, "sprite": sprite,
		"marker": marker, "origin": origin, "facing": facing, "motion": null})
	actor.visible = bool(unit.alive)


func _process(delta: float) -> void:
	if _battle == null or not is_visible_in_tree():
		return
	for side in _actors:
		for view in _actors[side]:
			if view.model is MercModel3D:
				view.model.update(0.0, delta)
			elif view.model is MonsterModel3D:
				view.model.queue_motion(delta, 0.0, 0.0)
	_refresh_actors()


func _refresh_actors() -> void:
	for units in [_battle.party, _battle.enemies]:
		for unit in units:
			var view: Dictionary = _actors[unit.side][unit.slot]
			view.actor.visible = bool(unit.alive)
			view.marker.visible = unit.side == "enemy" and unit.slot == _battle.focus_target
			var sprite: AnimatedSprite3D = view.sprite
			if sprite != null and not sprite.is_playing():
				sprite.play(StringName("idle_" + MercSprite3D.dir_name(view.facing, 0.0)))


func _swing(view: Dictionary, attacker: Dictionary, direction: Vector3) -> void:
	if view.model is MercModel3D:
		view.model.play_attack(minf(0.6, float(attacker.get("interval", 1.0))))
	elif view.model is MonsterModel3D:
		view.model.play_attack(minf(0.6, float(attacker.get("interval", 1.0))), false)
	elif view.sprite != null:
		if attacker.side == "enemy":
			MonsterSprite3D.play_attack(view.sprite, direction, 0.36)
		else:
			view.sprite.stop()
			MercSprite3D.play_attack(view.sprite, direction)


func _lunge(view: Dictionary, toward: Vector3) -> void:
	if view.motion != null:
		view.motion.kill()
	var motion := create_tween()
	motion.tween_property(view.actor, "position", toward, 0.14).set_trans(Tween.TRANS_QUAD)
	motion.tween_property(view.actor, "position", view.origin, 0.22).set_trans(Tween.TRANS_QUAD)
	view.motion = motion


func _shot(from: Vector3, to: Vector3, color: Color) -> void:
	var shot := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.25, 0.13, 0.13) * U
	shot.mesh = box
	shot.material_override = Room._material(color)
	shot.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arena.add_child(shot)
	shot.position = from + Vector3.UP * U
	var travel := create_tween()
	travel.tween_property(shot, "position", to + Vector3.UP * U, 0.24)
	travel.tween_callback(shot.queue_free)


func _on_acted(attacker: Dictionary, target: Dictionary, healing: bool) -> void:
	if not is_visible_in_tree():
		return
	var source: Dictionary = _actors[attacker.side][attacker.slot]
	var destination: Dictionary = _actors[target.side][target.slot]
	var direction: Vector3 = (destination.origin - source.origin).normalized()
	_swing(source, attacker, direction)
	if attacker.get("ranged", false) or healing:
		_shot(source.origin, destination.origin, Color("#9ce4bb") if healing else Color("#fdd191"))
	else:
		_lunge(source, destination.origin - direction * 1.0 * U)
