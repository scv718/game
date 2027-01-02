extends Node3D

## Center, length, half-width, relief and bearing of each exposed rock shelf.
## The west-east valley between the two main spurs is the invasion route.
const SHELVES := [
	[Vector2(-1038,-112), 220.0, 32.0, 56.0, 0.29],
	[Vector2(-891,-73), 84.0, 16.0, 23.0, 0.20],
	[Vector2(-987,157), 205.0, 37.0, 44.0, -0.36],
	[Vector2(-806,119), 91.0, 18.0, 18.0, -0.15],
	[Vector2(-996,-365), 244.0, 48.0, 57.0, -0.4],
	[Vector2(-934,437), 276.0, 56.0, 65.0, 0.42],
	[Vector2(-1074,716), 167.0, 38.0, 38.0, -0.18],
	[Vector2(-966,-535), 192.0, 37.0, 43.0, 0.23]
]

func _ready() -> void:
	name = "WestEscarpments"
	var rng := RandomNumberGenerator.new()
	rng.seed = 15409
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for shelf in SHELVES:
		_add_shelf(st, shelf, rng)
	# 2026-11-21: 꼭짓점을 합쳐 부드러운 법선으로(면마다 법선이면 능선 굴곡 따라 밝고 어두운 삼각형이 톱니처럼 번갈았다).
	st.index()
	st.generate_normals()
	var model := MeshInstance3D.new()
	model.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/west_escarpments.gdshader")
	mat.set_shader_parameter("grain",load("res://assets/production/northern_terrain/packed_earth.png"))
	model.material_override = mat
	add_child(model)
	var rock := StaticBody3D.new()
	rock.collision_layer = CollisionLayers3D.RESOURCE
	rock.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = model.mesh.create_trimesh_shape()
	rock.add_child(shape)
	add_child(rock)


func _add_shelf(st: SurfaceTool, shelf: Array, rng: RandomNumberGenerator) -> void:
	var center: Vector2 = shelf[0]
	var length: float = shelf[1]
	var along := Vector2.from_angle(shelf[4])
	var across := along.orthogonal()
	var steps := ceili(length / 10.0)
	var previous := PackedVector3Array()
	for i in steps + 1:
		var t := float(i) / steps
		var taper := 0.035 + 0.965 * pow(sin(PI * t) if i < steps else 0.0, 0.65)
		var width := float(shelf[2])*taper*rng.randf_range(0.87,1.13)
		# 2026-11-21: 마루 높이를 마디마다 크게 흔들면 파인 틈으로 뒷면이 보여 검은 톱니가 됐다 → 완만하게만 오르내린다.
		var height := float(shelf[3])*taper*(0.9+0.1*cos(t*5.0))*rng.randf_range(0.97,1.03)
		var axis := center + along*((t-0.5)*length) + across*(sin(t*8.0)*width*.24)
		var section := PackedVector3Array()
		for profile in [Vector2(-1.1,-0.02),Vector2(-0.56,0.38),Vector2(-0.04,1.0),Vector2(.22,.91),Vector2(.40,.35),Vector2(.76,.20),Vector2(1.12,-.02)]:
			# 2026-11-21: 단면 점을 능선 방향으로 크게 흔들면 이웃 단면과 겹쳐 접힌 면(검은 톱니)이 생겼다 → 흔들림을 줄인다.
			var p: Vector2 = axis + across*(profile.x*width) + along*rng.randf_range(-0.35,0.35)*taper
			section.append(Vector3(p.x,profile.y*height-.05,p.y))
		var core := Vector3(axis.x, height * 0.25, axis.y)
		if not previous.is_empty():
			for j in section.size()-1:
				_triangle(st, previous[j],section[j+1],section[j], core)
				_triangle(st, previous[j],previous[j+1],section[j+1], core)
		previous = section


## 2026-11-21: 면은 모두 능선 안쪽(core)에서 바깥을 보게 감는다. 예전엔 법선이 위를 보게만 뒤집어
## 가파른 면에서 이웃 삼각형끼리 빛 방향이 엇갈려 톱니처럼 밝고 어둡게 번갈아 보였다.
func _triangle(st: SurfaceTool, a: Vector3,b: Vector3,c: Vector3, core: Vector3) -> void:
	var normal := (c-a).cross(b-a).normalized()
	var outward := (a + b + c) / 3.0 - core
	# 법선은 generate_normals가 감는 방향으로 구하므로 여기선 감는 방향만 맞춘다.
	for v in ([a,c,b] if normal.dot(outward) < 0.0 else [a,b,c]):
		st.add_vertex(v)
