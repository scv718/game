extends RefCounted

const Meals := preload("res://scripts/meal_catalog.gd")
const WALL := "wall"
const PER_BOWL := 5
const ZONE_LABELS := ["대기", "북쪽", "동쪽", "남쪽", "서쪽"]

var plans := {}
var priority: Array[String] = []
var fed := {}
var receipt: Array[Dictionary] = []
var settled_day := -1


static func bowls(people: int) -> int:
	return ceili(people / float(PER_BOWL))


static func group_id(data: MercenaryData, roster: Node) -> String:
	var squad: Dictionary = roster.squad_of_elite(data.id) if roster != null else {}
	return str(squad.id) if not squad.is_empty() else "zone:%d" % int(data.defense_zone)


static func forecast_groups(tree: SceneTree) -> Dictionary:
	var squads := tree.get_first_node_in_group("squad_roster_3d")
	var groups := {}
	var mercs := tree.get_first_node_in_group("mercenary_roster_3d")
	if squads != null:
		for squad in squads.squads:
			groups[str(squad.id)] = {"name": squad.name, "people": int(squad.soldiers)}
		var present: int = squads.garrison.actors().size()
		var need := maxi(0, WallGarrison3D.SIZE - present)
		var slots := WallRampart3D.free_slots(tree, WallRampart3D.anchor(tree), need) if need > 0 else []
		groups[WALL] = {"name": "성벽 수비대", "people": present + slots.size()}
	if mercs == null:
		return groups
	var absent: Dictionary = mercs._members_on_dungeon_run().merged(WatchTower3D.garrisoned_ids(tree))
	for merc in mercs.get_alive():
		if absent.has(merc.id) or not SquadRoster3D.deploys(tree, merc.id):
			continue
		var id := group_id(merc, squads)
		if not groups.has(id) and merc.defense_zone == MercenaryData.DefenseZone.NONE:
			continue
		_add_group(groups, id, merc.defense_zone)
		groups[id].people += 1
	return groups


static func deployed_groups(tree: SceneTree) -> Dictionary:
	var squads := tree.get_first_node_in_group("squad_roster_3d")
	var excluded := WatchTower3D.garrisoned_ids(tree)
	var groups := {}
	var seen := {}
	for actor in tree.get_nodes_in_group("mercenaries_3d"):
		var parent: Node = actor.get_parent()
		if not actor.alive or actor.is_queued_for_deletion() or parent == null or not parent.is_in_group("world3d"):
			continue
		var data: MercenaryData = actor.merc_data
		if data == null or excluded.has(data.id) or seen.has(data.id):
			continue
		var id := group_id(data, squads)
		if actor.is_in_group(WallGarrison3D.GROUP):
			id = WALL
		elif actor.is_in_group("squad_actors_3d"):
			id = str(actor.get_meta("squad_id", id))
		if not groups.has(id):
			_add_group(groups, id, data.defense_zone)
			var squad: Dictionary = squads.get_squad(id) if squads != null else {}
			if not squad.is_empty():
				groups[id].name = squad.name
		groups[id].members.append(data.id)
		groups[id].people += 1
		seen[data.id] = true
	return groups


static func _add_group(groups: Dictionary, id: String, zone: int) -> void:
	if groups.has(id):
		return
	var name := "독립 용병 · " + str(ZONE_LABELS[clampi(zone, 0, ZONE_LABELS.size() - 1)])
	if id == WALL:
		name = "성벽 수비대"
	elif not id.begins_with("zone:"):
		name = id
	groups[id] = {"name": name, "people": 0, "members": []}


func set_plan(group: String, food: String) -> void:
	if food.is_empty():
		plans.erase(group)
		priority.erase(group)
	elif Meals.is_meal(food):
		plans[group] = food
		if group not in priority:
			priority.append(group)


func allocation(groups: Dictionary, resources: Node) -> Dictionary:
	var debits := {}
	var members := {}
	var rows: Array[Dictionary] = []
	for group in priority:
		if not groups.has(group) or not plans.has(group):
			continue
		var info: Dictionary = groups[group]
		var food: String = plans[group]
		var need := bowls(int(info.people))
		var free: int = resources.get_food(food) - int(debits.get(food, 0))
		var short := maxi(0, need - free)
		var taken := need if short == 0 else 0
		rows.append({"group": group, "name": info.name, "food": food, "people": info.people,
			"needed": need, "short": short, "paid": taken})
		if taken > 0:
			debits[food] = int(debits.get(food, 0)) + taken
			for member in info.get("members", []):
				members[member] = food
	return {"rows": rows, "cost": debits, "fed": members}


func settle(day: int, groups: Dictionary, resources: Node) -> bool:
	if settled_day == day:
		return false
	var result := allocation(groups, resources)
	return resources.apply_transaction(result.cost, {}, "", _record.bind(day, result)).ok


func _record(day: int, result: Dictionary) -> bool:
	settled_day = day
	fed = result.fed
	receipt.assign(result.rows)
	return true


func reset() -> void:
	plans.clear()
	priority.clear()
	fed.clear()
	receipt.clear()


func restore(data: Dictionary) -> void:
	reset()
	for group in data.get("priority", []):
		set_plan(str(group), str(data.get("plans", {}).get(group, "")))
	settled_day = int(data.get("settled_day", -1))


func snapshot() -> Dictionary:
	return {"plans": plans.duplicate(), "priority": priority.duplicate(), "settled_day": settled_day}
