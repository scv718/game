extends Node3D

## 밤 전투에서 땅에 자리 잡는 룬 효과와 반응 하나(RuneCombat3D.zone). 시간이 되면 안의 적에게 일하고, 시전자가 사라지면 꺼진다.
## 화면을 덮지 않게: 땅에 남는 것은 모두 합쳐 GROUND_LIMIT개까지, 반응은 용병마다 하나(SPEC 4-3).
const Config := preload("res://scripts/rune_config_3d.gd")
const Echo := preload("res://scripts/vfx/skill_shadow_decoy.gd")
const GROUP := &"rune_ground_3d"
static var _serial := 0

var _source: WeakRef
var _owner := ""   # 탑이면 처음에 있던 정예의 id
var _zone := {}
var _linger := 0.5


static func lay(source: Node, zone: Dictionary) -> void:
	var node := new()
	node.name = "RuneGround"
	node._source = weakref(source)
	node._owner = str(source.get("elite_id")) if source.has_method("get_elite") else ""
	node._zone = zone
	if zone.ground or zone.react:
		var others := source.get_tree().get_nodes_in_group(GROUP).filter(func(o): return not o.is_queued_for_deletion())
		others.sort_custom(func(x, y): return x.get_meta("serial") < y.get_meta("serial"))
		if zone.react:
			for o in others.filter(func(o): return o._zone.react and o._source.get_ref() == source):
				others.erase(o)
				o.queue_free()
		if zone.ground and Config.on:
			others = others.filter(func(o): return o._zone.ground)
			while others.size() >= Config.GROUND_LIMIT:
				others.pop_front().queue_free()
		_serial += 1
		node.set_meta("serial", _serial)
		node.add_to_group(GROUP)
	source.get_parent().add_child(node)
	node.global_position = zone.center
	if zone.ground or zone.react:
		Runes3D.Combat.Reactions.Vfx.ground(zone.id, node, zone.radius, float(zone.get("first", zone.every)) + zone.every * (zone.count - 1), source)


func _physics_process(delta: float) -> void:
	if _zone.index >= _zone.count:
		_linger -= delta
		if _linger <= 0.0:
			queue_free()
		return
	var source: Node = _source.get_ref()
	if not is_instance_valid(source) or not source.is_inside_tree() or source.is_queued_for_deletion() or source.get("alive") == false \
			or (_owner != "" and (source.elite_id != _owner or not source.is_active())):
		queue_free()
		return
	_zone.wait -= delta
	while _zone.wait <= 0.0001 and _zone.index < _zone.count:
		_zone.wait += _zone.every
		Runes3D.Combat.pulse(source, _zone)
	if _zone.index >= _zone.count:
		remove_from_group(GROUP)


## 신기루: 시전자를 닮은 아지랑이가 옆에 서서 적을 끌어간다. 끝나면 적은 원래 하던 일로 돌아간다.
static func mirage(source: Node3D, foes: Array, seconds: float) -> void:
	var decoy := Mirage.new()
	decoy.name = "RuneMirage"
	source.get_parent().add_child(decoy)
	var away: Vector3 = (source.global_position - (foes[0] as Node3D).global_position).slide(Vector3.UP).normalized()
	decoy.global_position = source.global_position + away.rotated(Vector3.UP, 1.2) * 4.5
	decoy.left = seconds
	decoy.length = seconds
	if source.get("_vfx_look") != null:
		decoy.echo = Echo.play(decoy, source, seconds)
		Runes3D.Combat.Reactions.Vfx.shimmer(decoy, seconds)
	for foe in foes:
		if foe is EnemyActor3D:
			foe.follow_shadow(decoy, seconds)
			decoy.pulled.append([foe, seconds * Runes3D.Combat.weight(foe)])


class Mirage extends Node3D:
	var left := 0.0
	var length := 0.0
	var echo: Node3D
	var pulled: Array = []

	func _physics_process(delta: float) -> void:
		left -= delta
		if is_instance_valid(echo):
			echo.advance(length - left, delta)
		for pair in pulled.duplicate():
			if left <= 0.0 or length - left >= pair[1]:
				pulled.erase(pair)
				if is_instance_valid(pair[0]):
					pair[0].release_shadow(self)
		if left <= 0.0:
			queue_free()

	func _exit_tree() -> void:
		for pair in pulled:
			if is_instance_valid(pair[0]):
				pair[0].release_shadow(self)
