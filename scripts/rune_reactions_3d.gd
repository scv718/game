extends RefCounted

## 스킬의 속성과 스킬 칸 룬의 원소가 만나 일어나는 반응 24가지(SPEC 3장). 수치와 설명은 rune_config_3d.gd의 REACTIONS.
## 스킬 한 번에 한 번. 몸에 붙는 반응은 맞은 적마다(touch), 나머지는 스킬 모양이 정하는 자리에서 한 번(_burst) 일어난다.
## 여럿을 한꺼번에 때리는 곳은 때리기 전에 aim, 다 때린 뒤 settle을 부른다. 그러지 않는 스킬은 처음 맞은 적이 자리가 된다.
const Config := preload("res://scripts/rune_config_3d.gd")
const Vfx := preload("res://scripts/rune_react_vfx_3d.gd")
const R := Config.REACTIONS
## 스킬 범위만큼 퍼지는 모양, 마지막 적에서 일어나는 모양, 가운데 자리가 있는 모양.
const WIDE := ["area", "self_aoe"]
const LAST := ["chain", "line"]
const CENTERED := ["area", "proj_aoe", "self_aoe"]


static func aim(a: Dictionary, hits: Array, center: Variant, battle: Variant = null) -> void:
	if a.get("react", "") == "" or a.reacted:
		return
	var at: Array = []
	for e in hits:
		if e is Dictionary or is_instance_valid(e):
			at.append([e, e.slot if battle != null else e.global_position])
	if not at.is_empty():
		a.spot = {"hits": at, "center": center}


static func settle(a: Dictionary, battle: Variant = null, caster: Variant = null) -> void:
	if not a.has("spot"):
		return
	var spot: Dictionary = a.spot
	a.erase("spot")
	var source: Variant = caster if battle != null else Runes3D.Combat.owner_of(a)
	if source == null or not a.used or a.reacted:
		return
	var hits: Array = spot.hits
	var at: Variant = hits[-1 if a.kind in LAST else 0][1]
	var who: Variant = hits[-1 if a.kind in LAST else 0][0]
	if a.kind in CENTERED:
		at = spot.center
		if a.kind == "self_aoe":
			at = source.slot if battle != null else source.global_position
		var gap := func(p: Variant) -> float: return absf(p - at) if battle != null else WorldCoords3D.distance_xz(p, at)
		var nearest: Array = hits[0]
		for h in hits:
			if gap.call(h[1]) < gap.call(nearest[1]):
				nearest = h
		who = nearest[0]
		if R[a.react].way == "spread" or battle != null:   # 던전에서 시전자 발밑은 가장 가까운 적의 칸이다
			at = nearest[1]
	_burst(source, a, at, who, battle)


## 스킬이 한 명을 때린 순간.
static func touch(source: Variant, target: Variant, a: Dictionary, battle: Variant) -> void:
	var n: Dictionary = R[a.react]
	if n.way == "body":
		if a.touched.get("react", {}).size() < int(n.count):
			for e in Runes3D.Combat._fresh(a, "react", [target]):
				_on_body(source, e, a, n, battle)
	elif not a.reacted and not a.has("spot"):
		_burst(source, a, target.slot if battle != null else target.global_position, target, battle)


static func _hurt(source: Variant, a: Dictionary, ratio: float, battle: Variant) -> int:
	return maxi(1, roundi(Runes3D.Combat.might(source, battle) * ratio * float(a.power) * float(a.fx.values()[0])))


## 늦게 터지는 한 번. 처음 맞은 사람이 사라져도 자리는 남는다.
static func _later(source: Variant, battle: Variant, key: String, wait: float, act: Callable) -> void:
	Runes3D.Combat.zone(source, battle, {"id": key, "center": source.slot if battle != null else source.global_position, "limit": 0, "first": maxf(wait, 0.05), "ground": false}, act)


