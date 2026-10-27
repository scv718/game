extends Node3D
class_name Mountains3D

## 통합(2026-10-27): 분지를 감싸는 서쪽·북쪽 산맥(FortressLayout3D.MOUNTAINS).
## - 앞줄은 절벽 고원(평평한 풀·눈 윗면 + 어두운 수직 절벽 + 돌무더기), 뒷줄은 뾰족한 설산.
##   회전·배율로 이어 붙여 능선을 만든다.
## - 충돌: 산 몸통 크기의 정적 상자(BUILDING layer). 내비게이션 bake가 읽어 적·용병·주민은
##   고개(서쪽 관문 / 북쪽 관문)로만 분지에 드나든다.
## - 높은 봉우리는 그림자를 드리워 분지 가장자리를 어둡게 감싼다.
## WorldContent3D 아래에서 첫 nav bake 전에 만들어진다.

const DIR := "res://assets/production/lowpoly_valley/"
## 몸통 반폭(모델 로컬 x, z). 봉우리 기슭 바깥 비탈은 걸어서 닿지 않게 몸통만 막는다.
const BODY := {
	"mountain_a": Vector2(20.0, 11.0),
	"mountain_b": Vector2(15.0, 9.0),
	"mountain_c": Vector2(13.0, 7.5),
	"cliff": Vector2(9.0, 8.0),
	"plateau_a": Vector2(19.0, 10.5),
	"plateau_b": Vector2(14.0, 9.0),
	"plateau_c": Vector2(10.5, 7.0),
	"plateau_pass": Vector2(8.5, 7.5),
}
const BODY_HEIGHT := 12.0
## 절벽 고원은 이웃끼리 겹쳐 하나의 고지대로 이어지도록 한 단계 크게 놓는다(몸통도 같이 커진다).
const PLATEAU_SCALE := 1.25

var _body: StaticBody3D
var _count := 0


static func body_half(kind: String) -> Vector2:
	return BODY.get(kind, Vector2(10, 8)) * kind_scale(kind)


static func kind_scale(kind: String) -> float:
	return PLATEAU_SCALE if kind.begins_with("plateau") else 1.0


func _ready() -> void:
	_body = StaticBody3D.new()
	_body.name = "MountainBody"
	_body.collision_layer = CollisionLayers3D.BUILDING
	_body.collision_mask = 0
	add_child(_body)
	for m in FortressLayout3D.MOUNTAINS:
		_place(m[0], m[1], float(m[2]), float(m[3]))


func get_mountain_count() -> int:
	return _count


func _place(kind: String, center: Vector2, yaw_deg: float, s: float) -> void:
	var node := (load(DIR + "valley_%s.glb" % kind) as PackedScene).instantiate() as Node3D
	node.position = Vector3(center.x, 0, center.y)
	node.rotation.y = deg_to_rad(yaw_deg)
	var ks := s * kind_scale(kind)
	node.scale = Vector3(ks, ks, ks)
	add_child(node)
	BuildingDressing3D._toon_no_shadow(node)
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var half := body_half(kind) * s
	var shape := BoxShape3D.new()
	shape.size = Vector3(half.x * 2.0, BODY_HEIGHT, half.y * 2.0)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), Vector3(center.x, BODY_HEIGHT / 2.0, center.y))
	_body.add_child(cs)
	_count += 1
