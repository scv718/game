extends RefCounted
class_name SiegeTarget3D

## 밤 습격 적이 진격로 옆 건물을 차례로 부수게 하는 공성 대상 규약(전투 도메인).
## 마을·생산 건물 스크립트는 수정하지 않는다. 체력은 대상 노드의 meta로만 들고,
## 자체 체력이 있는 Wall3D만 원래 take_damage를 쓴다. 거점(keep)과 성문은 기존
## CORE_ATTACK / GATE_ATTACK 경로가 맡으므로 여기서 제외한다.
##
## 한계: 일반 건물이 무너져도 생산 중단·수리 규칙은 없다(마을 도메인 미구현). 무너진
## 건물은 파손 외형(있으면) 또는 주저앉은 외형으로만 표시하고, 충돌은 그대로 둔다.

## houses_3d: 민가도 부순다(무너진 민가는 일꾼 자리·마을 규모에서 빠진다, SquadCapacity).
## watch_towers_3d: 2026-11-25 사용자 "감시탑도 부서져야" — 감시탑도 공성 대상이다(WatchTower3D, TOWER_HP).
const GROUPS := ["buildings_3d", "service_buildings_3d", "walls_3d", "houses_3d", "town_homes_3d", "watch_towers_3d"]
const DEFAULT_HP := 150
const CORE_HP := 300
## 감시탑: 돌 기단이라 민가(150)보다 튼튼하고 돌 성벽(400)보다 약하다.
const TOWER_HP := 250
const META_HP := "siege_hp"
const META_MAX := "siege_max_hp"
const META_BOUNDS := "siege_bounds"
const META_DOWN := "siege_destroyed"
## 2026-11-17: 둘레·플레이어 성벽 구간도 부서진다. 일반 공성 탐색(candidates)에는 넣지 않고,
## 적이 "돌아가는 것보다 부수는 게 빠르다"고 판단할 때만 노린다(EnemyActor3D._breach_check).
const WALL_SEGMENT_GROUP := "town_wall_segments_3d"
## 2026-11-17 사용자: 기본 성벽과 플레이어가 지은 성벽은 체력이 다르다. 기본(돌 요새) 성벽이 더 튼튼하고,
## 목재 10으로 짓는 플레이어 성벽은 약하다(meta "player_wall").
const WALL_SEGMENT_HP := 400
const PLAYER_WALL_HP := 200
## 2026-11-17 건축 길드 Lv.2: 강화 목책(meta "reinforced").
const REINFORCED_WALL_HP := 300
const REINFORCE_COST := {"wood": 15}
const META_REINFORCED := "reinforced"
## 성벽 구간 수리·재건(전체 손실 기준). 목책은 싸고 빠르게, 돌 성벽은 석재가 많이 든다.
const PALISADE_REPAIR := {"wood": 12}
const PALISADE_REBUILD := {"wood": 8}
const STONE_WALL_REPAIR := {"wood": 6, "stone": 30}
const STONE_WALL_REBUILD := {"wood": 10, "stone": 25}
const META_PLAYER_WALL := "player_wall"
## 2026-11-17: 플레이어 목책(200)은 돌을 들여 기본 성벽과 같은 돌 성벽(400)으로 올릴 수 있다.
const WALL_UPGRADE_COST := {"stone": 35, "wood": 5}
const PALISADE_STYLE := "palisade"
const STONE_STYLE := "fortress"
const VFX = preload("res://scripts/vfx_player_3d.gd")


## 2026-11-16 성능: 적 100마리 이상이 같은 프레임에 이 목록을 각자 만들면 5ms씩 튀었다.
## 같은 물리 프레임 안에서는 한 번 만든 목록을 함께 쓴다(무너진 대상은 호출 측 is_target/skip이 거른다).
static var _cache: Array[Node3D] = []
static var _cache_frame := -1


static func candidates(tree: SceneTree) -> Array[Node3D]:
	var frame := Engine.get_physics_frames()
	if frame == _cache_frame:
		return _cache.filter(func(n): return is_instance_valid(n))
	_cache = _build_candidates(tree)
	_cache_frame = frame
	return _cache


