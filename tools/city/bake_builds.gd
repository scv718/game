extends SceneTree
## 성 밖에 짓는 건물(감시탑·마력탑·농장·벌목장·바리스타·작은 성벽·작은 성문)과 부서진 단계를 도시 재질(shaders/city/surface.gdshader)로 다시 굽는다(개발 도구).
## 모양은 그대로다.  godot --path . -s res://tools/city/bake_builds.gd
## 첫 표면은 도시 셰이더, 둘째 표면(있으면)은 마법 빛이다. 표면 이름이나 꼭짓점 색으로 나무·돌·석판·쇠·천을 가르고, UV2.x에 재질 번호, UV에 미터 단위 자리를 적는다.

const OUT := "res://assets/production/twin_city/builds.res"
const A := "res://assets/production/"
## 이름 → [배율, 원본들]
const BUILDS := {
	"watchtower_100": [1.3, "westmarch/lookout.res"],
	"watchtower_70": [1.3, "damage_states/watchtower_70.glb", "capital/sentry70.res"],
	"watchtower_30": [1.3, "damage_states/watchtower_30.glb", "capital/sentry30.res"],
	"watchtower_0": [1.3, "damage_states/watchtower_0.glb", "capital/sentry0.res"],
	"mage_tower_100": [1.3, "damage_states/mage_tower_100.glb"],
	"mage_tower_70": [1.3, "damage_states/mage_tower_70.glb"],
	"mage_tower_30": [1.3, "damage_states/mage_tower_30.glb"],
	"mage_tower_0": [1.3, "damage_states/mage_tower_0.glb"],
	"farm_100": [1.0, "lowpoly_services/farm.glb"],
	"farm_70": [1.0, "damage_states/farm_70.glb"],
	"farm_30": [1.0, "damage_states/farm_30.glb"],
	"farm_0": [1.0, "damage_states/farm_0.glb"],
	"lumberyard_100": [1.0, "lowpoly_services/lumberyard.glb"],
	"lumberyard_70": [1.0, "damage_states/lumberyard_70.glb"],
	"lumberyard_30": [1.0, "damage_states/lumberyard_30.glb"],
	"lumberyard_0": [1.0, "damage_states/lumberyard_0.glb"],
	"wall_100": [1.0, "damage_states/wall_100.glb"],
	"wall_70": [1.0, "damage_states/wall_70.glb"],
	"wall_30": [1.0, "damage_states/wall_30.glb"],
	"wall_0": [1.0, "damage_states/wall_0.glb"],
	"gate_100": [1.0, "damage_states/gate_100.glb"],
	"gate_70": [1.0, "damage_states/gate_70.glb"],
	"gate_30": [1.0, "damage_states/gate_30.glb"],
	"gate_0": [1.0, "damage_states/gate_0.glb"],
	"ballista_100": [2.0, "lowpoly_walls/ballista.glb"],
}
## 도시 모델의 평균 색(선형)
const STONE := Color(0.25, 0.231, 0.192)
const WOOD := Color(0.1, 0.064, 0.04)
const SLATE := Color(0.13, 0.148, 0.164)
const IRON := Color(0.052, 0.053, 0.048)
const CLOTH := Color(0.024, 0.039, 0.09)
const GLOW := Color(1.0, 0.745, 0.443)
const LINEN := Color(0.3, 0.267, 0.203)
const SHAKE := Color(0.21, 0.158, 0.094)
const EARTH := Color(0.1, 0.075, 0.05)
## 표면 이름 → [재질 번호, 색, 밝기]
const NAMED := {
	"pal_stone": [1, STONE, 1.0], "pal_stone_dark": [1, STONE, 0.7], "pal_stone_light": [1, STONE, 1.2],
	"pal_mortar": [1, STONE, 0.5], "pal_rock_dark": [1, STONE, 0.6],
	"pal_wood": [2, WOOD, 1.0], "pal_wood_mid": [2, WOOD, 0.9], "pal_wood_dark": [2, WOOD, 0.7], "pal_wood_light": [2, WOOD, 1.35],
	"pal_roof_slate": [4, SLATE, 1.0], "pal_roof_slate_dark": [15, SLATE, 0.75],
	"pal_iron": [5, IRON, 1.0], "pal_steel_dark": [5, IRON, 1.2], "pal_steel": [5, IRON, 2.0],
	"pal_cloth_red": [12, CLOTH, 1.0], "pal_cloth_blue": [12, CLOTH, 1.0], "pal_cloth_dark": [12, LINEN, 0.45], "pal_cloth_white": [12, LINEN, 1.0],
	"pal_fire": [8, GLOW, 1.0], "pal_gold": [47, Color(0.15, 0.1, 0.06), 1.0], "pal_potion_blue": [MAGIC, Color.WHITE, 1.0],
	"Slate_0": [1, STONE, 1.0], "Slate_1": [1, STONE, 0.85], "Slate_2": [1, STONE, 1.12], "Slate_3": [1, STONE, 0.95],
	"Gate oak": [2, WOOD, 1.1], "Gate iron": [5, IRON, 1.2],
	"Splintered oak": [2, WOOD, 1.1], "Weathered slate": [15, SLATE, 0.9],
	"pal_barn_red": [23, WOOD, 1.1], "pal_barn_red_dark": [2, WOOD, 0.75], "pal_leather": [2, WOOD, 0.9], "pal_roof_ochre_dark": [2, WOOD, 0.9],
	"pal_hay": [10, Color(0.26, 0.185, 0.085), 1.0], "pal_wheat": [10, Color(0.26, 0.19, 0.09), 1.0], "pal_dirt_dark": [12, EARTH, 1.0],
	"pal_produce_orange": [12, Color(0.21, 0.105, 0.04), 1.0], "pal_leaf_bright": [9, Color(0.1, 0.125, 0.053), 1.7],
}
## 표면 이름이 이것이면 둘째 표면(가라앉힌 하늘빛)으로 간다.
const MAGIC := -1
## 배율
var _scale := 1.0
var _roof := false
var _has_magic := false


