extends RefCounted
## 공유 메시와 원본 재질에는 쓰지 않는다. 피격과 방어는 인물별 재질에만 적용한다.
const SURFACE := preload("res://shaders/field_finish.gdshader")
const GRAIN := preload("res://shaders/field_surfaces/grain.res")
const LAYERS := "res://shaders/field_surfaces/"

# 란의 겨울옷은 타일 무늬와 단색 부품으로 나뉜다. 같은 UV를 쓰는 부품의 바탕색과 재질.
# x는 스웨이드·가죽, y는 강철. 머리 화폭과 무기에는 쓰지 않는다.
const COAT := {
	"Black | edge binding": ["2f2b2b", 0.83, 0.0],
	"Black | horn buttons": ["3b3431", 0.45, 0.18],
	"Black | leather straps and gloves": ["352b26", 1.0, 0.0],
	"Button | black thread": ["211e20", 0.0, 0.0],
	"Charcoal | brushed wool": ["29282b", 0.0, 0.0],
	"Charcoal | coat lining": ["1b1a1d", 0.0, 0.0],
	"Charcoal | welt and topstitch": ["302e30", 0.0, 0.0],
	"Chestnut | boot stitching": ["886149", 0.9, 0.0],
	"Chestnut | suede": ["693b26", 0.93, 0.0],
	"Graphite | leggings": ["29272a", 0.0, 0.0],
	"Gum | midsole": ["533427", 0.82, 0.0],
	"Gum | outsole": ["322722", 0.7, 0.0],
	"Gunmetal | brushed hardware": ["746d64", 0.0, 1.0],
	"Oat | shearling": ["a68864", 0.0, 0.0],
}
# 몸체 원색과 가장 가까운 두 영역만 보정한다. 각 쌍은 입력색과 보정량이며 255 단위를 쓴다.
# 머리와 옷은 기존 레이어로 나눈다. 무기와 얼굴은 이 표를 쓰지 않는다.
const PALETTE := {
	"navy_musketeer": [Vector3.ZERO, Vector3.ZERO, Vector3(39, 38, 38), Vector3(-3, -3, 1)],  # 란
	"fortress_guardian": [Vector3(138, 149, 167), Vector3(-7, 0, 10), Vector3.ZERO, Vector3.ZERO],  # 하준
	"shadow_neb": [Vector3(44, 43, 50), Vector3(-12, -10, 4), Vector3(52, 50, 60), Vector3(-7, -5, 6)],  # 네브
	"eclipse_noxia": [Vector3.ZERO, Vector3.ZERO, Vector3(70, 54, 78), Vector3(-2, -3, 9)],  # 녹시아
	"temple_healer": [Vector3(188, 200, 172), Vector3(-8, 0, 4), Vector3.ZERO, Vector3.ZERO],  # 유나
	"feather_orbin": [Vector3(53, 71, 52), Vector3(-9, 4, -4), Vector3.ZERO, Vector3.ZERO],  # 오르빈
	"m3_knight": [Vector3(51, 70, 52), Vector3(-28, -2, -18), Vector3(188, 191, 200), Vector3(-4, 4, 15)],  # 세릭
	"f2_wanderer": [Vector3.ZERO, Vector3.ZERO, Vector3(58, 55, 61), Vector3(-13, -5, 13)],  # 리아
	"rune_artificer": [Vector3(57, 57, 62), Vector3(-6, -2, 6), Vector3.ZERO, Vector3.ZERO],  # 테오
	"iron_vanguard": [Vector3(49, 71, 75), Vector3(-62, -15, -2), Vector3.ZERO, Vector3.ZERO],  # 칼렌
	"night_courier": [Vector3(58, 61, 79), Vector3(-18, -12, 2), Vector3(66, 67, 75), Vector3(-7, -2, 6)],  # 다온
	"shortwand_elven_mage": [Vector3(115, 107, 65), Vector3(0, 10, 0), Vector3.ZERO, Vector3.ZERO],  # 제나
	"dusk_cartographer": [Vector3(103, 125, 83), Vector3(-13, 1, -3), Vector3(34, 104, 107), Vector3(-41, 7, 13)],  # 노엘
	"battle_medic": [Vector3.ZERO, Vector3.ZERO, Vector3(67, 66, 71), Vector3(-6, -2, 5)],  # 하람
	"dagger_shadow_scout": [Vector3(65, 65, 71), Vector3(-7, -4, 5), Vector3(54, 52, 57), Vector3(-7, -5, 3)],  # 루카
	"grove_herbalist": [Vector3(105, 120, 71), Vector3(-12, 6, 0), Vector3.ZERO, Vector3.ZERO],  # 에린
	"moon_selene": [Vector3(91, 68, 104), Vector3(0, -4, 10), Vector3(212, 212, 234), Vector3(-1, 5, 17)],  # 셀레나
	"s2_tempest_witch": [Vector3(216, 206, 231), Vector3(0, 4, 20), Vector3(208, 187, 228), Vector3(-6, 8, 22)],  # 모라
	"w2_spark_girl": [Vector3(66, 74, 115), Vector3(-15, -6, 14), Vector3(225, 221, 230), Vector3(0, 3, 7)],  # 피오
	"greatstaff_mage": [Vector3(110, 52, 81), Vector3(0, -10, 14), Vector3(59, 74, 111), Vector3(-10, 0, 16)],  # 아린
	"immortal_knight": [Vector3(139, 142, 159), Vector3(-4, -1, 12), Vector3.ZERO, Vector3.ZERO],  # 발테르
	"kardin_blade": [Vector3(42, 42, 50), Vector3(-14, -14, 0), Vector3(49, 50, 57), Vector3(-8, -6, 4)],  # 카르딘
	"shield_bulwark": [Vector3(88, 97, 111), Vector3(-6, 0, 12), Vector3.ZERO, Vector3.ZERO],  # 바르크
	"crimson_berserker": [Vector3(126, 49, 60), Vector3(-3, -15, 0), Vector3(163, 47, 65), Vector3(2, -18, -2)],  # 레온
	"mountain_warder": [Vector3(81, 115, 97), Vector3(-29, 9, -5), Vector3(48, 48, 52), Vector3(-6, -3, 5)],  # 도윤
	"mothbound_scholar": [Vector3(161, 175, 200), Vector3(-9, 6, 25), Vector3(139, 130, 151), Vector3(-1, 4, 17)],  # 미렐
	"polearm_lancer": [Vector3(39, 75, 82), Vector3(-18, 7, 15), Vector3.ZERO, Vector3.ZERO],  # 로웬
	"crossbow_ranger": [Vector3(93, 109, 121), Vector3(-11, 6, 15), Vector3(95, 112, 126), Vector3(-6, 1, 12)],  # 세오
	"rose_sash_duelist": [Vector3(121, 59, 73), Vector3(3, -2, 13), Vector3(206, 100, 110), Vector3(2, -4, 6)],  # 시아
	"rustcloak_swordsman": [Vector3(81, 113, 108), Vector3(-15, 5, 6), Vector3(102, 51, 48), Vector3(3, -3, 0)],  # 카일
	"m1_bastard": [Vector3(59, 67, 99), Vector3(-15, -6, 12), Vector3.ZERO, Vector3.ZERO],  # 루드
	"f1_tsundere": [Vector3(162, 43, 40), Vector3(4, -12, -11), Vector3(171, 46, 69), Vector3(4, -12, 0)],  # 레나
}
# 손잡이 끝까지의 로컬 +Y 거리. 두 칼날의 날 선에만 낮 반사를 준다.
const BLADE_ROOT := {"neb_right": 0.084, "neb_left": 0.084, "luka_right": 0.101, "luka_left": 0.101}
static var _invisible: ShaderMaterial
# 일반병은 피격 시 독립 오버레이를 쓴다. 몸·장비 7종은 같은 표면을 공유해
# 전사·발사 직후 렌더러가 재질을 읽을 때도 유지한다. 망령은 자체 재질로 교체한다.
static var _militia: Dictionary[String, ShaderMaterial] = {}
static var _yard: Dictionary[String, ShaderMaterial] = {}