## 2026-12-25 성능: point 둘레 limit 안에서 가장 가까운 공성 대상(같은 거리면 목록의 뒤쪽). 외곽 상자는 물리 틱마다 한 번만 꺼낸다.
static var _low := PackedVector3Array()
static var _high := PackedVector3Array()
static var _box_frame := -1


static func nearest(tree: SceneTree, point: Vector3, limit: float, skip: Dictionary) -> Node3D:
	var frame := Engine.get_physics_frames()
	if frame != _cache_frame:
		candidates(tree)
	if frame != _box_frame or _low.size() != _cache.size():
		_box_frame = frame
		_low.resize(_cache.size())
		_high.resize(_cache.size())
		for i in _cache.size():
			var b := bounds(_cache[i]) if is_instance_valid(_cache[i]) else AABB()
			_low[i] = b.position
			_high[i] = b.end
	var best: Node3D = null
	var best_dist := limit
	for i in _low.size():
		var dx := point.x - clampf(point.x, _low[i].x, _high[i].x)
		var dz := point.z - clampf(point.z, _low[i].z, _high[i].z)
		var d := sqrt(dx * dx + dz * dz)
		if d <= best_dist and is_instance_valid(_cache[i]) and not skip.has(_cache[i].get_instance_id()):
			best_dist = d
			best = _cache[i]
	return best


static func _build_candidates(tree: SceneTree) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var seen := {}
	for group in GROUPS:
		for node in tree.get_nodes_in_group(group):
			if seen.has(node):
				continue
			seen[node] = true
			if is_target(node):
				out.append(node)
	return out


static func is_target(node: Node) -> bool:
	if not (node is Node3D) or not is_instance_valid(node) or not node.is_inside_tree():
		return false
	if node is Gate3D:
		return false
	if node.has_method("get_core_type") and node.get_core_type() == "keep":
		return false
	return not is_destroyed(node)


static func is_destroyed(node: Node) -> bool:
	if node is Wall3D:
		return (node as Wall3D).current_hp <= 0
	return bool(node.get_meta(META_DOWN, false))


static func max_hp(node: Node) -> int:
	if node is Wall3D:
		return (node as Wall3D).max_hp
	if not node.has_meta(META_MAX):
		var mx := DEFAULT_HP
		if node.has_method("get_core_type"):
			mx = CORE_HP
		elif node.is_in_group("watch_towers_3d"):
			mx = TOWER_HP
		elif node.is_in_group(WALL_SEGMENT_GROUP):
			mx = WALL_SEGMENT_HP
			if str(node.get_meta("wall_style", "")) == PALISADE_STYLE:
				mx = REINFORCED_WALL_HP if node.get_meta(META_REINFORCED, false) else PLAYER_WALL_HP
		node.set_meta(META_MAX, mx)
	return int(node.get_meta(META_MAX))


static func current_hp(node: Node) -> int:
	if node is Wall3D:
		return (node as Wall3D).current_hp
	return int(node.get_meta(META_HP, max_hp(node)))


## 대상 외곽(XZ)까지 거리. 메쉬 경계는 처음 조회할 때 한 번 계산해 둔다.
static func distance(node: Node3D, point: Vector3) -> float:
	var b := bounds(node)
	var nearest := Vector3(clampf(point.x, b.position.x, b.end.x), point.y, clampf(point.z, b.position.z, b.end.z))
	return WorldCoords3D.distance_xz(point, nearest)


## 대상 외곽 바로 바깥의 공격 위치.
static func attack_point(node: Node3D, point: Vector3) -> Vector3:
	var b := bounds(node).grow(NavigationPolicy3D.NAV_BAKE_RADIUS_UNITS + 0.25)
	return Vector3(clampf(point.x, b.position.x, b.end.x), WorldCoords3D.GROUND_Y, clampf(point.z, b.position.z, b.end.z))


