extends Node
class_name WallClimber3D

## 성벽을 기어오르는 몬스터(2026-11-21 사용자: "사다리병 말고 몇몇 몬스터가 성벽을 기어 올라오게").
## 방향 B(성벽 수비) 2단계. EnemyActor3D.can_climb인 몬스터에게만 붙는다.
## 1) SEEK: 가까운 돌 성벽(바깥쪽에 있는 구간)을 고른다. 2) APPROACH: 성벽 바깥 발치로 달려간다.
##    길을 막고 붙은 용병(근접 거리)이 있으면 먼저 싸운다(성 밖 근접 배치·목책이 의미를 갖는다).
## 3) CLIMB: CLIMB_TIME 동안 벽을 기어오른다. 이때 성벽 위·땅의 원거리가 쏠 수 있다(근접은 땅에서 닿지 않는다).
## 4) TOP: 성벽 위의 용병(WALL_FIGHT 안)과 싸운다. 성벽 위 근접 유닛이 이들을 막는다.
##    상대가 없으면 안쪽으로 뛰어내려 마을(거점)로 간다 → 성벽 위를 비워 두면 적이 성 안에 들어온다.

enum Phase { SEEK, APPROACH, CLIMB, TOP, DONE }

const SCAN := 40.0
const SEEK_INTERVAL := 0.5
const BASE_OUT := 1.0
const CLIMB_TIME := 3.0
const WALL_FIGHT := 14.0
const IDLE_BEFORE_DROP := 1.2
const DROP_IN := 4.5
const GROUP := "wall_enemies_3d"
## HUD 경고 간격(초)
const WARN_GAP := 5.0
static var _last_warn_ms := -100000

var enemy: CharacterBody3D
var phase := Phase.SEEK
var segment: Node3D = null
var base := Vector3.ZERO
var top := Vector3.ZERO
var progress := 0.0
var _seek_cd := 0.0
var _idle := 0.0
var _saved_layers := Vector2i.ZERO


func _init(owner_enemy: CharacterBody3D = null) -> void:
	enemy = owner_enemy
	name = "WallClimber"


## 이번 프레임에 이동을 맡았으면 true(EnemyActor3D의 다른 행동을 건너뛴다).
func tick(delta: float) -> bool:
	if enemy == null or not enemy.alive:
		return false
	match phase:
		Phase.SEEK:
			_seek_cd -= delta
			if _seek_cd > 0.0:
				return false
			_seek_cd = SEEK_INTERVAL
			if _pick_wall():
				phase = Phase.APPROACH
			return false
		Phase.APPROACH:
			return _approach(delta)
		Phase.CLIMB:
			return _climb(delta)
		Phase.TOP:
			return _top(delta)
	return false


func _pick_wall() -> bool:
	var best: Node3D = null
	var best_d := SCAN
	var best_base := Vector3.ZERO
	var best_top := Vector3.ZERO
	var p := enemy.global_position
	for seg in enemy.get_tree().get_nodes_in_group("town_wall_segments_3d"):
		var n := seg as Node3D
		if n == null or not n.is_inside_tree() or not WallRampart3D.can_climb(n):
			continue
		var xf := n.global_transform
		var out := -xf.basis.z.normalized()
		# 성벽 바깥쪽에 있을 때만(안쪽 적은 기어오를 이유가 없다)
		if (p - xf.origin).dot(out) < 0.5:
			continue
		var half := float(n.get_meta("wall_length", 12.0)) / 2.0 - WallRampart3D.END_MARGIN
		if half <= 0.0:
			continue
		var along := xf.basis.x.normalized()
		var x := clampf((p - xf.origin).dot(along), -half, half)
		var st: Dictionary = TownWall3D.STYLES[WallRampart3D.STYLE]
		var thick := float(st["thick"]) * float(n.get_meta("wall_scale", FortressLayout3D.BUILDING_SCALE))
		var foot := xf.origin + along * x + out * (thick / 2.0 + BASE_OUT)
		var d := WorldCoords3D.distance_xz(p, foot)
		if d < best_d:
			best_d = d
			best = n
			best_base = Vector3(foot.x, 0.0, foot.z)
			var t := xf.origin + along * x - out * (thick * WallRampart3D.INNER_SHIFT)
			best_top = Vector3(t.x, WallRampart3D.top_y(n), t.z)
	if best == null:
		return false
	segment = best
	base = best_base
	top = best_top
	return true


func _approach(delta: float) -> bool:
	if not WallRampart3D.can_climb(segment):
		phase = Phase.SEEK
		return false
	# 바로 붙은 용병은 먼저 상대한다(밀고 들어오는 근접·목책 뒤 병력)
	var blocker := _blocking_merc()
	if blocker != null:
		enemy._target = blocker
		enemy.state = enemy.EnemyState.ATTACK
		phase = Phase.SEEK
		_seek_cd = 1.5
		return false
	if WorldCoords3D.distance_xz(enemy.global_position, base) <= 1.6:
		_start_climb()
		return true
	if not enemy._move_towards(base, delta):
		phase = Phase.SEEK
		_seek_cd = 2.0
		return false
	return true


