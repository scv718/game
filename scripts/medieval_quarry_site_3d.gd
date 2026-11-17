extends Node3D

# 2026-11-09 v3: 집과 같은 Blender 키트(상자·돌 줄눈)로 만든 계단식 채석장. D:/game-art/pipeline/build_quarry_pit.py
const ART := preload("res://assets/production/quarry/quarry_pit.glb")


func _ready() -> void:
	# 2026-11-13: 입구가 서쪽(저택과 같은 방향)을 보게 돌린다. 모델 앞(+Z)이 -X로 간다.
	rotation.y = -PI / 2.0
	var model := ART.instantiate() as Node3D
	BuildingDressing3D._toon_no_shadow(model)
	add_child(model)
	_ground_grass(model)
	var blockers := StaticBody3D.new()
	blockers.name = "QuarryObstacles"
	blockers.collision_layer = CollisionLayers3D.BUILDING
	blockers.collision_mask = 0
	add_child(blockers)
	# 계단 테라스와 바깥 풀 둔덕 모두 지형 충돌을 만든다(그림자는 끔: 둔덕 뒤로 띠 모양 그늘이 생김).
	for part in ["Terraces_Mesh", "Berm"]:
		var mesh_node := model.find_child(part, true, false) as MeshInstance3D
		if mesh_node == null:
			continue
		var rock_shape := mesh_node.mesh.create_trimesh_shape()
		if rock_shape != null:
			rock_shape.backface_collision = true
			var collider := CollisionShape3D.new()
			collider.name = "Terrain_" + part
			collider.shape = rock_shape
			collider.transform = blockers.global_transform.affine_inverse() * mesh_node.global_transform
			blockers.add_child(collider)
	_add_box(blockers, "PalletW", Vector3(-6.0, 0.9, 9.5), Vector3(3.4, 1.8, 2.4))
	_add_box(blockers, "PalletC", Vector3(-1.6, 0.7, 10.4), Vector3(3.4, 1.4, 2.4))
	_add_box(blockers, "PalletE", Vector3(8.0, 0.7, 3.0), Vector3(3.4, 1.4, 2.4))
	_add_box(blockers, "Shed", Vector3(8.6, 1.5, 9.0), Vector3(5.2, 3.0, 3.6))
	_add_box(blockers, "Cart", Vector3(-7.0, 0.8, 15.5), Vector3(2.4, 1.6, 3.4))
	_add_box(blockers, "HalfCutBlocks", Vector3(-2.5, 0.4, -5.5), Vector3(7.2, 0.8, 2.8))
	_add_access_road()