static func bounds(node: Node3D) -> AABB:
	if node.has_method("siege_bounds"):
		return node.siege_bounds()
	if node.has_meta(META_BOUNDS):
		return node.get_meta(META_BOUNDS)
	var b := AABB(node.global_position, Vector3.ZERO)
	var found := false
	for child in node.find_children("*", "VisualInstance3D", true, false):
		var vi := child as VisualInstance3D
		if not vi.is_visible_in_tree() or vi is Light3D or vi is GPUParticles3D:
			continue
		var box := vi.global_transform * vi.get_aabb()
		if box.size.length_squared() <= 0.0001:
			continue
		b = box if not found else b.merge(box)
		found = true
	if node.has_meta("footprint") and not found:
		var f: Vector2 = node.get_meta("footprint")
		b = AABB(node.global_position - Vector3(f.x, 0, f.y) / 2.0, Vector3(f.x, 4.0, f.y))
	node.set_meta(META_BOUNDS, b)
	return b


## 피해를 준다. 이번 피해로 무너졌으면 true.
static func damage(node: Node3D, amount: int) -> bool:
	if amount <= 0 or not is_target(node):
		return false
	if node is Wall3D:
		(node as Wall3D).take_damage(amount)
		return (node as Wall3D).current_hp <= 0
	var hp := maxi(0, current_hp(node) - amount)
	node.set_meta(META_HP, hp)
	var ratio := float(hp) / maxf(max_hp(node), 1)
	var has_states := node.has_method("set_visual_integrity") and node.get_node_or_null("DamagePresentation") != null
	if has_states:
		node.set_visual_integrity(ratio)
	if node.is_in_group(WALL_SEGMENT_GROUP):
		TownWall3D.show_damage(node, ratio, true)
	if hp > 0:
		return false
	node.set_meta(META_DOWN, true)
	dim_lights(node, true)
	if node.is_in_group(WALL_SEGMENT_GROUP):
		set_wall_solid(node, false)
	if not has_states:
		# 파손 모델이 없는 시설: 주저앉은 외형으로 남긴다(수리하면 되돌린다).
		node.set_meta("siege_scale_y", node.scale.y)
		node.scale.y *= 0.35
	if ElementSkills3D.PRO.legacy:
		VFX.play("critical_burst", node.global_position + Vector3.UP * 2.0, node.get_parent())
	else:   # 2026-12-26 터 크기에 맞춘 흙먼지와 돌 조각
		ElementSkills3D.MARKS.collapse(node.get_parent(), bounds(node))
	var audio := node.get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.play_id("torch_snuff" if node is TorchPost3D else "building_collapse", node.global_position)
	return true


## 무너진 건물의 창문·등불을 끈다(어둠 속 적을 밝히지도 않는다). 고치면 다음 밤부터, 밤이면 바로 켠다.
## 시설(svc_*)은 불빛이 공성 대상의 부모 아래에 있어 옮기는 뿌리에서 찾는다. 횃불대는 스스로 켜고 끈다.
static func dim_lights(node: Node3D, down: bool) -> void:
	if node is TorchPost3D:
		return
	var body := TownBuilder3D.movable_root(node)
	var time := node.get_node_or_null("/root/GameTime")
	for l in (body if body != null else node).find_children("*", "OmniLight3D", true, false):
		if down:
			l.set_meta(META_DOWN, true)
			l.visible = false
		elif l.has_meta(META_DOWN):
			l.remove_meta(META_DOWN)
			l.visible = time != null and time.get_phase() == time.Phase.NIGHT
	for mi in (body if body != null else node).find_children("*", "MeshInstance3D", true, false):
		_dim_panes(mi, down)
		if mi.is_in_group(CityArt3D.FLAMES):
			if down:
				mi.set_meta(META_DOWN, true)
				mi.visible = false
			else:
				mi.remove_meta(META_DOWN)


