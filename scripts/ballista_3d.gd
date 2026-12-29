extends Node3D
class_name Ballista3D

## 성벽 위 바리스타(2026-11-29 사용자: "성벽 위에 바리스타를 놓고 싶다", 참고: 성벽 위 바리스타+병사 두 줄).
## - 낮에 건설(TownBuilder3D "ballista")로 돌 성벽 구간 위에 짓는다. 구간 하나에 한 대, 통로 바깥 줄.
## - 사수 없이 밤에 저절로 쏜다: 사거리 RANGE 안의 가장 가까운 적을 겨눠 INTERVAL초마다 한 발.
##   큰 화살은 겨눈 적을 지나 사거리 끝까지 날며 줄 위(폭 PIERCE_WIDTH)의 적을 모두 꿰뚫는다(DAMAGE).
## - 받친 성벽 구간이 무너지면 모습을 감추고 쏘지 않는다. 구간을 수리하면 다시 선다.
## - 밤 준비(night_prep_3d.gd)에서 탄을 넣은 밤에는 더 자주 쏜다(AMMO_INTERVAL).
## - 구간의 자식이라 구간과 함께 옮겨지고, 저장은 SaveGame3D가 구간 상태("ballista")로 남긴다.

const GROUP := "ballistas_3d"
const NODE_NAME := "Ballista"
const MODEL := preload("res://assets/production/lowpoly_walls/ballista.glb")
const MODEL_SCALE := 2.0
const RANGE := 36.0
const INTERVAL := 4.0
const DAMAGE := 50
const PIERCE_WIDTH := 1.4
const BOLT_COLOR := Color(0.9, 0.74, 0.46)
## 통로 바깥 줄 중심 = 성벽 중심에서 바깥(로컬 -Z)으로 두께의 이 비율.
const OUTER_LANE := 0.22
## 활대 높이(받침 바닥에서, 배율 적용 전).
const MUZZLE_Y := 1.1

var _cd := 0.0
var _model: Node3D
var shots := 0


func _ready() -> void:
	name = NODE_NAME
	add_to_group(GROUP)
	_model = MODEL.instantiate() as Node3D
	_model.name = "Model"
	_model.scale = Vector3.ONE * MODEL_SCALE
	add_child(_model)
	BuildingDressing3D._toon_no_shadow(_model)
	_place_on_segment()


## 이 구간 위에 바리스타를 세운다(이미 있으면 그것을 돌려준다).
static func mount(segment: Node3D) -> Ballista3D:
	var old := segment.get_node_or_null(NODE_NAME) as Ballista3D
	if old != null:
		return old
	if segment.has_node("GravityOrb"):
		return null
	var b := Ballista3D.new()
	segment.add_child(b)
	return b


static func can_mount(segment: Node) -> bool:
	return WallRampart3D.can_climb(segment) and segment.get_node_or_null(NODE_NAME) == null and not segment.has_node("GravityOrb")


static func all(tree: SceneTree) -> Array:
	return tree.get_nodes_in_group(GROUP).filter(func(b): return is_instance_valid(b) and b.is_inside_tree())


## 구간 로컬 좌표: 길이 가운데, 통로 바깥 줄, 성벽 꼭대기. 처음엔 바깥을 본다.
func _place_on_segment() -> void:
	var seg := get_parent() as Node3D
	if seg == null:
		return
	position = mount_offset(seg)
	rotation = Vector3.ZERO


static func mount_offset(seg: Node3D) -> Vector3:
	var st: Dictionary = TownWall3D.STYLES[WallRampart3D.STYLE]
	var s := float(seg.get_meta("wall_scale", FortressLayout3D.BUILDING_SCALE))
	return Vector3(0.0, float(st["wall_h"]) * s, -float(st["thick"]) * s * OUTER_LANE)


func segment() -> Node3D:
	return get_parent() as Node3D


func is_active() -> bool:
	var seg := segment()
	return seg != null and not SiegeTarget3D.is_destroyed(seg)


func muzzle() -> Vector3:
	return global_position + Vector3(0, MUZZLE_Y * MODEL_SCALE, 0)


func _physics_process(delta: float) -> void:
	var active := is_active()
	if _model.visible != active:
		_model.visible = active
	if not active or _is_day():
		_cd = 0.0
		return
	_cd = maxf(0.0, _cd - delta)
	if _cd <= 0.0 and fire() > 0:
		var prep := get_tree().get_first_node_in_group("night_prep")
		_cd = prep.AMMO_INTERVAL if prep != null and prep.is_loaded(self) else INTERVAL


## 가장 가까운 적을 겨눠 한 발 쏜다. 맞힌 적 수를 돌려준다(쏠 적이 없으면 0).
func fire() -> int:
	var origin := muzzle()
	var targets := RangedSkills3D.enemies_in_range(get_tree(), origin, RANGE)
	if targets.is_empty():
		return 0
	var aim: Node3D = targets[0]
	var dir := Vector3(aim.global_position.x - origin.x, 0, aim.global_position.z - origin.z)
	if dir.length() < 0.01:
		dir = -global_transform.basis.z
	dir = dir.normalized()
	# 활대를 표적 쪽으로 돌린다(모델 앞 = 로컬 -Z).
	look_at(global_position + dir, Vector3.UP)
	var hit := pierced(get_tree(), origin, dir, RANGE, PIERCE_WIDTH)
	for e in hit:
		if e.has_method("take_damage"):
			e.take_damage(DAMAGE)
	var end := origin + dir * RANGE
	RangedSkills3D.shot(origin, Vector3(end.x, WorldCoords3D.GROUND_Y + 1.0, end.z), _world_parent(), BOLT_COLOR)
	shots += 1
	SoundBank.play(self, "ballista_shot", origin)
	return hit.size()


## origin에서 dir 방향 reach까지의 줄(폭 width) 위에 있는 살아 있는 적.
static func pierced(tree: SceneTree, origin: Vector3, dir: Vector3, reach: float, width: float) -> Array:
	var out: Array = []
	for e in RangedSkills3D.enemies_in_range(tree, origin, reach):
		var v := Vector3(e.global_position.x - origin.x, 0, e.global_position.z - origin.z)
		var along := v.dot(dir)
		if along < 0.0 or along > reach:
			continue
		if (v - dir * along).length() <= width:
			out.append(e)
	return out


func _is_day() -> bool:
	var time := get_node_or_null("/root/GameTime")
	return time == null or time.get_phase() == time.Phase.DAY


func _world_parent() -> Node:
	var world := get_tree().get_first_node_in_group("world3d")
	return world if world != null else get_parent()