func _add_box(body: StaticBody3D, label: String, at: Vector3, dimensions: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = dimensions
	var collider := CollisionShape3D.new()
	collider.name = label
	collider.position = at
	collider.shape = shape
	body.add_child(collider)


func _add_access_road() -> void:
	var ground := get_parent().get_node_or_null("GroundTiles3D") as GroundTiles3D
	if ground == null:
		return
	# 월드 기준 좌표(노드 회전과 무관): 서쪽 입구 → 북서쪽 길
	var road := PackedVector2Array([
		Vector2(-15, -5), Vector2(-30, -8), Vector2(-38, -22), Vector2(-31.7, -39.05),
	])
	var origin := Vector2(global_position.x, global_position.z)
	ground.set_quarry_floor(origin)
	for i in range(road.size() - 1):
		ground.add_road(origin + road[i], origin + road[i + 1], 1.95, false)


## 둔덕·테두리 풀 면은 단색이면 지면과 따로 놀아서 지면과 같은 풀 그림(월드 좌표 UV)으로 덮는다.
const GRASS_SHADER := """
shader_type spatial;
render_mode specular_disabled;
uniform sampler2D tex_grass : source_color, filter_nearest, repeat_enable;
uniform float tex_units = 4.0;
uniform vec3 grass_tint;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 xz = wp.xz;
	vec2 cell = floor(xz / tex_units);
	vec2 f = fract(xz / tex_units);
	float h = fract(sin(dot(cell, vec2(41.3, 289.1))) * 15731.7);
	if (h > 0.5) f.x = 1.0 - f.x;
	if (fract(h * 7.0) > 0.5) f.y = 1.0 - f.y;
	ALBEDO = texture(tex_grass, f).rgb * grass_tint * 0.98;
	ROUGHNESS = 1.0;
	// 둔덕 모서리 부채꼴 면의 명암 줄무늬를 없애려고 법선을 지면과 같은 위쪽으로 둔다(지면과 똑같이 보이게).
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 1.0));
}
"""


func _ground_grass(node: Node) -> void:
	var shader := Shader.new()
	shader.code = GRASS_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tex_grass", load(GroundTiles3D.GROUND_TEXTURES["tex_grass"]))
	mat.set_shader_parameter("tex_units", GroundTiles3D.TEXTURE_UNITS)
	mat.set_shader_parameter("grass_tint", GroundTiles3D.GRASS_TINT)
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var base := m.surface_get_material(s)
			if base != null and base.resource_name.begins_with("pal_quarry_grass"):
				(mi as MeshInstance3D).set_surface_override_material(s, mat)


# ── 채석장 = 누르는 시설(2026-11-13 사용자 결정) ─────────────────────
# 광산 건물을 따로 짓지 않는다. 채석장에 보이지 않는 작업장(Quarry3D)이 처음부터 붙어 있고,
# 채석장을 누르면 뜨는 창에서 광부를 고용하고 단계를 올린다.
const WORKPLACE_SCENE := preload("res://scenes/quarry_3d.tscn")
const LEVEL_WORKERS := [2, 4, 6]
const UPGRADE_COSTS := [{"wood": 30, "stone": 20}, {"wood": 60, "stone": 50}]
const HIRE_COST := {"gold": 20}
const META_LEVEL := "site_level"
const RES_NAMES := {"wood": "목재", "stone": "석재", "gold": "골드"}


static func make_workplace(parent: Node3D, deposit: Node3D) -> Quarry3D:
	var q := WORKPLACE_SCENE.instantiate() as Quarry3D
	q.name = "SiteQuarry"
	q.set_meta("site_quarry", true)
	q.set_meta("work_site", "quarry")
	q.set_meta(META_LEVEL, 1)
	q.position = deposit.position
	q.collision_layer = 0
	parent.add_child(q)
	# 적의 공격 대상·저장 대상(지은 건물)에서 뺀다. 저장은 save_game_3d가 따로 챙긴다.
	q.remove_from_group("buildings_3d")
	q.add_to_group("site_quarry_3d")
	q.add_to_group("work_sites_3d")
	(q.get_node("CollisionShape3D") as CollisionShape3D).disabled = true
	q.max_workers = LEVEL_WORKERS[0]
	# 작업 지점: 바닥 가운데 광맥 둘레. 서쪽 입구로 드나든다.
	var spots := {"MiningPoint": Vector3(0, 0, 3.5), "WorkPoint": Vector3(-3.5, 0, 3.0), "WorkPoint2": Vector3(-4.0, 0, -3.0),
		"WorkPoint3": Vector3(3.5, 0, 3.5), "WorkPoint4": Vector3(-1.0, 0, -4.5), "WorkPoint5": Vector3(-6.5, 0, 0.5),
		"WorkPoint6": Vector3(0.5, 0, 5.5), "SpawnPoint": Vector3(-17.0, 0, 0.0)}
	for label in spots:
		var m := q.get_node_or_null(label) as Marker3D
		if m == null:
			m = Marker3D.new()
			m.name = label
			q.add_child(m)
		m.position = spots[label]
	# 채석장 어디를 눌러도 선택되게 누르는 범위를 채석장 크기로 넓힌다.
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 10.0, 48.0)
	var area_shape := q.get_node("Interact/CollisionShape3D") as CollisionShape3D
	area_shape.shape = box
	area_shape.position = Vector3(1.0, 4.0, 0.0)
	(q.get_node("Interact") as Interactable3D).prompt = "채석장 · 광부 고용과 업그레이드"
	if deposit.has_method("occupy") and deposit.occupy(q):
		q.bind_deposit(deposit)
	return q


static func level_of(q: Node) -> int:
	return clampi(int(q.get_meta(META_LEVEL, 1)), 1, LEVEL_WORKERS.size())