## 창문은 조명을 안 받는 노란 재질, 등불 번짐은 lantern_spill 표면이라 조명을 꺼도 빛난다. 무너진 동안만 어두운 재질로 덮는다.
static func _dim_panes(mi: MeshInstance3D, down: bool) -> void:
	if not down:
		if mi.material_override == CityArt3D.material("dark"):
			mi.material_override = CityArt3D.material("surface")
		var before: Dictionary = mi.get_meta("lit_panes", {})
		for s in before:
			mi.set_surface_override_material(s, before[s])
		mi.remove_meta("lit_panes")
		return
	if mi.mesh == null or mi.material_override == CityArt3D.material("surface"):
		if mi.mesh != null:
			mi.material_override = CityArt3D.material("dark")
		return
	if mi.material_override != null or mi.has_meta("lit_panes"):
		return
	var kept := {}
	for s in mi.mesh.get_surface_count():
		var mat := mi.get_active_material(s)
		var dark: Material = null
		if mat is ShaderMaterial and mat.shader != null and mat.shader.resource_path.ends_with("lantern_spill.gdshader"):
			dark = mat.duplicate()
			dark.set_shader_parameter("evening", 0.0)
		elif mat is BaseMaterial3D and (mat.emission_enabled or (mat.vertex_color_use_as_albedo and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED)):
			dark = StandardMaterial3D.new()
			dark.albedo_color = Color("2b2f3d")
		if dark != null:
			kept[s] = mi.get_surface_override_material(s)
			mi.set_surface_override_material(s, dark)
	if not kept.is_empty():
		mi.set_meta("lit_panes", kept)


## 낮이 오면 공성 피해를 원래대로 되돌리지 않는다(수리 규칙 미구현). 테스트용 초기화만 제공.
static func reset(node: Node) -> void:
	for key in [META_HP, META_MAX, META_BOUNDS, META_DOWN]:
		if node.has_meta(key):
			node.remove_meta(key)


## 건물을 옮긴 뒤 캐시된 외곽(bounds)을 지운다(뿌리와 그 아래 공성 대상 모두).
static func forget_bounds(root: Node) -> void:
	for node in [root] + root.find_children("*", "Node3D", true, false):
		if node.has_meta(META_BOUNDS):
			node.remove_meta(META_BOUNDS)


## ── 수리 (2026-11-05, 2026-11-17 손상 비례·부분 수리) ─────────────────
## 사용자 결정(2026-11-17): 수리비는 손상에 비례하고, 자원이 모자라면 가진 만큼만 고친다. 자동 회복은 없다.
## - 목재: 잃은 체력 비율 × REPAIR_WOOD. 조금 긁힌 건 거의 공짜.
## - 돌: 절반을 넘게 잃은 부분에만 (넘은 비율 × 2) × REPAIR_STONE.
## - 무너진(성문은 뚫린) 대상은 다시 세우는 비용 REBUILD_COST를 먼저 전부 내야 한다. 뚫리게 두면 크게 손해.
## 성문은 메인 방어선이라 더 비싸다(GATE_*).
const REPAIR_WOOD := 15
const REPAIR_STONE := 6
const REBUILD_COST := {"wood": 10, "stone": 5}
const GATE_REPAIR_WOOD := 40
const GATE_REPAIR_STONE := 20
const GATE_REBUILD_COST := {"wood": 40, "stone": 30}


static func hp_of(node: Node) -> int:
	return (node as Gate3D).current_hp if node is Gate3D else current_hp(node)


static func max_of(node: Node) -> int:
	return (node as Gate3D).max_hp if node is Gate3D else max_hp(node)


static func is_down(node: Node) -> bool:
	return (node as Gate3D).is_breached() if node is Gate3D else is_destroyed(node)


static func is_damaged(node: Node) -> bool:
	return node != null and is_instance_valid(node) and (is_down(node) or hp_of(node) < max_of(node))


## 다시 세우는 비용(무너진 대상만, 아니면 빈 사전).
static func rebuild_cost(node: Node) -> Dictionary:
	if not is_down(node):
		return {}
	if node.is_in_group(WALL_SEGMENT_GROUP):
		return (PALISADE_REBUILD if is_palisade(node) else STONE_WALL_REBUILD).duplicate()
	if node.is_in_group(TorchPost3D.GROUP):
		return TorchPost3D.REBUILD.duplicate()
	return (GATE_REBUILD_COST if node is Gate3D else REBUILD_COST).duplicate()


static func is_palisade(node: Node) -> bool:
	return str(node.get_meta("wall_style", "")) == PALISADE_STYLE