func _initialize() -> void:
	var lib := MeshLibrary.new()
	for item in BUILDS:
		var st := SurfaceTool.new()
		var magic := SurfaceTool.new()
		for tool in [st, magic]:
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_scale = BUILDS[item][0]
		_has_magic = false
		_roof = item.begins_with("farm")
		for path in BUILDS[item].slice(1):
			var source: Resource = load(A + path)
			if source is PackedScene:
				var root := (source as PackedScene).instantiate()
				for mi in root.find_children("*", "MeshInstance3D", true, false):
					var at := Transform3D.IDENTITY
					var n: Node = mi
					while n is Node3D:
						at = (n as Node3D).transform * at
						n = n.get_parent()
					_add(st, magic, mi.mesh, at)
				root.free()
			else:
				_add(st, magic, source, Transform3D.IDENTITY)
		st.index()
		var mesh := st.commit()
		if _has_magic:
			magic.index()
			magic.commit(mesh)
			mesh.surface_set_material(1, _light())
		var id := lib.get_last_unused_item_id()
		lib.create_item(id)
		lib.set_item_name(id, item)
		lib.set_item_mesh(id, mesh)
		print("BUILD ", item, " ", mesh.get_aabb(), " surfaces ", mesh.get_surface_count())
	print("BAKE ", ResourceSaver.save(lib, OUT, ResourceSaver.FLAG_COMPRESS))
	quit()


func _light() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.33, 0.45)
	m.emission_enabled = true
	m.emission = Color(0.22, 0.4, 0.58)
	m.emission_energy_multiplier = 0.55
	return m


func _add(st: SurfaceTool, magic: SurfaceTool, mesh: Mesh, at: Transform3D) -> void:
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in v.size():
			v[i] = at * v[i]
			n[i] = (at.basis * n[i]).normalized()
		var tint = arrays[Mesh.ARRAY_COLOR]
		var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		var skin: Array = NAMED.get(mesh.surface_get_material(s).resource_name, [])
		assert(not skin.is_empty() or tint != null, "모르는 표면 " + mesh.surface_get_material(s).resource_name)
		for i in range(0, order.size(), 3):
			var tri := [order[i], order[i + 1], order[i + 2]]
			var look := skin if not skin.is_empty() else _by_color(tint[tri[0]], mesh.get_surface_count() > 1 and s == mesh.get_surface_count() - 1)
			if _roof and look[1] == WOOD and look[0] == 2 and minf(v[tri[0]].y, minf(v[tri[1]].y, v[tri[2]].y)) > 3.6 and v[tri[0]].x < 2.35 and v[tri[0]].z < 1.7:
				look = [40, SHAKE, look[2]]   # 헛간 지붕널
			_has_magic = _has_magic or look[0] == MAGIC
			var out := magic if look[0] == MAGIC else st
			var axes := _axes(v[tri[0]], v[tri[1]], v[tri[2]], n[tri[0]], look[0] == 2)
			for k in tri:
				out.set_normal(n[k])
				out.set_color(Color(look[1].r * look[2], look[1].g * look[2], look[1].b * look[2]))
				out.set_uv(Vector2(v[k].dot(axes[0]), v[k].dot(axes[1])) * _scale)
				out.set_uv2(Vector2(look[0], 1.0))
				out.add_vertex(v[k])



## 덧댄 조각의 꼭짓점 색(sRGB)으로 재질을 고른다. 등불은 마지막 표면이다.
func _by_color(c: Color, lantern: bool) -> Array:
	if lantern:
		return [8, GLOW, 1.0]
	var l := c.srgb_to_linear().get_luminance()
	if c.r > 0.9 and c.g > 0.6:
		return [5, IRON, 1.6]   # 놋쇠 못·띠
	if c.r > 0.5 and c.g < 0.2:
		return [12, CLOTH, 1.0]
	if c.b > c.r * 1.35:
		return [15, SLATE, clampf(l / 0.06, 0.6, 1.35)]
	if c.r - c.b > 0.08:
		return [2, WOOD, clampf(l / 0.13, 0.6, 1.5)]
	return [1, STONE, clampf(l / 0.24, 0.45, 1.25)]


## 면 위의 두 축. 나무는 첫 축이 가장 긴 변(결 방향), 나머지는 수평·경사 방향이다.
func _axes(a: Vector3, b: Vector3, c: Vector3, n: Vector3, grain: bool) -> Array:
	var u := Vector3.UP.cross(n)
	if u.length() < 0.2:
		u = Vector3.RIGHT
	if grain:
		var edges := [b - a, c - b, a - c]
		edges.sort_custom(func(p, q): return p.length() > q.length())
		u = edges[1]   # 가장 긴 것은 대각선이다
	u = u.normalized()
	return [u, n.cross(u).normalized()]
