extends RefCounted
class_name MercSwords3D

## 한손검 바꿔 들기(2026-12-23). 용병끼리 검을 맞바꾸고 원래 검으로 되돌린다. 능력치는 바뀌지 않는다.
## 검마다 주인이 있고, 용병 데이터에는 "지금 든 검의 주인 id"만 적는다(없으면 자기 검). 메타라서 SaveGame3D가 그대로 저장한다.
## 맞바꾸기뿐이라 산 용병 둘이 같은 검을 들 수 없다. 든 채로 죽으면 망령이 가져가고, 망령을 쓰러뜨리면 주인이 되찾는다.

const META := "sword_owner"
## 무기 기준표: 한손검 용병의 외형 → 공격할 때 앞서는 날 쪽(그 용병의 무기 메시 좌표).
## 손잡이, 칼끝 축, 길이는 rigs.json에 이미 있다. 새 한손검은 여기에 한 줄 더한다.
const SWORDS := {
	"m3_knight": Vector3(0, 0, -1), "f2_wanderer": Vector3(0, 0, -1), "night_courier": Vector3(0, 0, -1),
	"m2_veteran": Vector3(0, 0, -1), "rustcloak_swordsman": Vector3(-1, 0, 0), "rose_sash_duelist": Vector3(-1, 0, 0),
	"f1_tsundere": Vector3(-1, 0, 0), "immortal_knight": Vector3(-1, 0, 0), "shield_bulwark": Vector3(0, 0, -1),
}
## 외날검은 리아 검뿐이다. 카일과 시아가 들면 되받아 베기 한 동작이 칼등으로 들어가지만 게임 크기에서는 티가 나지 않아 막지 않는다.
const KIND_KO := {"heavy": "양손검", "bastard": "양손검", "spear": "창", "staff": "지팡이", "wand": "지팡이", "codex": "마법서",
	"crossbow": "쇠뇌", "musket": "총", "waraxe": "도끼", "hatchet": "도끼", "axe": "도끼", "hammer": "망치", "blunt": "철퇴", "mace": "철퇴", "blade": "쌍단검"}


# ── 모습 ─────────────────────────────────────────────────────

## look 용병의 붙임값에 sword 외형의 검을 끼운 사본. 원래 검의 기준틀(손잡이, 칼끝 축, 날)에 새 검의 기준틀을 겹친다.
## 공격 클립이 손잡이 회전을 매 프레임 덮어쓰므로 장착점이 아니라 그 아래 메시를 옮긴다(MercModel3D가 weapon_fit을 곱한다).
static func fit(rigs: Dictionary, look: String, sword: String) -> Dictionary:
	if sword == look or not SWORDS.has(look) or not SWORDS.has(sword):
		return rigs[look]
	var rig: Dictionary = rigs[look].duplicate()
	var from: Dictionary = rigs[sword]
	var turn := _seat(rig, look) * Transform3D(Basis.from_scale(Vector3.ONE * _unit(from) / _unit(rig)), Vector3.ZERO) * _seat(from, sword).affine_inverse()
	var tip := turn.basis * (_v3(from.tip_local) if from.has("tip_local") else _v3(from.weapon_hand.axis_up) * 0.5)
	rig.weapon = from.weapon
	rig.weapon_fit = turn
	rig.tip_local = [tip.x, tip.y, tip.z]
	rig.erase("sheath_back")   # 칼집은 자기 검 길이에만 맞는다
	return rig


## 무기 메시 좌표에서 본 기준틀. 원점=손잡이, Y=칼끝, -Z=날.
static func _seat(rig: Dictionary, look: String) -> Transform3D:
	var y := _v3(rig.weapon_hand.axis_up).normalized()
	var z := -(SWORDS[look] as Vector3)
	return Transform3D(Basis(y.cross(z), y, z), -_v3(rig.weapon_hand.mesh_pos))


static func _unit(rig: Dictionary) -> float:
	return _v3(rig.weapon_hand.basis).length()


