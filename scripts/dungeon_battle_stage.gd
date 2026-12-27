extends SubViewportContainer

## 던전 전투창(창 안 3D 무대). 방은 DungeonRoom3D(방 메시·카메라·조명·자리)가 맡고,
## 여기서는 용병(MercModel3D)·몬스터(MonsterModel3D)를 세우고 전투 신호에 맞춰 연출만 한다.
## 3D 모델이 없는 외형은 예전 도트 스프라이트로 세운다.
## shortcut: 피격은 깜빡임+밀림, 사망은 쓰러지며 가라앉기(CRUMBLES는 조각나 무너짐). 정식 피격/사망 모션이 생기면 _hurt/_fall만 바꾼다.
## 특수 행동 예고: 몸을 젖히고 이름이 뜨며, 노리는 용병 발밑에 붉은 원이 차오른다. 다 차면 터진다.

const Claw := preload("res://scripts/sluice_claw_3d.gd")
const Room := preload("res://scripts/dungeon_room_3d.gd")
const FX := preload("res://scripts/dungeon_battle_fx.gd")
const Labels := preload("res://scripts/dungeon_battle_labels.gd")
const Ward := preload("res://scripts/dungeon_ward_omen_seal.gd")
const WardFX := preload("res://scripts/vfx/ward_omen_seal.gd")
const RuneVfx := preload("res://scripts/rune_vfx_3d.gd")
const ReactVfx := preload("res://scripts/rune_react_vfx_3d.gd")
## 적이 서는 자리(방 단위). 순서는 적 번호. 보스방은 큰 우두머리 양옆을 비운다. 더 있으면 방의 기본 자리를 쓴다.
const SPOTS := [Vector3(2.9, 0, -1.1), Vector3(6.9, 0, -0.5), Vector3(4.9, 0, 1.5), Vector3(8.0, 0, 1.8)]
const BOSS_SPOTS := [Vector3(4.6, 0, -0.8), Vector3(1.4, 0, 1.6), Vector3(7.9, 0, 0.9)]
const ENEMY_LOOKS := {
	"skeleton": "statue_sentinel",
	"shield": "sun_shieldbearer",
	"archer": "light_eye",
	"knight": "lion_executioner",
	"warden": "sun_colossus",
	"wraith": "masked_priest",
}
const CRYPT_WARDEN := "bell_high_priest"
## 죽을 때 돌조각으로 무너지는 외형.
const CRUMBLES := ["statue_sentinel"]
const STONE := Color("#e2d3b0")
const OMEN := Color("#ff4a30")
## 묘실 석상은 횃불과 같은 청록빛이 샌다.
const CRYPT_GLOW := Color("#2fd6b8")
## 캐릭터는 마을 크기 그대로, 방이 Room.UNIT배 크다(방 단위 거리는 U를 곱한다).
const U := Room.UNIT
## 큰 몬스터(기사·수호자)가 창 높이를 넘지 않게 하는 키 상한(월드).
const MAX_ENEMY_HEIGHT := 3.4 * U
## 적은 완전한 옆모습 대신 화면 쪽으로 비스듬히 선다(가면·눈·가슴 문양이 보이게).
const ENEMY_TURN := deg_to_rad(48.0)

var _battle: DungeonPanelBattle
var _arena: Node3D
var _labels: Labels
var _clock := 0.0
var _actors := {"party": [], "enemy": []}


## 전투창을 열 때 읽을 모델 파일들. 출발하면 미리 읽어 두어 여는 순간 화면이 멈추지 않게 한다.
## 빠진 파일이 있어도 attach가 그때 읽으므로 동작은 같다.
static func model_paths(party_looks: Array) -> Array:
	var paths: Array = []
	for look in party_looks:
		if not MercModel3D.has_look(look):
			continue
		var rig: Dictionary = MercModel3D._load_rigs()[look]
		paths.append(MercModel3D.DIR + str(rig.get("motion_skin", str(look) + ".glb")))
		for key in ["weapon", "weapon2", "offhand", "sheath", "stowed_mesh", "shield_grip", "hinge_mesh"]:
			paths.append(MercModel3D.DIR + "weapons/%s.glb" % rig.get(key, ""))
		for folder in ["motions/", "motions/carry/"]:
			paths.append(MercModel3D.DIR + folder + "%s.res" % rig.get("motion_set", ""))
	for look in ENEMY_LOOKS.values() + [CRYPT_WARDEN]:
		var folder: String = MonsterModel3D.DIR + look + "/"
		paths.append(folder + look + ".glb")
		for prop in MonsterModel3D.RIGS.LOOKS[look][3].values():
			paths.append(folder + str(prop) + ".glb")
	var out: Array = []
	for path in paths:
		if not path in out and ResourceLoader.exists(path):
			out.append(path)
	return out