## 체력을 끝까지 채우는 비용(다시 세우는 비용 제외).
static func repair_cost(node: Node) -> Dictionary:
	var lost := 1.0 - float(hp_of(node)) / maxf(max_of(node), 1)
	if lost <= 0.0:
		return {}
	if node.is_in_group(WALL_SEGMENT_GROUP):
		var table: Dictionary = PALISADE_REPAIR if is_palisade(node) else STONE_WALL_REPAIR
		var wall_cost := {}
		for k in table:
			wall_cost[k] = maxi(1, int(ceil(lost * int(table[k]))))
		return wall_cost
	if node.is_in_group(TorchPost3D.GROUP):
		return {"wood": maxi(1, int(ceil(lost * TorchPost3D.REPAIR_WOOD)))}
	var wood := int(ceil(lost * (GATE_REPAIR_WOOD if node is Gate3D else REPAIR_WOOD)))
	var stone := int(ceil(maxf(0.0, lost - 0.5) * 2.0 * (GATE_REPAIR_STONE if node is Gate3D else REPAIR_STONE)))
	var cost := {"wood": maxi(1, wood)}
	if stone > 0:
		cost["stone"] = stone
	return cost


## 지금 자원으로 고칠 수 있는 정도. {possible, rebuild, cost(실제로 낼 것), hp(고친 뒤 체력), full}
static func repair_plan(node: Node) -> Dictionary:
	var plan := {"possible": false, "rebuild": {}, "cost": {}, "hp": 0, "full": false}
	if not is_damaged(node):
		return plan
	plan.hp = hp_of(node)
	var res := node.get_node_or_null("/root/VillageResources")
	if res == null:
		return plan
	var rebuild := rebuild_cost(node)
	for k in rebuild:
		if res.get_amount(k) < int(rebuild[k]):
			return plan
	var need := repair_cost(node)
	# 다시 세운 뒤에 남는 자원으로 고칠 수 있는 비율(자원별 최소).
	var frac := 1.0
	for k in need:
		var have: int = int(res.get_amount(k)) - int(rebuild.get(k, 0))
		frac = minf(frac, float(have) / float(need[k]))
	var lost := max_of(node) - hp_of(node)
	var heal := int(floor(lost * clampf(frac, 0.0, 1.0)))
	if heal == 0 and not rebuild.is_empty():
		return {"possible": true, "rebuild": rebuild, "cost": rebuild.duplicate(), "hp": 1, "full": false}
	if heal <= 0:
		return plan
	var pay := {}
	for k in rebuild:
		pay[k] = int(rebuild[k])
	var paid_frac := float(heal) / float(maxi(1, lost))
	for k in need:
		var c := mini(int(need[k]), int(ceil(int(need[k]) * paid_frac - 0.0001)))
		if c > 0:
			pay[k] = int(pay.get(k, 0)) + c
	plan.possible = true
	plan.rebuild = rebuild
	plan.cost = pay
	plan.hp = hp_of(node) + heal
	plan.full = plan.hp >= max_of(node)
	return plan


## 낮에 가진 자원만큼 고친다(부분 수리). 무너진 건물은 다시 서고 생산이 돌아간다. 성문은 다시 닫힌다.
static func repair(node: Node3D) -> bool:
	var plan := repair_plan(node)
	if not plan.possible:
		return false
	var res := node.get_node("/root/VillageResources")
	var result: Dictionary = res.apply_transaction(plan.cost, {}, "", _restore_paid.bind(node, int(plan.hp)))
	return bool(result.ok)


static func _restore_paid(node: Node3D, hp: int) -> bool:
	if node is Gate3D:
		(node as Gate3D).restore(hp)
		return true
	if node is Wall3D:
		(node as Wall3D).restore(hp)
		return true
	if node.has_meta("siege_scale_y"):
		node.scale.y = float(node.get_meta("siege_scale_y"))
		node.remove_meta("siege_scale_y")
	node.set_meta(META_HP, hp)
	node.set_meta(META_DOWN, false)
	dim_lights(node, false)
	if node.is_in_group(WALL_SEGMENT_GROUP):
		set_wall_solid(node, true)
	if node.has_method("set_visual_integrity"):
		node.set_visual_integrity(float(hp) / maxf(max_hp(node), 1))
	if node.is_in_group(WALL_SEGMENT_GROUP):
		TownWall3D.show_damage(node, float(hp) / maxf(max_hp(node), 1))
	return true