static func _on_body(source: Variant, e: Variant, a: Dictionary, n: Dictionary, battle: Variant) -> void:
	var RC := Runes3D.Combat
	var key: String = a.react
	match key:
		"fire+f":
			var alone: bool = a.kind == "single" or (a.has("spot") and a.kind != "fire_barrier" and a.spot.hits.size() == 1)
			RC.status(RC.state(e), "blue", 1.0, n.sec)
			RC.burn(e, source, _hurt(source, a, n.one_dot if alone else n.dot, battle), n.sec)
		"fire+e", "water+a":
			var kind := "clay" if key == "fire+e" else "lift"
			var held: bool = RC.hold(e, kind, n.sec, battle)
			var hurt := _hurt(source, a, n.hit, battle)
			_later(source, battle, key, float(n.sec) * RC.weight(e) if held else 0.1, func(_foes, _z, from, fight):
				if not (e is Dictionary or is_instance_valid(e)):
					return
				if key == "water+a":
					RC.derived(e, hurt, fight, from)
					return
				var near: Array = RC.nearby(from, e.slot if fight != null else e.global_position, e, n.radius, n.near, fight)
				for other in near:
					RC.derived(other, hurt, fight, from)
				_show("clay_break", from, e.slot if fight != null else e.global_position, n.radius, [e], fight))
		"ice+f":
			RC.status(RC.state(e), "crack", n.crack, n.sec)
			RC.Vfx.mark(e)
		"earth+w":
			RC.shove(source, e, n.push, battle)
			RC.hinder(e, n.slow, n.sec)
	_show(key, source, e.slot if battle != null else e.global_position, 3.0, [e], battle)


static func _burst(source: Variant, a: Dictionary, at: Variant, who: Variant, battle: Variant) -> void:
	a.reacted = true
	var RC := Runes3D.Combat
	var key: String = a.react
	var n: Dictionary = R[key]
	var radius := float(n.get("radius", 3.0))
	if n.way == "spot" and a.kind in WIDE and a.radius > 0.0:
		radius = minf(a.radius, Config.AREA_CAP)
	var hurt := _hurt(source, a, n.get("hit", 0.0), battle)
	var strike := func(foes, _z, from, fight):
		for e in foes:
			RC.derived(e, hurt, fight, from)
	var foes: Array = []
	if n.way == "spot":
		foes = RC.nearby(source, at, null, radius, n.count, battle)
		if battle != null:
			foes = foes.filter(func(e): return absi(int(e.slot) - int(at)) <= 1)
	var spec := {"id": key, "center": at, "radius": radius, "limit": int(n.get("count", 0)), "react": true, "every": float(n.get("every", 1.0)), "count": 1}
	if n.has("every"):
		spec.count = roundi(float(n.sec) / float(n.every))
	match key:
		"lightning+f":
			RC.zone(source, battle, spec.merged({"first": n.delay, "ground": false, "react": false}, true), strike)
		"water+w":
			RC.zone(source, battle, spec.merged({"first": n.delay, "ground": false, "react": false}, true), func(inside, z, from, fight):
				strike.call(inside, z, from, fight)
				for e in inside:
					RC.hinder(e, n.slow, n.sec))
		"fire+a", "water+f", "ice+e", "wind+e", "earth+f":
			RC.zone(source, battle, spec, strike)
		"lightning+a":
			spec.ground = false   # 허공에 떠 있어 땅을 덮지 않는다
			RC.zone(source, battle, spec, func(inside, z, from, fight):
				strike.call(inside, z, from, fight)
				if not inside.is_empty():
					_show("orb_bolt", from, z.center, 1.0, inside, fight))
		"water+e":
			RC.zone(source, battle, spec.merged({"first": 0.05, "gate": false}, true), func(inside, z, _from, fight):
				for e in inside:
					if fight == null:
						RC.slow(e, n.slow, 0.7)
						RC.status(RC.state(e), "sink", 1.0, 0.7)
						RC.Vfx.mark(e)
					elif z.index == 1:   # 던전에는 걸음이 없어 다음 공격이 한 번 늦어진다
						e.cd = float(e.cd) + RC.weight(e)
						RC.status(RC.state(e), "sink", 1.0, n.sec))
		"ice+a":
			RC.zone(source, battle, spec.merged({"first": 0.05, "gate": false}, true), func(inside, _z, _from, _fight):
				for e in inside:
					RC.status(RC.state(e), "chill", n.chill, 0.7)
					RC.status(RC.state(e), "snow", 1.0, 0.7))
		"wind+f":
			var dot := _hurt(source, a, n.dot, battle)
			var start: Variant = null if battle != null else source.global_position
			spec.first = 0.1
			spec.gate = false
			if battle == null:   # 시전자에서 맞은 적까지의 띠
				spec.center = (start + at) * 0.5
				spec.radius = start.distance_to(at) * 0.5 + n.width
				spec.limit = 99
			RC.zone(source, battle, spec, func(inside, _z, from, fight):
				if fight == null:
					inside = inside.filter(func(e): return Geometry3D.get_closest_point_to_segment(WorldCoords3D.flatten(e.global_position), WorldCoords3D.flatten(start), WorldCoords3D.flatten(at)).distance_to(WorldCoords3D.flatten(e.global_position)) <= n.width).slice(0, n.count)
				for e in inside:
					RC.burn(e, from, dot, n.burn))
		"fire+w":
			for e in foes:
				RC.derived(e, hurt, battle, source)
				RC.push_from(at, e, n.push, battle)
		"earth+a":
			for e in foes:
				RC.status(RC.state(e), "blind", n.blind, n.sec)
				RC.Vfx.mark(e)
		"lightning+w":
			foes = [who] if RC._alive(who) else []
			foes += RC.nearby(source, at, who, radius, int(n.count) - foes.size(), battle)
			for e in foes:
				RC.derived(e, hurt, battle, source)
				RC.flinch(e, n.sec, battle)
		"lightning+e":
			foes = RC.nearby(source, at, who, radius, n.count, battle)
			for e in foes:
				RC.push_from(at, e, -float(n.pull), battle)
			foes = [who] + foes
		"ice+w":
			foes = RC.nearby(source, at, who, radius, n.count, battle)
			for e in foes:
				RC.hold(e, "iceroot", n.sec, battle)
			foes = [who] + foes
		"wind+w":
			RC.soothe(source, n, float(a.fx.values()[0]), key, battle)
			return
		"wind+a", "earth+e":
			var group: Array = RC._allies(source, battle).slice(0, n.count)
			var tower: bool = battle == null and source.has_method("get_elite")
			for unit in group + ([] if tower and key == "earth+e" else [source]):
				if key == "wind+a":
					RC.quicken(unit, battle)
				else:
					RC.lend_shell(unit, n.shell * float(a.fx.values()[0]))
			foes = group + ([] if tower else [source])
	_show(key, source, at, radius, foes if not foes.is_empty() else [who], battle)


