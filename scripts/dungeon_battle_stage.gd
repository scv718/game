extends SubViewportContainer

const ENEMY_LOOKS := {
	"skeleton": "skeleton_warrior",
	"shield": "hollow_armor",
	"archer": "goblin_archer",
	"knight": "headless_knight",
	"warden": "ragged_flesh_golem",
	"wraith": "rift_stalker",
}

var _battle: DungeonPanelBattle
var _arena: Node3D
var _actors := {"party": [], "enemy": []}


func setup(battle: DungeonPanelBattle) -> void:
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
	_arena = Node3D.new()
	viewport.add_child(_arena)
	_build_room()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 18.5
	_arena.add_child(camera)
	camera.position = Vector3(0.0, 11.0, 16.0)
	camera.look_at(Vector3(0.0, 1.65, -0.55))
	camera.current = true
	var front := 0
	var rear := 0
	var front_count := battle.party.filter(func(unit): return unit.front).size()
	for unit in battle.party:
		var lane := front if unit.front else rear
		var count := front_count if unit.front else battle.party.size() - front_count
		var depth := (lane - (count - 1) * 0.5) * 1.65
		var origin := Vector3((-3.6 if unit.front else -6.1) - (lane % 2) * 0.6, 0.0, depth)
		_add_actor(unit, origin, MercSprite3D.look_for(str(unit.merc_id)))
		if unit.front:
			front += 1
		else:
			rear += 1
	for index in battle.enemies.size():
		var unit: Dictionary = battle.enemies[index]
		var origin := Vector3(3.7 + (index % 2) * 2.4, 0.0, -0.95 + (index / 2) * 2.0 + (index % 2) * 0.7)
		_add_actor(unit, origin, ENEMY_LOOKS.get(unit.get("kind", ""), "skeleton_warrior"))
	battle.acted.connect(_on_acted)
	_refresh_actors()


func _build_room() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#181926")
	_arena.add_child(environment)
	var stone := _material(Color("#343447"))
	var floor_colors := [_material(Color("#3b3943")), _material(Color("#42404a")), _material(Color("#3e3840"))]
	for x in range(-5, 6):
		for z in range(-3, 4):
			_block(Vector3(x * 1.9, -0.22, z * 1.65), Vector3(1.87, 0.42, 1.62), floor_colors[posmod(x * 17 + z * 7, 3)])
	_block(Vector3(0.0, 0.42, -4.8), Vector3(21.0, 1.3, 0.6), stone)
	for x in [-8.0, -4.5, 0.0, 4.5, 8.0]:
		_block(Vector3(x, 0.55, -4.3), Vector3(1.1, 1.3, 1.1), stone)
		_block(Vector3(x, 1.28, -4.3), Vector3(1.3, 0.22, 1.3), floor_colors[1])
	var bronze := _material(Color("#8a6548"))
	var ember := _material(Color("#d38b57"))
	for x in [-6.2, 6.2]:
		_block(Vector3(x, 0.3, -3.9), Vector3(0.32, 0.7, 0.32), bronze)
		_block(Vector3(x, 0.72, -3.9), Vector3(0.66, 0.21, 0.66), ember)


func _block(at: Vector3, dimensions: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var block := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	block.mesh = mesh
	block.material_override = material
	_arena.add_child(block)
	block.position = at
	return block


static func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material


func _add_actor(unit: Dictionary, origin: Vector3, look: String) -> void:
	var enemy: bool = unit.side == "enemy"
	var body := _block(origin, Vector3(0.7, 1.05, 0.5), _material(Color("#bd786c") if enemy else Color("#8db8bf")))
	var actor := Node3D.new()
	_arena.add_child(actor)
	actor.position = origin
	body.reparent(actor)
	body.position.y = 0.55
	var facing := Vector3.LEFT if enemy else Vector3.RIGHT
	var sprite := MonsterSprite3D.attach(actor, body, look) if enemy else MercSprite3D.attach(actor, body, look)
	if sprite != null:
		sprite.pixel_size *= 0.32
		sprite.play(StringName("idle_" + MercSprite3D.dir_name(facing, 0.0)))
	var marker := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.56
	ring.outer_radius = 0.63
	marker.mesh = ring
	marker.material_override = _material(Color("#ffd180"))
	actor.add_child(marker)
	marker.position.y = 0.1
	marker.hide()
	_actors[unit.side].append({"actor": actor, "sprite": sprite, "marker": marker, "origin": origin, "facing": facing, "motion": null})


func _process(_delta: float) -> void:
	if _battle != null and is_visible_in_tree():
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


func _on_acted(attacker: Dictionary, target: Dictionary, healing: bool) -> void:
	if not is_visible_in_tree():
		return
	var source: Dictionary = _actors[attacker.side][attacker.slot]
	var destination: Dictionary = _actors[target.side][target.slot]
	var direction: Vector3 = (destination.origin - source.origin).normalized()
	source.facing = direction
	var sprite: AnimatedSprite3D = source.sprite
	if sprite != null:
		if attacker.side == "enemy":
			MonsterSprite3D.play_attack(sprite, direction, 0.36)
		else:
			sprite.stop()
			MercSprite3D.play_attack(sprite, direction)
	if attacker.get("ranged", false) or healing:
		var color := Color("#9ce4bb") if healing else Color("#fdd191")
		var shot := _block(source.origin + Vector3.UP, Vector3(0.25, 0.13, 0.13), _material(color))
		var travel := create_tween()
		travel.tween_property(shot, "position", destination.origin + Vector3.UP, 0.24)
		travel.tween_callback(shot.queue_free)
	else:
		if source.motion != null:
			source.motion.kill()
		var motion := create_tween()
		var strike: Vector3 = destination.origin - direction * 1.0
		motion.tween_property(source.actor, "position", strike, 0.14).set_trans(Tween.TRANS_QUAD)
		motion.tween_property(source.actor, "position", source.origin, 0.22).set_trans(Tween.TRANS_QUAD)
		source.motion = motion