static func _v3(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


# ── 누가 어느 검을 들었나 ───────────────────────────────────────

static func _node(autoload: String) -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null(autoload)


static func _mercs() -> Array:
	var roster := _node("MercenaryRoster")
	return roster.get_mercenaries() if roster != null else []


static func find(id: String) -> MercenaryData:
	for m: MercenaryData in _mercs():
		if m.id == id:
			return m
	return null


static func owner_of(m: MercenaryData) -> String:
	return str(m.get_meta(META, m.id))


## 빌려 든 검의 외형. 자기 검이면 "". MercModel3D.attach에 그대로 넘긴다. 죽은 용병은 죽을 때 든 검이다.
static func borrowed(m: MercenaryData) -> String:
	return "" if m == null or owner_of(m) == m.id else MercSprite3D.look_for(owner_of(m))


static func borrowed_by_id(id: String) -> String:
	return borrowed(find(id))


static func name_of(owner_id: String) -> String:
	var m := find(owner_id)
	return "%s의 검" % (m.display_name if m != null else MercCandidates.name_of_look(MercSprite3D.look_for(owner_id)))


## 이 검을 든 산 용병(없으면 null).
static func holder_of(owner_id: String) -> MercenaryData:
	for m: MercenaryData in _mercs():
		if m.alive and owner_of(m) == owner_id:
			return m
	return null


## 이 검을 들고 죽어 아직 쓰러지지 않은 망령의 이름(없으면 "").
static func ghost_with(owner_id: String) -> String:
	var ledger := _node("DeathLedger")
	if ledger == null:
		return ""
	for record: DeathRecord in ledger.get_all_records():
		var dead := find(record.source_uid) if record.status != DeathRecord.Status.RESOLVED else null
		if dead != null and not dead.alive and owner_of(dead) == owner_id:
			return dead.display_name
	return ""


# ── 바꾸기 ───────────────────────────────────────────────────

## 한손검이 아닌 용병의 무기 종류. 한손검이면 "".
static func other_kind(m: MercenaryData) -> String:
	var look := MercSprite3D.look_for(m.id)
	return "" if SWORDS.has(look) else str(KIND_KO.get(MercModel3D._load_rigs().get(look, {}).get("kind", ""), "다른 무기"))


## 지금 이 용병의 검을 바꿀 수 없으면 이유, 있으면 "".
static func busy_block(m: MercenaryData) -> String:
	var time := _node("GameTime")
	if time != null and time.get_phase() != time.Phase.DAY:
		return "낮에만 바꿀 수 있습니다"
	var expedition := _node("DungeonExpedition")
	if expedition != null and expedition.away_ids().has(m.id):
		return "%s: 원정 중입니다" % m.display_name
	if WatchTower3D.on_field(Engine.get_main_loop(), m.id):
		return "%s: 싸우는 중입니다" % m.display_name
	return ""


static func swap_block(a: MercenaryData, b: MercenaryData) -> String:
	if a == null or b == null or a == b or not a.alive or not b.alive:
		return "맞바꿀 용병이 없습니다"
	for m: MercenaryData in [a, b]:
		if other_kind(m) != "":
			return "%s: 한손검이 아니라 %s입니다" % [m.display_name, other_kind(m)]
	return busy_block(a) if busy_block(a) != "" else busy_block(b)


static func swap(a: MercenaryData, b: MercenaryData) -> bool:
	if swap_block(a, b) != "":
		return false
	_trade(a, b)
	return true


static func _trade(a: MercenaryData, b: MercenaryData) -> void:
	var mine := owner_of(a)
	a.set_meta(META, owner_of(b))
	b.set_meta(META, mine)


static func restore_block(m: MercenaryData) -> String:
	if m == null or not m.alive or owner_of(m) == m.id:
		return "이미 자기 검을 들고 있습니다"
	if busy_block(m) != "":
		return busy_block(m)
	var holder := holder_of(m.id)
	if holder != null:
		return busy_block(holder)
	var ghost := ghost_with(m.id)
	return "%s의 망령이 가져갔습니다. 쓰러뜨리면 되찾습니다" % ghost if ghost != "" else ""


## 자기 검을 되찾는다. 누가 들고 있으면 지금 든 검과 맞바꾼다. 아무도 없으면(망령이 떨군 뒤) 들던 검을 내려놓는다.
## 내려놓은 검은 살아 있는 주인이 같은 방법으로 되찾고, 주인이 죽은 검은 주인과 함께 묻힌다.
static func restore(m: MercenaryData) -> bool:
	if restore_block(m) != "":
		return false
	var holder := holder_of(m.id)
	if holder != null:
		_trade(m, holder)
	else:
		m.set_meta(META, m.id)
	return true