## 치료사가 아군을 치료했다. 스킬 칸 룬의 원소가 덤을 정한다. 부대원에게는 없다.
static func healed(healer: Variant, ally: Variant, amount: int, battle: Variant = null) -> void:
	var RC := Runes3D.Combat
	var fx := RC.fx_of(healer)
	if not Config.on or fx.is_empty() or (healer is Node and healer.has_meta("squad_rune_source")):
		return
	var element := Runes3D.react_of(fx.keys()[0])
	var n: Dictionary = Config.HEALING[element]
	match element:
		"f":
			RC.status(RC.state(ally), "ember", maxi(1, roundi(RC.might(ally, battle) * float(n.dot))), 8.0)
		"w":
			var others: Array = RC._allies(ally, battle).filter(func(u): return int(RC._hp(u)) < RC.full_hp(u))
			others.sort_custom(func(x, y): return float(RC._hp(x)) / RC.full_hp(x) < float(RC._hp(y)) / RC.full_hp(y))
			if not others.is_empty():
				RC.heal(others[0], roundi(amount * float(n.share)))
				ally = others[0]
		"a":
			RC.quicken(ally, battle)
		"e":
			RC.lend_shell(ally, n.shell)
	_show("heal+" + element, healer, ally.slot if battle != null else ally.global_position, 1.0, [ally], battle)


static func _show(key: String, source: Variant, at: Variant, radius: float, units: Array, battle: Variant) -> void:
	if battle != null:
		battle.rune_hit(key, source, units)
	else:
		Vfx.play(key, source, at, radius, units.filter(func(u): return is_instance_valid(u)))