func setup(battle: DungeonPanelBattle, dungeon_id := "ne_ruins", place := "", boss := false, depth := 0) -> void:
	_battle = battle
	custom_minimum_size.y = 260.0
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
	_arena.depth = depth
	_arena.variant = "boss" if boss else Room.PLACES.get(place, "")
	viewport.add_child(_arena)
	_labels = Labels.new()
	add_child(_labels)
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
		var look: String = ENEMY_LOOKS.get(unit.get("kind", ""), "statue_sentinel")
		if dungeon_id == "ne_crypt" and unit.get("kind", "") == "warden":
			look = CRYPT_WARDEN
		if unit.get("kind") == Claw.KIND:
			look = Claw.KIND
		var spots := BOSS_SPOTS if boss else SPOTS
		_add_actor(unit, spots[index] * U if index < spots.size() else Room.enemy_spot(index), look)
		var model: Node3D = _actors.enemy[-1].model
		if dungeon_id == "ne_crypt" and model is MonsterModel3D:
			model.set_glow(CRYPT_GLOW)
	battle.acted.connect(_on_acted)
	battle.skill_cast.connect(_on_skill_cast)
	battle.guarded.connect(_on_guarded)
	battle.missed.connect(_on_missed)
	battle.rune_fired.connect(_on_rune_fired)
	if battle.party.any(Ward.equipped):
		var seal := WardFX.new()
		_arena.add_child(seal)
		seal.setup(battle, _actors.party)
	_refresh_actors()


func _add_actor(unit: Dictionary, origin: Vector3, look: String) -> void:
	var enemy: bool = unit.side == "enemy"
	var facing := Vector3.LEFT if enemy else Vector3.RIGHT
	var actor := Node3D.new()   # 돌진(앞으로 나갔다 오기)
	_arena.add_child(actor)
	actor.position = origin
	actor.set_meta("look", look)
	var tilt := Node3D.new()   # 쓰러짐
	actor.add_child(tilt)
	var visual := Node3D.new()   # 바라보는 방향 + 밀림. 정면 -Z.
	visual.rotation.y = atan2(-facing.x, -facing.z) + (ENEMY_TURN if enemy else 0.0)
	tilt.add_child(visual)
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.7, 1.05, 0.5)
	body.mesh = box
	body.material_override = Room._material(Color("#bd786c") if enemy else Color("#8db8bf"))
	visual.add_child(body)
	body.position.y = 0.55 * U
	body.scale = Vector3.ONE * U
	var model: Node3D
	if enemy and look == Claw.KIND:
		model = Claw.new()
		visual.add_child(model)
		model.setup(unit, _battle.elapsed, 0.74 * U)
		actor.set_meta(&"ground_anchor", model)
		body.hide()
	elif enemy:
		model = MonsterModel3D.attach(visual, body, look)
	else:
		model = MercModel3D.attach(visual, body, look, MercSwords3D.borrowed_by_id(str(unit.get("merc_id", ""))))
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
	_actors[unit.side].append({"actor": actor, "tilt": tilt, "visual": visual, "model": model, "sprite": sprite,
		"marker": marker, "origin": origin, "facing": facing, "motion": null, "hurt": null, "omen": {}, "look": look, "status": {}, "burn_until": 0.0, "stun": {},
		"height": _height_of(model, visual), "dead": not unit.alive})
	actor.visible = bool(unit.alive)


static func _height_of(model: Node3D, visual: Node3D) -> float:
	return model.display_height * visual.scale.y if model is MonsterModel3D or model is Claw else MercModel3D.HEIGHT


var _ground := {}   # 시전자 칸 → 땅에 남은 반응 그림