## 목책인가(강화·돌 성벽으로 업그레이드할 수 있는 구간).
static func can_upgrade_wall(node: Node) -> bool:
	return node != null and is_instance_valid(node) and node.is_in_group(WALL_SEGMENT_GROUP) and is_palisade(node)


static func can_reinforce(node: Node) -> bool:
	return can_upgrade_wall(node) and not node.get_meta(META_REINFORCED, false)


static func _cost_block(node: Node, cost: Dictionary) -> String:
	var res := node.get_node_or_null("/root/VillageResources")
	for k in cost:
		if res == null or res.get_amount(k) < int(cost[k]):
			return "자원 부족"
	return ""


static func _pay(node: Node, cost: Dictionary) -> void:
	var res := node.get_node("/root/VillageResources")
	for k in cost:
		res.spend(k, int(cost[k]))


## 강화 목책(건축 길드 Lv.2)을 막는 이유("" = 가능).
static func reinforce_block(node: Node) -> String:
	if not can_reinforce(node):
		return "업그레이드 불가"
	if is_destroyed(node):
		return "먼저 다시 세우세요"
	var locked := EngineerWorks3D.reinforce_block(node.get_tree())
	if locked != "":
		return locked
	return _cost_block(node, REINFORCE_COST)


## 목책 → 강화 목책. 최대 체력 200 → 300, 늘어난 만큼 현재 체력도 오른다.
static func reinforce_wall(node: Node3D) -> bool:
	if reinforce_block(node) != "":
		return false
	_pay(node, REINFORCE_COST)
	var hp := current_hp(node)
	var old_max := max_hp(node)
	node.set_meta(META_REINFORCED, true)
	node.set_meta(META_MAX, REINFORCED_WALL_HP)
	node.set_meta(META_HP, hp + (REINFORCED_WALL_HP - old_max))
	TownWall3D.mark_reinforced(node as StaticBody3D)
	return true


## 돌 성벽으로 올리기(건축 길드 Lv.3 + 채석장 광부)를 막는 이유("" = 가능).
static func wall_upgrade_block(node: Node) -> String:
	if not can_upgrade_wall(node):
		return "업그레이드 불가"
	if is_destroyed(node):
		return "먼저 다시 세우세요"
	var locked := EngineerWorks3D.stone_block(node.get_tree())
	if locked != "":
		return locked
	return _cost_block(node, WALL_UPGRADE_COST)


## 목책(강화 포함) → 돌 성벽. 최대 체력이 기본 성벽과 같아지고, 늘어난 만큼 현재 체력도 오른다(입은 피해는 남는다).
static func upgrade_wall(node: Node3D) -> bool:
	if wall_upgrade_block(node) != "":
		return false
	_pay(node, WALL_UPGRADE_COST)
	var hp := current_hp(node)
	var old_max := max_hp(node)
	TownWall3D.restyle_segment(node as StaticBody3D, STONE_STYLE)
	if node.has_meta(META_REINFORCED):
		node.remove_meta(META_REINFORCED)
	node.set_meta(META_MAX, WALL_SEGMENT_HP)
	node.set_meta(META_HP, hp + (WALL_SEGMENT_HP - old_max))
	NavigationPolicy3D.request_rebuild_debounced(node.get_tree())
	return true


## 무너진 성벽 구간은 충돌을 빼서 지나갈 수 있게 하고(길찾기 다시 굽기), 수리하면 되돌린다.
static func set_wall_solid(node: Node3D, solid: bool) -> void:
	if not solid:
		var kept: Array = node.get_meta("wall_shapes", [])
		for child in node.get_children():
			if child is CollisionShape3D:
				kept.append([(child as CollisionShape3D).shape, (child as CollisionShape3D).transform])
				node.remove_child(child)
				child.queue_free()
		node.set_meta("wall_shapes", kept)
	elif node.has_meta("wall_shapes"):
		for entry in node.get_meta("wall_shapes"):
			var cs := CollisionShape3D.new()
			cs.shape = entry[0]
			cs.transform = entry[1]
			node.add_child(cs)
		node.remove_meta("wall_shapes")
	if node.is_inside_tree():
		NavigationPolicy3D.request_rebuild_debounced(node.get_tree())
