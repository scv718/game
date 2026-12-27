extends RefCounted

const Geo := preload("res://scripts/vfx/skill_geometry.gd")
const INLAY := preload("res://shaders/skill_siege_wedge.gdshader")
const X := Vector3.RIGHT
const Y := Vector3.UP
const O := Vector3.ZERO
const INK := Color("162235")
const STEEL := Color("60b9c8")
const EDGE := Color("d4fff5")
const BRASS := Color("ec9c41")
const GILT := Color("ffe3a3")
# 첫 발사에 파형을 합성하지 않도록 같은 원음을 24 kHz 모노으로 저장했다.
const SOUNDS := {
	&"release": preload("res://assets/audio/sfx/siege_wedge_release.res"),
	&"seat": preload("res://assets/audio/sfx/siege_wedge_seat.res"),
	&"brace": preload("res://assets/audio/sfx/siege_wedge_brace.res"),
}
static var _meshes := {}
static var _material: ShaderMaterial


static func _mesh(kind: StringName) -> ArrayMesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var g := Geo.new()
	match kind:
		&"bolt":
			g.shard(-X * 4.3, O, Y * 0.16, Color(STEEL, 0.04), STEEL, 0.88)
			g.shard(-X * 2.8, O, Y * 0.115, INK, GILT)
			g.shard(-X * 1.23, O, Y * 0.39, INK, STEEL, 0.22)
			g.shard(-X * 1.09, O, Y * 0.27, STEEL, EDGE, 0.19)
			for side in [-1, 1]:
				g.shard(Vector3(-2.8, 0.24 * side, 0.0), -X * 1.96, Y * 0.125, BRASS, GILT)
		&"contact":
			for i in 5:
				var dir := Vector3(-1.0, 0, 0).rotated(Vector3.BACK, (i - 2) * 0.69)
				g.motion(i * 0.012, 1.0 - i * 0.055, dir * (1.82 if i % 2 == 0 else 1.09), 0.4)
				g.shard(dir * 0.18, dir * 0.94, Vector3(-dir.y, dir.x, 0) * 0.125, STEEL, GILT)
		&"pin":
			# 3면의 쐐기와 황동 등. 표식은 표적 위의 작은 빈 공간에 남는다.
			g.quad(Vector3(-0.83, 0.52, 0), Vector3(0.83, 0.52, 0), -Y * 1.24, -Y * 1.24, INK, INK, INK, INK)
			g.quad(-X * 0.59 + Y * 0.42, Y * 0.42, -Y * 0.93, -Y * 0.93, STEEL, EDGE, EDGE, STEEL)
			g.quad(Y * 0.42, X * 0.59 + Y * 0.42, -Y * 0.93, -Y * 0.93, STEEL, STEEL, INK, INK)
			for side in [-1, 1]:
				var p: Vector3 = X * side
				g.shard(p * 1.15 - Y * 0.09, p * 0.23 - Y * 0.91, (p + Y) * 0.14, INK, STEEL)
			g.quad(-X * 0.99 + Y * 0.86, X * 0.99 + Y * 0.86, X * 0.99 + Y * 0.24, -X * 0.99 + Y * 0.24, INK, INK, INK, INK)
			g.quad(-X * 0.82 + Y * 0.72, X * 0.82 + Y * 0.72, X * 0.82 + Y * 0.39, -X * 0.82 + Y * 0.39, GILT, GILT, BRASS, BRASS)
		&"brace":
			for side in [-1, 1]:
				var p: Vector3 = X * side
				g.motion(0.0, 1.0, p * 0.82, 0.17)
				g.shard(-p * 0.16, p * 1.55 + Y * 0.34, Y * 0.22, INK, EDGE)
				g.shard(p * 1.31 + Y * 0.29, p * 2.53 - Y * 0.23, Y * 0.13, STEEL, EDGE)
				g.shard(p * 0.67 + Y * 0.17, p * 1.36 - Y * 0.51, Y * 0.135, INK, STEEL)
				for i in 3:
					g.motion(0.04 + i * 0.035, 0.76, p * (1.12 + i * 0.58) + Y * (1.4 - i * 0.38), 1.43)
					g.shard(p * 0.36, p * 0.81 + Y * 0.15, Y * 0.113, BRASS, GILT)
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = INLAY
		_material.render_priority = 13
	var mesh := g.bake()
	mesh.surface_set_material(0, _material)
	_meshes[kind] = mesh
	return mesh


