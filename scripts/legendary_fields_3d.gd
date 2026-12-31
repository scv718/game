extends RefCounted

## 시간이 흐르는 세 효과. 시전자의 자식이라 시전자가 사라지면 함께 걷힌다. 전술 정지와 배속은 물리 시계를 따른다.
const FX := preload("res://scripts/vfx/skill_legendary.gd")
const EPS := 0.00001


class Field extends Node3D:
	var def: Dictionary
	var power: int
	var actor: Node3D
	var age := 0.0
	var _born: int
	var _archer_id := ""

	func _attach(p_def: Dictionary, p_actor: Node3D, p_power: int, at: Vector3) -> void:
		def = p_def
		actor = p_actor
		power = p_power
		top_level = true
		process_mode = Node.PROCESS_MODE_PAUSABLE
		_born = Engine.get_physics_frames()
		actor.add_child(self)
		global_position = at

	func _strike(foe: Node, amount: float) -> void:
		Runes3D.Combat.direct(def.get("rune_action", {}), foe, maxi(1, roundi(amount)), null, Callable(), actor)

	func _physics_process(delta: float) -> void:
		if not is_instance_valid(actor) or not _active():
			queue_free()
		elif not is_queued_for_deletion() and _born != Engine.get_physics_frames():
			age += delta
			_step()

	func _active() -> bool:
		if actor is WatchTower3D:
			var elite: MercenaryData = actor.get_elite()
			return actor.is_active() and elite != null and elite.alive and elite.id == _archer_id
		return actor.alive

	func _step() -> void:
		pass


## 오르빈의 길잡이 살: 고정된 자리에 서서 처음 들어온 적을 한 번씩 센다.
class Guide extends Field:
	var struck := {}
	var _art: Node3D

	func begin(p_def: Dictionary, p_actor: Node3D, point: Vector3, p_power: int) -> void:
		name = &"GuideFeather"
		if p_actor is WatchTower3D:
			_archer_id = p_actor.elite_id
		_attach(p_def, p_actor, p_power, point)
		_art = FX.guide(self, p_actor._figures if p_actor is WatchTower3D else p_actor, def)

	func _step() -> void:
		if age + EPS >= float(def.delay) + float(def.duration):
			queue_free()
			return
		FX.guide_step(_art, age, def)
		if age + EPS < float(def.delay):
			return
		var kits := load("res://scripts/legendary_kits_3d.gd")
		for foe in EnemyGrid3D.near(get_tree(), global_position, def.radius):
			if struck.size() >= int(def.limit):
				return
			if struck.has(foe.get_instance_id()) or not kits.PLAN.grounded(self, foe) \
					or not kits.PLAN.Ground.path_open(self, global_position, foe.global_position):
				continue
			struck[foe.get_instance_id()] = true
			FX.guide_hit(self, foe)
			var gain: float = kits._bow_gain(actor, foe)
			RangedSkills3D._slow(foe, def.slow[0], def.slow[1])
			kits.survey(actor, foe)
			_strike(foe, power * float(def.power) * gain)