static func set_level(q: Workplace3D, level: int) -> void:
	level = clampi(level, 1, LEVEL_WORKERS.size())
	q.set_meta(META_LEVEL, level)
	q.max_workers = LEVEL_WORKERS[level - 1]
	q.workers_changed.emit(q.get_filled_slots(), q.get_slot_capacity())


static func miners_of(q: Workplace3D) -> Array:
	return q.get_node("/root/WorkerRoster").get_workers_for_workplace(q)


static func _short(q: Node, cost: Dictionary) -> String:
	var res := q.get_node("/root/VillageResources")
	for id in cost:
		if res.get_amount(id) < int(cost[id]):
			return "%s 부족" % RES_NAMES.get(id, id)
	return ""


static func _is_day(q: Node) -> bool:
	var time := q.get_node("/root/GameTime")
	return time.get_phase() == time.Phase.DAY


## 시설 종류별 표시 이름·일꾼(2026-11-15: 벌목장도 같은 방식으로 운영)
const SITE_INFO := {
	"quarry": {"title": "채석장", "worker": "광부", "job": WorkerData.Job.MINER, "prefix": "site_miner"},
	"lumber": {"title": "벌목장", "worker": "벌목꾼", "job": WorkerData.Job.LUMBERJACK, "prefix": "site_lumberjack"},
}


static func info_of(q: Node) -> Dictionary:
	return SITE_INFO.get(str(q.get_meta("work_site", "quarry")), SITE_INFO["quarry"])


## 민가 여유: 민가 1채당 2명을 시설 일꾼·감시탑 병사가 먼저 쓰고, 부대 일반병은 남는 자리로 모인다(2026-11-17).
static func spare_housing(q: Node) -> int:
	var tree := q.get_tree()
	return SquadCapacity.soldier_cap(tree) - WatchTower3D.total_soldiers(tree)


## 일꾼을 고용할 수 없으면 이유, 할 수 있으면 "".
static func hire_block_reason(q: Workplace3D) -> String:
	if not _is_day(q):
		return "낮에만 고용"
	if miners_of(q).size() >= q.get_slot_capacity():
		return "자리가 없음 (업그레이드로 늘림)"
	if spare_housing(q) <= 0:
		return "민가가 부족합니다 (민가 1채당 %d명)" % SquadCapacity.SOLDIERS_PER_HOUSE
	return _short(q, HIRE_COST)


static func hire(q: Workplace3D) -> bool:
	if hire_block_reason(q) != "":
		return false
	var info := info_of(q)
	var roster := q.get_node("/root/WorkerRoster")
	var n := 1
	while roster.get_worker("%s_%d" % [info.prefix, n]) != null:
		n += 1
	var worker := WorkerData.new("%s_%d" % [info.prefix, n], "%s %d" % [info.worker, n], info.job)
	if not roster.add_worker(worker):
		return false
	if not roster.assign(worker, q):
		roster.remove_worker(worker)
		return false
	var res := q.get_node("/root/VillageResources")
	for id in HIRE_COST:
		res.spend(id, int(HIRE_COST[id]))
	return true


static func dismiss(q: Workplace3D, worker: WorkerData) -> bool:
	return q.get_node("/root/WorkerRoster").remove_worker(worker)


static func next_cost(q: Node) -> Dictionary:
	var level := level_of(q)
	return UPGRADE_COSTS[level - 1] if level < LEVEL_WORKERS.size() else {}


static func upgrade_block_reason(q: Node) -> String:
	var cost := next_cost(q)
	if cost.is_empty():
		return "최고 단계"
	if not _is_day(q):
		return "낮에만 업그레이드"
	return _short(q, cost)


static func upgrade(q: Workplace3D) -> bool:
	if upgrade_block_reason(q) != "":
		return false
	var res := q.get_node("/root/VillageResources")
	var cost := next_cost(q)
	for id in cost:
		res.spend(id, int(cost[id]))
	set_level(q, level_of(q) + 1)
	return true


## 저장·불러오기용: 종류("quarry"/"lumber")로 시설을 찾는다.
static func find_site(tree: SceneTree, kind: String) -> Workplace3D:
	for n in tree.get_nodes_in_group("work_sites_3d"):
		if str(n.get_meta("work_site", "")) == kind:
			return n as Workplace3D
	return null
