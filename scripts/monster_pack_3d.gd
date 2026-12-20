extends RefCounted
class_name MonsterPack3D

## 몬스터 집단 전술 2단계 (2026-11-05): 지휘관(트롤) 한 마리가 같은 방향 몬스터를 무리로 이끈다.
## 플레이어의 부대 지휘와 대칭: 적도 지휘관 명령에 따라 움직이고, 지휘관을 잡으면 무리가 흔들린다.
##
## 단계
##   MARCH  : 지휘관이 길을 따라 앞서고, 무리는 지휘관 둘레 대형으로 따라간다(앞질러 흩어지지 않는다).
##            무리는 공격 거리 안에 들어온 용병만 상대한다.
##   RALLY  : 첫 닫힌 성문(없으면 거점) RALLY_DIST 앞에서 멈춰 모인다. 지휘관 머리 위 "..." (집결 중).
##            최소 RALLY_MIN을 기다린 뒤 다 모였거나 RALLY_TIMEOUT이 지나면 돌격(공격받으면 즉시).
##   CHARGE : 지휘관 "!!!" + 충격파. 무리 전원 CHARGE_SECONDS 동안 이동 +20%·공격 +10%, 각자 판단으로 돌입.
##   BROKEN : 돌격 전에 지휘관이 죽으면 무리가 혼란(PANIC_SECONDS): 느려지고 공격이 굼떠지며, 일부는 왔던 길로 달아난다.
##            돌격 뒤에 죽어도 돌격 버프가 끊기고 혼란에 빠진다.

enum Stage { MARCH, RALLY, CHARGE, BROKEN }

const RALLY_DIST := 30.0
const RALLY_GATHER := 7.0
const RALLY_TIMEOUT := 8.0
## 다 모였어도 최소 이만큼은 기다린다(플레이어가 집결을 보고 대응할 시간).
const RALLY_MIN := 3.0
const CHARGE_SECONDS := 8.0
const CHARGE_SPEED := 1.2
const CHARGE_DAMAGE := 1.1
const PANIC_SECONDS := 6.0
const PANIC_SPEED := 0.6
const PANIC_INTERVAL := 1.6
## 혼란 때 달아나는 비율(결정적: 무리 순번으로 고른다).
const FLEE_EVERY := 3
## 행군 대형: 지휘관 뒤쪽 반원에 줄을 맞춘다(유닛).
const FORMATION_SPACING := 2.2
## 지휘관 하나가 이끄는 최대 수(나머지는 각자 움직인다). 웨이브 전체가 한 덩어리로 몰리면 너무 세다(밸런스 2026-11-06).
const MAX_MEMBERS := 5

var leader: Node3D
var members: Array = []
var stage := Stage.MARCH
var direction := "west"
var _rally_left := RALLY_TIMEOUT


static func form(p_leader: Node3D, p_members: Array) -> MonsterPack3D:
	var pack := MonsterPack3D.new()
	pack.leader = p_leader
	pack.direction = String(p_leader.get("direction"))
	for i in p_members.size():
		var m: Node3D = p_members[i]
		if m == p_leader:
			continue
		pack.members.append(m)
		m.pack = pack
		m.pack_slot = pack.members.size() - 1
	p_leader.pack = pack
	p_leader.pack_slot = -1
	if p_leader.has_signal("died"):
		p_leader.died.connect(func(_e): pack._on_leader_died())
	return pack


func is_marching() -> bool:
	return stage == Stage.MARCH or stage == Stage.RALLY


func alive_members() -> Array:
	return members.filter(func(m): return is_instance_valid(m) and m.alive)


## 행군 중 무리 i번이 설 자리: 지휘관 진행 방향 뒤쪽 반원 줄.
func formation_point(slot: int) -> Vector3:
	if not is_instance_valid(leader):
		return Vector3.INF
	var forward: Vector3 = leader.get_march_forward()
	var side := Vector3(-forward.z, 0.0, forward.x)
	var row := slot / 4 + 1
	var col := slot % 4
	var lateral := (float(col) - 1.5) * FORMATION_SPACING
	return leader.global_position - forward * (row * FORMATION_SPACING) + side * lateral


## 지휘관이 매 물리 프레임 부른다. 집결 지점에 왔는지, 다 모였는지 본다.
func tick_leader(delta: float, near_rally: bool, engaged: bool) -> void:
	match stage:
		Stage.MARCH:
			if engaged:
				charge()
			elif near_rally:
				stage = Stage.RALLY
				_rally_left = RALLY_TIMEOUT
				leader.show_pack_intent("...", Color(1.0, 0.9, 0.5), RALLY_TIMEOUT)
				_hud_event("적 지휘관이 무리를 모읍니다 · 성문 앞 " + _dir_ko(), true)
		Stage.RALLY:
			_rally_left -= delta
			var gathered := alive_members().all(func(m): return WorldCoords3D.distance_xz(m.global_position, leader.global_position) <= RALLY_GATHER + FORMATION_SPACING * 2.0)
			if engaged or (gathered and _rally_left <= RALLY_TIMEOUT - RALLY_MIN) or _rally_left <= 0.0:
				charge()


func charge() -> void:
	if stage == Stage.CHARGE or stage == Stage.BROKEN:
		return
	if is_instance_valid(leader) and leader.has_method("arm_pack_special") and leader.arm_pack_special(self):
		return
	commit_charge()


func commit_charge(show_intent := true) -> void:
	if stage == Stage.CHARGE or stage == Stage.BROKEN:
		return
	finish_rally()
	if is_instance_valid(leader):
		if show_intent:
			leader.show_pack_intent("!!!", Color(1.0, 0.8, 0.2), 2.0)
		leader.play_war_cry()
	for m in alive_members():
		m.start_charge(CHARGE_SECONDS, CHARGE_SPEED, CHARGE_DAMAGE)
	_hud_event("적 지휘관의 돌격 명령!", true)


func finish_rally() -> void:
	if is_marching():
		stage = Stage.CHARGE


func _on_leader_died() -> void:
	if stage == Stage.BROKEN:
		return
	stage = Stage.BROKEN
	var alive := alive_members()
	for i in alive.size():
		alive[i].start_panic(PANIC_SECONDS, i % FLEE_EVERY == 0)
	_hud_event("적 지휘관 처치 · 무리가 흩어집니다", false)


func _hud_event(text: String, urgent: bool) -> void:
	if not is_instance_valid(leader) or not leader.is_inside_tree():
		return
	var hud := leader.get_tree().get_first_node_in_group("command_hud_3d")
	if hud != null and hud.has_method("_event"):
		hud._event(text, urgent)


func _dir_ko() -> String:
	return {"west": "서쪽", "north": "북쪽", "east": "동쪽", "south": "남쪽"}.get(direction, direction)