func _blocking_merc() -> Node:
	for m in enemy.get_tree().get_nodes_in_group("mercenaries_3d"):
		if not is_instance_valid(m) or m.get("alive") == false or m.get("on_wall") == true:
			continue
		if WorldCoords3D.distance_xz(enemy.global_position, m.global_position) <= enemy.ATTACK_RANGE:
			return m
	return null


func _start_climb() -> void:
	phase = Phase.CLIMB
	progress = 0.0
	_saved_layers = Vector2i(enemy.collision_layer, enemy.collision_mask)
	enemy.collision_layer = 0
	enemy.collision_mask = 0
	enemy.velocity = Vector3.ZERO
	enemy.add_to_group(GROUP)
	_warn("성벽을 기어오르는 적!")


func _climb(delta: float) -> bool:
	enemy.velocity = Vector3.ZERO
	if not WallRampart3D.can_climb(segment):
		_fall_back()
		return true
	progress = minf(1.0, progress + delta / CLIMB_TIME)
	# 앞 70%는 벽면을 수직으로, 나머지는 성가퀴를 넘어 안쪽 자리로
	var face := Vector3(base.x, 0.0, base.z).lerp(Vector3(top.x, 0.0, top.z), 0.35)
	if progress < 0.7:
		var k := progress / 0.7
		enemy.global_position = Vector3(face.x, top.y * k, face.z).lerp(Vector3(base.x, top.y * k, base.z), 1.0 - minf(1.0, k * 4.0))
	else:
		var k2 := (progress - 0.7) / 0.3
		enemy.global_position = Vector3(face.x, top.y, face.z).lerp(top, k2)
	enemy._face_towards(top, delta)
	if progress >= 1.0:
		phase = Phase.TOP
		enemy.on_wall = true
		_idle = 0.0
	return true


## 성벽 위: 성벽 위 용병과 싸우고, 없으면 안쪽으로 뛰어내린다.
func _top(delta: float) -> bool:
	if not WallRampart3D.can_climb(segment):
		_drop_inside()
		return true
	var foe := _wall_merc()
	if foe == null:
		enemy.velocity = Vector3.ZERO
		_idle += delta
		if _idle >= IDLE_BEFORE_DROP:
			_drop_inside()
		return true
	_idle = 0.0
	var d := WorldCoords3D.distance_xz(enemy.global_position, foe.global_position)
	if d > enemy.ATTACK_RANGE * 0.9:
		var step := Vector3(foe.global_position.x - enemy.global_position.x, 0.0, foe.global_position.z - enemy.global_position.z).normalized()
		enemy.velocity = step * enemy.move_speed * 0.8
		enemy.global_position += enemy.velocity * delta
		enemy._face_towards(foe.global_position, delta)
		return true
	enemy.velocity = Vector3.ZERO
	enemy._face_towards(foe.global_position, delta)
	if enemy._attack_cd <= 0.0:
		enemy._attack_cd = enemy.attack_interval
		if foe.has_method("take_damage"):
			foe.take_damage(enemy.attack_damage)
		enemy._on_attack_visual(foe)
	return true


func _wall_merc() -> Node3D:
	var best: Node3D = null
	var best_d := WALL_FIGHT
	for m in enemy.get_tree().get_nodes_in_group(WallRampart3D.GROUP):
		if not is_instance_valid(m) or m.get("alive") == false:
			continue
		var d := WorldCoords3D.distance_xz(enemy.global_position, m.global_position)
		if d < best_d:
			best_d = d
			best = m
	return best


func _restore() -> void:
	enemy.collision_layer = _saved_layers.x
	enemy.collision_mask = _saved_layers.y
	enemy.remove_from_group(GROUP)
	enemy.on_wall = false


## 성벽을 넘어 안쪽 땅으로. 이제 마을 안에서 거점으로 간다.
func _drop_inside() -> void:
	var inward := segment.global_transform.basis.z.normalized() if is_instance_valid(segment) else Vector3.ZERO
	var p := top + Vector3(inward.x, 0.0, inward.z) * DROP_IN
	enemy.global_position = Vector3(p.x, 0.0, p.z)
	_restore()
	enemy.velocity = Vector3.ZERO
	enemy._waypoints.clear()
	enemy._has_nav_dest = false
	enemy.state = enemy.EnemyState.MOVE
	phase = Phase.DONE
	enemy.set_meta("breached_wall", true)
	_warn("적이 성벽을 넘어 들어왔습니다!")


## 기어오르던 벽이 무너지면 바깥 발치로 떨어진다.
func _fall_back() -> void:
	enemy.global_position = base
	_restore()
	phase = Phase.SEEK
	_seek_cd = 1.0


func is_climbing() -> bool:
	return phase == Phase.CLIMB


func _warn(text: String) -> void:
	var now := Time.get_ticks_msec()
	if now - _last_warn_ms < int(WARN_GAP * 1000.0):
		return
	_last_warn_ms = now
	var hud := enemy.get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null and hud.has_method("_event"):
		hud._event(text, true)