static func _scene_path(mesh: MeshInstance3D) -> String:
	var node: Node = mesh
	while node:
		if node.scene_file_path.ends_with(".glb"):
			return node.scene_file_path
		node = node.get_parent()
	return mesh.mesh.resource_path.get_slice("::", 0)


static func dress(root: Node3D) -> void:
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		paint(part)


static func paint(mi: MeshInstance3D, indoor := false, line: ShaderMaterial = null) -> Array[ShaderMaterial]:
	var mats: Array[ShaderMaterial] = []
	if mi.mesh == null:
		return mats
	var path := _scene_path(mi)
	var key := path.get_file().get_basename()
	var squad := path.begins_with("res://assets/production/village_people/militia_") and line == null and mi.mesh.get_surface_count() == 1
	var pool := _yard if indoor else _militia
	var weapon := path.contains("/weapons/") or key.begins_with("militia_spear_") or key.begins_with("militia_archer_") or key.begins_with("WK0") or key.begins_with("HG0")
	for index in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(index) as StandardMaterial3D
		if src == null:
			continue
		if squad and pool.has(path):
			mi.set_surface_override_material(index, pool[path])
			mats.append(pool[path])
			continue
		var label := src.resource_name
		# 일꾼의 반전된 외곽선 표면만 그리지 않는다. 원래 스킨과 표면 순서를 유지한다.
		if label.ends_with("_ink"):
			if _invisible == null:
				_invisible = ShaderMaterial.new()
				_invisible.shader = Shader.new()
				_invisible.shader.code = "shader_type spatial; render_mode unshaded; void fragment(){discard;}"
			mi.set_surface_override_material(index, _invisible)
			continue
		var mat := ShaderMaterial.new()
		mat.shader = SURFACE
		mat.set_shader_parameter("tex", src.albedo_texture)
		mat.set_shader_parameter("tint", src.albedo_color)
		mat.set_shader_parameter("grain", GRAIN)
		mat.set_shader_parameter("indoor", indoor)
		if not weapon and PALETTE.has(key) and label not in COAT:
			var shades: Array = PALETTE[key]
			mat.set_shader_parameter("cloth_key", shades[0] / 255.0)
			mat.set_shader_parameter("cloth_shift", shades[1] / 255.0)
			mat.set_shader_parameter("hair_key", shades[2] / 255.0)
			mat.set_shader_parameter("hair_shift", shades[3] / 255.0)
		if weapon:
			if BLADE_ROOT.has(key):
				mat.set_shader_parameter("blade_start", BLADE_ROOT[key])
			var organic := key.begins_with("HG0") or key.ends_with("_saddle") or key.ends_with("_logs") or key.ends_with("_quiver") or key.ends_with("_bow") or key.begins_with("mothbound_scholar")
			mat.set_shader_parameter("equipment", 1.0 if not organic else 0.18)
		elif key == "navy_musketeer" and label in COAT:
			var dye: Array = COAT[label]
			mat.set_shader_parameter("dye", Color(dye[0]))
			mat.set_shader_parameter("swatch", Vector2(dye[1], dye[2]))
			if src.albedo_texture:
				var centre := 0.211
				if label.begins_with("Black"): centre = 0.133
				if label.begins_with("Chestnut"): centre = 0.167
				if label.begins_with("Oat"): centre = 0.567
				mat.set_shader_parameter("ground_value", centre)
		elif label == "Ran | neck skin":
			mat.set_shader_parameter("neck", true)
		elif mi.name != &"coat":
			var file := LAYERS + key + ".res"
			if ResourceLoader.exists(file):
				mat.set_shader_parameter("layers", load(file))
				mat.set_shader_parameter("mapped", true)
		mat.next_pass = line
		if squad:
			pool[path] = mat
		mi.set_surface_override_material(index, mat)
		mats.append(mat)
	return mats