static func launch(bolt: Node3D) -> void:
	Geo.make(bolt, _mesh(&"bolt"), &"SteelBolt", bolt.global_position, bolt.global_basis)
	_sound(bolt, &"release", -9.0)


static func contact(archer: Node3D, point: Vector3, axes: Basis) -> void:
	Geo.play(archer.get_parent(), _mesh(&"contact"), &"WedgeContact", point, axes, 0.19)
	_sound(archer, &"seat", -10.0)


static func pin(mark: Node3D, enemy: EnemyActor3D) -> void:
	follow(mark, enemy, 0.0)
	Geo.make(mark, _mesh(&"pin"), &"IronWedge", mark.global_position, mark.global_basis)


static func follow(mark: Node3D, enemy: EnemyActor3D, elapsed: float) -> void:
	var view := Geo.view(enemy)
	var height := enemy._monster_model.display_height if enemy._monster_model != null else 5.0
	var drop := 1.0 - smoothstep(0.0, 0.12, elapsed)
	var at := enemy.global_position + Y * height + view.y * (1.25 + drop * 0.72)
	mark.global_transform = Transform3D(view.scaled(Vector3.ONE * (1.0 + drop * 0.25)), at)


static func contact_point(enemy: EnemyActor3D, target: Node3D) -> Vector3:
	var from := enemy.global_position + Y * 1.55
	if target is Gate3D:
		var half: Vector2 = target.get_footprint_size() * WorldCoords3D.PX_TO_UNIT * 0.5
		var p := target.to_local(from)
		p.x = clampf(p.x, -half.x, half.x)
		var pivots: Array = target.get_door_pivots() if target.has_method(&"get_door_pivots") else []
		if not pivots.is_empty():
			# gate_v2 문짝 한쪽은 폭 0.6인 판재 5장이다. 이음새에 걸리면
			# 가장 가까운 판재 끝으로 옮겨 파손 단계가 달라도 빈틈에 뜨지 않게 한다.
			var pivot: Node3D = pivots[0]
			var scale: float = target.model_scale()
			var width := 0.6 * scale
			var edge := clampi(floori(p.x / width), -5, 4) * width
			p.x = clampf(p.x, edge + 0.025 * scale, edge + width - 0.025 * scale)
			p.z = pivot.position.z + signf(p.z - pivot.position.z) * 0.25 * scale
		else:
			p.z = clampf(p.z, -half.y, half.y)
		return target.to_global(p)
	var bounds := SiegeTarget3D.bounds(target)
	return Vector3(clampf(from.x, bounds.position.x, bounds.end.x), from.y, clampf(from.z, bounds.position.z, bounds.end.z))


static func brace(enemy: EnemyActor3D, target: Node3D) -> void:
	var at := contact_point(enemy, target)
	var view := Geo.view(enemy)
	Geo.play(enemy.get_parent(), _mesh(&"brace"), &"SiegeWedgeBrace", at, view, 0.32)
	_sound(enemy, &"brace", -6.0)


static func _sound(node: Node, kind: StringName, volume: float) -> void:
	var audio := node.get_node_or_null(^"/root/AudioManager")
	if audio == null:
		return
	var voice: AudioStreamPlayer = audio.play_sfx(SOUNDS[kind], volume, maxf(0.01, Engine.time_scale))
	voice.process_mode = Node.PROCESS_MODE_PAUSABLE