## 녹시아의 시침질: 한쪽의 체력 감소를 다른 쪽에 나눈다. 나눈 피해는 다시 나누지 않는다.
class Tether extends Field:
	var ends: Array[EnemyActor3D] = []
	var moves := 0
	var _sharing := false
	var _art: Node3D

	func begin(p_def: Dictionary, p_actor: MercenaryActor3D, targets: Array, p_power: int) -> void:
		name = &"TackingThread"
		_attach(p_def, p_actor, p_power, targets[0].global_position)
		_art = FX.tether(self, targets.size())
		for foe in targets:
			ends.append(foe)
			FX.needle(actor, foe)
		_sharing = true
		for foe in targets:
			_strike(foe, power * float(def.power))
		_sharing = false
		for foe in ends:
			if is_instance_valid(foe) and foe.alive:
				_sew(foe)
		_mend()
		FX.tether_step(_art, ends, age, def.duration)

	func _sew(foe: EnemyActor3D) -> void:
		foe.hit_taken.connect(_share.bind(foe))

	func _share(amount: int, from: EnemyActor3D) -> void:
		if _sharing or is_queued_for_deletion() or not ends.has(from):
			return
		for foe in ends:
			if is_instance_valid(foe) and foe != from and foe.alive:
				_sharing = true
				foe.take_rune_damage(maxi(1, roundi(amount * float(def.share))))
				_sharing = false

	## 한쪽이 쓰러지면 어두운 솔기가 있을 때만 가까운 적으로 옮겨 꿴다.
	func _mend() -> void:
		var alive := ends.filter(func(e): return is_instance_valid(e) and e.alive and e.is_inside_tree())
		if alive.size() == ends.size():
			return
		var kits := load("res://scripts/legendary_kits_3d.gd")
		var seam: Dictionary = kits.owned(actor, "s_dark_seam")
		var next: EnemyActor3D
		if not alive.is_empty() and not seam.is_empty() and moves < int(seam.limit):
			next = kits.nearest(actor, alive[0].global_position, seam.radius, alive)
		ends.assign(alive)
		if next != null:
			moves += 1
			ends.append(next)
			_sew(next)
			FX.needle(alive[0], next)
			if seam.has("power"):
				_sharing = true
				_strike(next, power * float(seam.power))
				_sharing = false
		if ends.size() < 2:
			queue_free()

	func _step() -> void:
		_mend()
		if is_queued_for_deletion():
			return
		var lead := ends[0]
		if is_instance_valid(lead):
			ends.assign(ends.filter(func(e): return is_instance_valid(e) and WorldCoords3D.distance_xz(lead.global_position, e.global_position) <= float(def.leash)))
		if age + EPS >= float(def.duration) or ends.size() < 2:
			queue_free()
			return
		FX.tether_step(_art, ends, age, def.duration)


## 녹시아의 조여드는 매듭: 걸린 동안 잃은 체력을 모았다가 한 번에 닫는다.
class Knot extends Field:
	var foe: EnemyActor3D
	var stored := 0
	var _art: Node3D

	func begin(p_def: Dictionary, p_actor: MercenaryActor3D, p_foe: EnemyActor3D, p_power: int) -> void:
		name = &"TighteningKnot"
		_attach(p_def, p_actor, p_power, p_foe.global_position)
		foe = p_foe
		_art = FX.knot(self, actor, foe)
		foe.hit_taken.connect(_gather)
		if foe.get_meta("tier", "common") == "common":
			foe.set_eclipse_rate(get_instance_id(), def.slow_factor)

	func _gather(amount: int) -> void:
		stored += amount

	func ratio() -> float:
		return minf(1.0, stored * float(def.gather) / (power * float(def.cap)))

	func _step() -> void:
		var lives := is_instance_valid(foe) and foe.alive and foe.is_inside_tree()
		if lives:
			global_position = foe.global_position
		if lives and age + EPS < float(def.duration):
			FX.knot_step(_art, age / float(def.duration), ratio())
			return
		_close()

	func _close() -> void:
		var amount := power * (float(def.power) + float(def.cap) * ratio())
		_release()
		FX.knot_burst(actor.get_parent(), global_position, def.radius, ratio())
		ElementSkills3D._play_sound({"sfx": "skill_void_collapse"}, global_position, get_tree())
		for other in EnemyGrid3D.near(get_tree(), global_position, def.radius):
			if other != foe and absf(other.global_position.y - global_position.y) <= 2.0:
				_strike(other, amount * 0.5)
		if is_instance_valid(foe) and foe.alive:
			_strike(foe, amount)
		if def.has("again"):
			var next: EnemyActor3D = load("res://scripts/legendary_kits_3d.gd").nearest(actor, global_position, 8.0, [foe])
			if next != null:
				var weaker := def.duplicate()
				weaker.erase("again")
				Knot.new().begin(weaker, actor, next, maxi(1, roundi(power * float(def.again))))
		queue_free()

	func _release() -> void:
		if is_instance_valid(foe):
			foe.set_eclipse_rate(get_instance_id(), 1.0)

	func _exit_tree() -> void:
		_release()
