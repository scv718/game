extends SceneTree

## 2026-11-24 ElevenLabs 테스트음 연결: 전사 망치·창병 창 공격음, 적이 목책·성벽·성문을 칠 때 재질 소리, 새 ID 음원 로드.

var checks := 0
var failures := 0


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + msg)


func _initialize() -> void:
	call_deferred("_run")


func _merc(cls: int) -> Node:
	# 클래스 이름을 직접 쓰면 -s 실행에서 autoload 의존 컴파일이 실패해 load()로 만든다.
	var holder: Node = load("res://scripts/mercenary_actor_3d.gd").new()
	holder.merc_data = load("res://scripts/mercenary_data.gd").new("t", "t", cls)
	return holder


func _run() -> void:
	var SE = load("res://scripts/sound_events_3d.gd")
	var SB = load("res://scripts/sound_bank.gd")
	var MD = load("res://scripts/mercenary_data.gd")
	var ST = load("res://scripts/siege_target_3d.gd")
	var cases := {
		MD.MercClass.WARRIOR: "merc_hammer_swing",
		MD.MercClass.LANCER: "merc_spear_thrust",
		MD.MercClass.ARCHER: "merc_bow_shot",
		MD.MercClass.MAGE: "merc_magic_cast",
		MD.MercClass.SWORDSMAN: "merc_sword_swing",
	}
	for cls in cases:
		var m := _merc(cls)
		_check(SE.merc_attack_id(m) == cases[cls], "class %d attacks with %s" % [cls, cases[cls]])
		m.free()

	var pal := Node3D.new()
	pal.set_meta("wall_style", "palisade")
	_check(SE.structure_hit_id(pal) == "hit_palisade", "palisade hit -> hit_palisade")
	var seg := Node3D.new()
	seg.add_to_group(ST.WALL_SEGMENT_GROUP)
	seg.set_meta("wall_style", "fortress")
	_check(SE.structure_hit_id(seg) == "hit_wall", "stone wall segment hit -> hit_wall")
	var gate := Node3D.new()
	gate.add_to_group("gates_3d")
	_check(SE.structure_hit_id(gate) == "hit_gate", "gate hit -> hit_gate")
	var other := Node3D.new()
	_check(SE.structure_hit_id(other) == "", "plain node (unit) -> no structure sound")
	_check(SE.structure_hit_id(null) == "", "null -> no sound")
	for n in [pal, seg, gate, other]:
		n.free()

	for id in ["merc_hammer_swing", "merc_spear_thrust", "skill_fireball", "hit_palisade", "hit_wall", "hit_gate", "merc_bow_shot", "merc_magic_cast"]:
		var v: Array = SB.load_variants(id)
		_check(v.size() == int(SB.get_def(id).n), "%s loads %d variant(s)" % [id, v.size()])

	print("SOUND_NEW_IDS checks=%d failures=%d" % [checks, failures])
	print("SOUND_NEW_IDS_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