func _process(delta: float) -> void:
	if _battle == null or not is_visible_in_tree():
		return
	_clock += delta
	for side in _actors:
		for view in _actors[side]:
			if view.model is Claw and view.dead:
				view.model.advance_death(delta)
			var pace := 0.45 if view.status.has("slow") else 1.0   # 느려지면 몸짓도 처진다
			if view.get("frozen", false):
				pace = 0.0
			if view.model is MercModel3D:
				view.model.update(0.0, delta * pace)
			elif view.model is MonsterModel3D:
				view.model.queue_motion(delta * pace, 0.0, 0.0)
	_refresh_actors()


func _refresh_actors() -> void:
	for units in [_battle.party, _battle.enemies]:
		for unit in units:
			var view: Dictionary = _actors[unit.side][unit.slot]
			if view.model is Claw and unit.alive:
				var toward := Vector3.ZERO
				var count := 0
				for member in _battle.party:
					if member.alive and member.front:
						toward += _actors.party[member.slot].origin - view.origin
						count += 1
				view.model.sync(unit, _battle.elapsed, toward * 0.72 / maxi(1, count))
			if not unit.alive and not view.dead:
				_fall(view, unit.side == "enemy")
			if unit.side == "enemy":
				_show_omen(view, unit)
			_show_status(view, unit)
			view.marker.visible = unit.alive and unit.side == "enemy" and unit.slot == _battle.focus_target
			var sprite: AnimatedSprite3D = view.sprite
			if sprite != null and not sprite.is_playing():
				sprite.play(StringName("idle_" + MercSprite3D.dir_name(view.facing, 0.0)))


## 남아 있는 상태를 전투 값에서 읽어 그린다. 기절은 전투에 따로 남지 않아, 걸린 뒤 늘어난 공격 대기로 확인한다.
func _show_status(view: Dictionary, unit: Dictionary) -> void:
	var live: bool = unit.alive and not _battle.is_over()
	if not view.stun.is_empty() and not view.stun.on:
		view.stun = {"on": true, "until": view.stun.until} if float(unit.cd) > float(view.stun.cd) else {}
	var on := {
		"slow": live and float(unit.get("slow_left", 0.0)) > 0.0,
		"stun": live and not view.stun.is_empty() and _battle.elapsed < float(view.stun.until),
	}
	for id in on:
		if on[id] and not view.status.has(id):
			view.status[id] = FX.frost(view.actor) if id == "slow" else FX.stars(view.actor)
		elif not on[id] and view.status.has(id):
			view.status[id].queue_free()
			view.status.erase(id)
	view["frozen"] = live and unit.get("rune_state", {}).has("ice")
	if live and unit.has("rune_state"):
		RuneVfx.follow(view.actor, unit.rune_state, view.height)
	elif view.actor.has_node(^"RuneMarks"):
		view.actor.get_node(^"RuneMarks").state = {}
	if on.slow:
		FX.sink(view.status.slow, _clock)
	if on.stun:
		FX.spin(view.status.stun, view.height + 1.2, _clock)
	if live and float(unit.get("burn_left", 0.0)) > 0.0 and _clock >= float(view.burn_until):
		view.burn_until = _clock + FX.BURN_CYCLE
		if unit.get("rune_state", {}).has("blue"):
			Runes3D.Combat.Vfx.flames(view.actor, FX.BURN_CYCLE, true)
		else:
			FX.burn(view.actor)
	if unit.side == "party" and not view.dead:   # 적의 tilt는 예고 동작이 쓴다
		view.tilt.rotation.z = -0.13 if on.slow else (0.09 * sin(_clock * 3.4) if on.stun else 0.0)
		view.tilt.scale.y = 0.93 if on.slow else 1.0


