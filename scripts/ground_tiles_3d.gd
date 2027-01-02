extends Node3D
class_name GroundTiles3D

## 플레이어가 깐 길과, 성벽 밖에 지은 건물의 흙 마당(2027-01-02).
## 그림은 도시 바닥(shaders/city/ground.gdshader)과 바깥 들판(shaders/countryside/meadow.gdshader)이 함께 그린다.
## 두 셰이더가 shaders/city/lanes.gdshaderinc로 같은 목록을 읽어 성벽 선에서도 길이 이어진다.
## 충돌과 길찾기는 Ground(StaticBody3D)가 맡는다.

## 길 칸 수. 고정 길(FortressLayout3D.ROADS) + 플레이어가 깐 길(add_road).
const MAX_ROADS := 128
const MAX_LANES := 128

var _apron_cache: Array[Rect2] = []
## [시작 xz, 끝 xz, 반폭, 자갈 여부]
var player_roads: Array = []


func _ready() -> void:
	_upload()


## 성 밖 건물의 흙 마당을 바꾼다. 건물을 놓거나 옮긴 뒤 부른다.
func set_aprons(extra: Array[Rect2]) -> void:
	_apron_cache = extra.duplicate()
	_upload()


func add_road(a: Vector2, b: Vector2, half_width: float, paved: bool) -> bool:
	if get_road_count() >= MAX_ROADS:
		return false
	player_roads.append([a, b, half_width, paved])
	_upload()
	return true


func get_road_count() -> int:
	return mini(FortressLayout3D.ROADS.size() + player_roads.size(), MAX_ROADS)


func _upload() -> void:
	var lanes := PackedVector4Array()
	var half := PackedFloat32Array()
	var paved := PackedFloat32Array()
	for r in (player_roads + _apron_cache.map(_apron_lane)).slice(0, MAX_LANES):
		lanes.append(Vector4(r[0].x, r[0].y, r[1].x, r[1].y))
		half.append(r[2])
		paved.append(1.0 if r[3] else 0.0)
	var count := lanes.size()
	for list in [lanes, half, paved]:
		list.resize(MAX_LANES)
	var surfaces := [CityArt3D.material("ground")]
	var nature := get_tree().get_first_node_in_group("natural_world_3d")
	if nature != null:
		surfaces.append(nature.materials.land)
	for mat: ShaderMaterial in surfaces:
		mat.set_shader_parameter("lanes", lanes)
		mat.set_shader_parameter("lane_half", half)
		mat.set_shader_parameter("lane_paved", paved)
		mat.set_shader_parameter("lane_count", count)


## 마당은 긴 변을 따라 놓인 짧은 흙길 한 줄로 그린다.
static func _apron_lane(r: Rect2) -> Array:
	var half := minf(r.size.x, r.size.y) / 2.0
	var reach := r.size / 2.0 - Vector2(half, half)
	return [r.get_center() - reach, r.get_center() + reach, half, false]
