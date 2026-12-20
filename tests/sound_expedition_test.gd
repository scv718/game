extends SceneTree

## 2026-12-10 원정 출발·귀환 소리: 실제 DungeonExpedition 흐름(편성 → 출발 → 갈림길 → 노드 전투 → 귀환 → 도착)에서
## SoundEvents3D가 expedition_depart·expedition_return을 한 번씩만 요청하는지 본다(dungeon_expedition_test 방식).

var checks := 0
var failures := 0


class SpyAudio extends Node:
	var calls: Array = []
	var last_skip_reason := ""
	var music_duck_db := 0.0
	func play_id(id: String, _pos: Variant = null) -> Variant:
		calls.append(id)
		return null
	func count(id: String) -> int:
		return calls.count(id)


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("PASS: " if ok else "FAIL: ") + msg)


func _run() -> void:
	var time: Node = root.get_node("GameTime")
	time.set_auto_advance(false)
	time._phase = time.Phase.DAY
	time._elapsed = 0.0
	var ex: Node = root.get_node("DungeonExpedition")
	ex.set_auto_explore(false)
	var roster: Node = root.get_node("MercenaryRoster")
	root.get_node("DungeonManager").create_dungeon("ne_ruins")
	var m := MercenaryData.new("snd_tank", "Snd Tank", MercenaryData.MercClass.SWORDSMAN)
	m.max_hp = 4000
	m.attack_damage = 400
	roster.add_mercenary(m)

	var se: Node = load("res://scripts/sound_events_3d.gd").new()
	root.add_child(se)
	var spy := SpyAudio.new()
	root.add_child(spy)
	se._audio = spy
	await process_frame

	ex.begin_draft("ne_ruins")
	_check(ex.draft_add("snd_tank") == "", "drafted")
	_check(ex.depart() == "", "departed")
	_check(spy.count("expedition_depart") == 1, "depart sound requested once on departure (%d)" % spy.count("expedition_depart"))
	ex.step(20.5)
	_check(ex.state == ex.State.CHOOSING, "reached the first fork")
	_check(se.current_music_id() == "bgm_dungeon" and se._music.playing, "fork has dungeon music")
	_check(ex.enter_node(ex.choices()[0]), "entered a node")
	for i in 240:
		if ex.state != ex.State.IN_NODE:
			break
		ex.step(0.5)
	_check(ex.state == ex.State.NODE_DONE, "node battle finished")
	_check(spy.count("expedition_depart") == 1 and spy.count("expedition_return") == 0, "no extra expedition sounds during fork/node/battle")
	_check(ex.return_home(), "return started")
	_check(se.current_music_id() == "bgm_day" and se._music.playing, "turning back restores town music")
	_check(spy.count("expedition_return") == 0, "return sound waits for arrival, not the turn-back")
	ex.step(25.0)
	_check(ex.state == ex.State.IDLE, "arrived home")
	_check(spy.count("expedition_return") == 1, "return sound requested once on arrival (%d)" % spy.count("expedition_return"))
	_check(spy.count("expedition_depart") == 1, "still exactly one depart sound")

	print("SOUND_EXPEDITION checks=%d failures=%d" % [checks, failures])
	print("SOUND_EXPEDITION_RESULT=" + ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