func _fall(view: Dictionary, enemy: bool) -> void:
	view.dead = true
	_set_flash(view, false)
	if view.model is Claw:
		view.model.die()
		return
	if view.look in CRUMBLES:
		_crumble(view)
		return
	var fall := create_tween()
	fall.tween_property(view.tilt, "rotation:z", -1.35 if enemy else 1.35, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_interval(0.35)
	fall.tween_property(view.tilt, "position:y", -1.2 * U, 0.6)
	fall.tween_callback(view.actor.hide)


func _crumble(view: Dictionary) -> void:
	view.actor.hide()
	var material := Room._material(STONE)
	var pieces := create_tween().set_parallel()
	for i in 16:
		var piece := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(randf_range(0.18, 0.42), randf_range(0.14, 0.34), randf_range(0.18, 0.38)) * U
		piece.mesh = box
		piece.material_override = material
		_arena.add_child(piece)
		var height := (0.2 + 1.9 * i / 16.0) * U
		piece.position = view.origin + Vector3(randf_range(-0.3, 0.3) * U, height, randf_range(-0.25, 0.25) * U)
		piece.rotation = Vector3(randf(), randf(), randf()) * TAU
		var land: Vector3 = view.origin + Vector3(randf_range(-0.9, 0.9), 0.1, randf_range(-0.7, 0.7)) * U
		var time := 0.25 + 0.35 * i / 16.0   # 위쪽 조각일수록 늦게 떨어진다
		pieces.tween_property(piece, "position:x", land.x, time)
		pieces.tween_property(piece, "position:z", land.z, time)
		pieces.tween_property(piece, "position:y", land.y, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		pieces.tween_property(piece, "rotation", piece.rotation + Vector3(2.0, 1.0, 2.0), time)
		pieces.tween_property(piece, "position:y", -0.4 * U, 0.7).set_delay(1.6)
		pieces.tween_callback(piece.queue_free).set_delay(2.4)


## 예고 표시. 진행도는 전투의 남은 시간(cd)에서 읽어, 기절·둔화로 늦어지면 표시도 같이 늦어진다.
func _show_omen(view: Dictionary, unit: Dictionary) -> void:
	var charging: bool = unit.alive and not (unit.charge as Array).is_empty()
	if not charging:
		_clear_omen(view)
		return
	if view.omen.is_empty():
		var discs: Array = []
		var nodes: Array = []
		for target in unit.charge:
			var spot: Vector3 = _actors[target.side][target.slot].origin
			for filled in [false, true]:
				var disc := MeshInstance3D.new()
				var mesh := CylinderMesh.new()
				mesh.top_radius = 0.85 * U
				mesh.bottom_radius = 0.85 * U
				mesh.height = 0.02 * U
				disc.mesh = mesh
				var material := Room._material(Color(OMEN, 0.6 if filled else 0.25))
				material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				disc.material_override = material
				_arena.add_child(disc)
				disc.position = spot + Vector3.UP * (0.06 if filled else 0.04) * U
				nodes.append(disc)
				if filled:
					discs.append(disc)
		view.omen = {"nodes": nodes, "discs": discs}
	# 창을 막 열어 화면 크기가 정해지기 전에는 자리를 잴 수 없다.
	if not view.omen.has("named") and Vector2(_arena.get_viewport().size) == size:
		view.omen["named"] = true
		view.omen.nodes.append(_say(unit.special.name + "!", OMEN, view))
	var progress := clampf(1.0 - float(unit.cd) / float(unit.special.windup), 0.02, 1.0)
	for disc in view.omen.discs:
		disc.scale = Vector3(progress, 1.0, progress)
	view.tilt.rotation.z = -0.28 * progress   # 뒤로 젖히며 부풀었다가 터진다
	view.tilt.scale = Vector3.ONE * (1.0 + 0.1 * progress)


func _clear_omen(view: Dictionary) -> void:
	if view.omen.is_empty():
		return
	for node in view.omen.nodes:
		node.queue_free()
	view.omen = {}
	view.tilt.rotation.z = 0.0
	view.tilt.scale = Vector3.ONE


## 캐릭터 머리 위(at을 주면 그 자리에 섰을 때의 머리 위) 가까운 빈자리에 글자를 띄운다.
func _say(text: String, color: Color, view: Dictionary, at: Variant = null) -> Label:
	var blocked: Array = []
	for side in _actors:
		for other in _actors[side]:
			if not other.dead:
				blocked.append(_screen_rect(other, other.origin))
	var over := _screen_rect(view, view.origin if at == null else at)
	return _labels.say(text, color, Vector2(over.get_center().x, over.position.y), blocked, size.max(Vector2(400, 200)))


## 캐릭터가 화면에서 차지하는 칸. 머리 위 별 자리까지 넉넉히 잡는다.
func _screen_rect(view: Dictionary, at: Vector3) -> Rect2:
	var camera := _arena.get_viewport().get_camera_3d()
	if camera == null:
		return Rect2()
	var feet := camera.unproject_position(at)
	var top := camera.unproject_position(at + Vector3.UP * (float(view.height) + 1.8))
	var tall := feet.y - top.y
	return Rect2(feet.x - tall * 0.33, top.y, tall * 0.66, tall)


## 방패지기가 동료 앞으로 뛰어들어 대신 맞고 돌아온다. 이어지는 공격은 뛰어든 자리로 향한다.
func _on_guarded(guard: Dictionary, target: Dictionary) -> void:
	if not is_visible_in_tree():
		return
	var view: Dictionary = _actors.enemy[guard.slot]
	var spot: Vector3 = _actors.enemy[target.slot].origin + Vector3.LEFT * 1.1 * U
	view["at"] = spot
	view["guard_at"] = _battle.elapsed
	view["guard_spot"] = spot
	if view.motion != null:
		view.motion.kill()
	view.motion = create_tween()
	view.motion.tween_property(view.actor, "position", spot, 0.1)
	view.motion.tween_interval(0.35)
	view.motion.tween_property(view.actor, "position", view.origin, 0.25).set_trans(Tween.TRANS_QUAD)
	_labels.fade(_say("대신 맞기", Color("#ffe09a"), view, spot))
	FX.ward(view.actor)


## 이번 공격이 향할 자리(대신 맞는 중이면 뛰어든 자리).
func _hit_spot(view: Dictionary) -> Vector3:
	var at: Vector3 = view.get("at", view.origin)
	view.erase("at")
	return at


func _set_flash(view: Dictionary, on: bool) -> void:
	if view.model is Claw:
		if on:
			view.model.hurt(_battle.elapsed)
	elif view.model != null:
		view.model.set_flash(on)
	elif view.sprite != null:
		view.sprite.modulate = Color(1.0, 0.45, 0.4) if on else Color.WHITE


## 맞음: 붉게 깜빡이며 맞은 방향으로 살짝 밀렸다 돌아온다.
func _hurt(view: Dictionary, direction: Vector3, delay: float) -> void:
	if view.dead:
		return
	if view.hurt != null:
		view.hurt.kill()
	var push := direction * 0.35 * U
	var hurt := create_tween()
	hurt.tween_interval(delay)
	hurt.tween_callback(_set_flash.bind(view, true))
	hurt.tween_property(view.visual, "position", push, 0.06)
	hurt.tween_callback(_set_flash.bind(view, false))
	hurt.tween_property(view.visual, "position", Vector3.ZERO, 0.18)
	view.hurt = hurt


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


func _shot(from: Vector3, to: Vector3, color: Color) -> float:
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
	return 0.24


func _on_acted(attacker: Dictionary, target: Dictionary, healing: bool) -> void:
	if not is_visible_in_tree():
		return
	var source: Dictionary = _actors[attacker.side][attacker.slot]
	var destination: Dictionary = _actors[target.side][target.slot]
	var spot := _hit_spot(destination)
	var direction: Vector3 = (spot - source.origin).normalized()
	var missed: bool = destination.get("missed", -1.0) == _battle.elapsed
	if source.model is Claw:
		source.model.contact(attacker, _battle.elapsed, _arena.to_global(spot))
		if not missed:
			_hurt(destination, direction, 0.0)
		return
	_swing(source, attacker, direction)
	if attacker.get("ranged", false) or healing:
		var arrive := _shot(source.origin, spot, Color("#9ce4bb") if healing else Color("#fdd191"))
		if not healing and not missed:
			_hurt(destination, direction, arrive)
	else:
		_lunge(source, spot - direction * 1.0 * U)
		if not missed:
			_hurt(destination, direction, 0.14)


## 룬 때문에 빗나갔다(안개에 흐려졌거나 눈이 가려졌다).
func _on_missed(target: Dictionary) -> void:
	if not is_visible_in_tree():
		return
	var view: Dictionary = _actors[target.side][target.slot]
	view["missed"] = _battle.elapsed   # 바로 뒤에 오는 acted가 맞은 시늉을 하지 않게
	_labels.fade(_say("빗나감", Color("#dce4ef"), view))


func _on_rune_fired(id: String, source: Dictionary, targets: Array) -> void:
	if not is_visible_in_tree():
		return
	var views: Array = targets.map(func(t): return _actors[t.side][t.slot])
	for i in targets.size():   # 방금 대신 맞으러 뛰어든 방패지기는 도착한 자리에서 맞는다
		if views[i].get("guard_at", -1.0) == _battle.elapsed:
			views[i].actor.position = views[i].guard_spot
	var actors: Array = views.map(func(v): return v.actor)
	var from: Node3D = _actors[source.side][source.slot].actor
	if id in ReactVfx.GROUND:
		if _ground.has(source.slot) and is_instance_valid(_ground[source.slot]) and not Runes3D.is_rune(id):
			_ground[source.slot].queue_free()   # 땅에 남는 반응은 용병마다 하나
		var holder := Node3D.new()
		_arena.add_child(holder)
		holder.position = actors[0].position
		var seconds := ReactVfx.seconds_of(id)
		if id == "wind+f":   # 불길은 시전자와 맞은 적의 가운데에서 재서 양쪽으로 잇는다
			holder.position = (from.position + actors[0].position) * 0.5
		ReactVfx.ground(id, holder, 2.6 if id == "ef" else 3.4, seconds, from)
		holder.create_tween().tween_callback(holder.queue_free).set_delay(seconds + 0.5)
		if not Runes3D.is_rune(id):
			_ground[source.slot] = holder
	elif Runes3D.is_rune(id):
		RuneVfx.hit(id, from, actors, targets.size() > 3)
	else:
		ReactVfx.play(id, from, actors[0].global_position, 3.4, actors)


## 스킬: 시전자 머리 위에 이름, 맞은 쪽에 속성 파편. 남는 상태(화상·기절·느려짐)는 _show_status가 그린다.
func _on_skill_cast(caster: Dictionary, skill: Dictionary, targets: Array) -> void:
	if not is_visible_in_tree():
		return
	var source: Dictionary = _actors[caster.side][caster.slot]
	var color: Color = ElementSkills3D.ELEMENT_COLORS.get(str(skill.get("element", "")), Color("ffd27a"))
	_clear_omen(source)   # 예고 글자가 비운 자리에 이름을 그대로 잇는다
	_labels.fade(_say(str(skill.name), color.lightened(0.35), source))
	if skill.get("id", "") == Ward.ID:
		return   # 아군 피격이나 돌진 없이 전용 인장 동작만 재생한다.
	if targets.is_empty():
		return
	var direction: Vector3 = (_actors[targets[0].side][targets[0].slot].origin - source.origin).normalized()
	_swing(source, caster, direction)
	if not caster.get("ranged", false):
		_lunge(source, source.origin + direction * 1.2 * U)
	for target in targets:
		var view: Dictionary = _actors[target.side][target.slot]
		var spot := _hit_spot(view)
		if float(skill.get("stun", 0.0)) > 0.0:
			view.stun = {"on": false, "cd": float(target.cd), "until": _battle.elapsed + float(skill.stun)}
		if skill.has("drain"):
			FX.drain(_arena, spot + Vector3.UP * 3.0, source.origin + Vector3.UP * float(source.height) * 0.6)
		elif skill.get("all", false) and not skill.has("slow"):
			FX.judgment(_arena, spot)
		else:
			FX.hit(view.actor, str(skill.get("element", "")), direction)
		_hurt(view, direction, 0.12)
	var word := _effect_word(skill)
	if word != "":   # 여럿이 걸리면 한 번만 쓴다
		var middle: Dictionary = _actors[targets[0].side][targets[targets.size() / 2].slot]
		_labels.fade(_say(("모두 " if targets.size() > 1 else "") + word, color.lightened(0.35), middle))


static func _effect_word(skill: Dictionary) -> String:
	if float(skill.get("stun", 0.0)) > 0.0:
		return "기절"
	if not (skill.get("slow", []) as Array).is_empty():
		return "느려짐"
	if not (skill.get("burn", []) as Array).is_empty():
		return "화상"
	return "체력 흡수" if skill.has("drain") else ""
