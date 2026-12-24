extends SceneTree

## 룬 전투 캡처(2026-12-23): 룬 24종과 반응 24가지("lightning+f"처럼 적는다. react = 반응 전부). 밤 마을에서 같은 용병이 같은 적 여섯을 실제 평타로 때린다. 룬마다 효과가 가장 잘 보이는 순간과 조금 뒤.
## godot --path . --position 5000,5000 -s tools/capture_runes.gd -- <출력 폴더> [룬,룬...]

var out := "D:/game-art/rune-first-20261223/battle"
var world: Node
var hero: MercenaryActor3D
var friend: MercenaryActor3D
var foes: Array = []
var center: Vector3
## 룬 → [효과가 나올 때까지 칠 평타 수, 첫 장까지 기다릴 초, 둘째 장까지 더 기다릴 초]
const PLAN := {
	"f": [1, 0.35, 0.9], "w": [1, 0.35, 0.5], "a": [3, 0.2, 0.12], "e": [1, 0.4, 0.6],
	"ff": [5, 0.14, 0.2], "ww": [3, 0.3, 0.8], "aa": [1, 0.14, 0.12], "ee": [1, 2.4, 0.5],
	"fw": [1, 0.4, 0.5], "af": [1, 0.22, 0.6], "ef": [1, 0.5, 1.0], "aw": [1, 0.16, 0.25],
	"ew": [1, 0.35, 1.0], "ae": [1, 0.2, 0.7],
	"spring": [1, 0.35, 0.4], "volt": [1, 0.1, 0.12], "cloud": [1, 0.8, 1.2], "mirage": [1, 0.6, 1.2], "avalanche": [1, 0.35, 0.4],
	"eruption": [1, 0.2, 0.35], "storm": [1, 1.1, 1.0], "glass": [1, 0.5, 0.15], "blackbolt": [1, 0.12, 0.15], "typhoon": [1, 0.8, 1.2],
}
## 반응은 [첫 장까지, 둘째 장까지]. 여기 없으면 [0.2, 0.4].
const REACT_PLAN := {
	"lightning+f": [0.3, 0.2], "lightning+a": [0.6, 0.6], "fire+f": [0.6, 1.0], "fire+a": [0.7, 1.0], "fire+e": [0.5, 0.62], "water+f": [0.7, 1.0],
	"water+w": [0.9, 0.25], "water+a": [0.35, 0.55], "water+e": [0.6, 1.0], "ice+f": [0.4, 1.0], "ice+w": [0.4, 0.4], "ice+a": [0.7, 1.0], "ice+e": [0.7, 1.0],
	"wind+f": [0.6, 0.8], "wind+e": [0.7, 1.0], "earth+f": [0.7, 0.6], "earth+a": [0.3, 0.6], "earth+e": [0.3, 0.5],
}


func _initialize() -> void:
	call_deferred("_run")


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])


func _merc(id: String, name: String, cls: int, look: String, runes: String) -> MercenaryActor3D:
	var m := MercenaryData.new(id, name, cls)
	m.set_meta("grade", "legendary")
	m.set_meta("runes", runes)
	m.max_hp = 4000
	m.attack_damage = 30
	MercSprite3D.assign_look(id, look)
	var a: MercenaryActor3D = load("res://scenes/mercenary_3d.tscn").instantiate()
	a.merc_data = m
	a.model_look = look
	world.add_child(a)
	return a


func _stage(rune: String) -> void:
	for n in foes + [hero, friend]:
		if is_instance_valid(n):
			n.remove_from_group("enemies_3d")
			n.queue_free()
	foes.clear()
	await process_frame
	hero = _merc("cap_" + rune.replace("+", "_"), "카엘", MercenaryData.MercClass.SWORDSMAN, "iron_vanguard", rune.split("+")[-1])
	hero.global_position = center + Vector3(0, 0, 6)   # 화면 오른쪽 = -Z
	friend = _merc("cap2_" + rune, "세오", MercenaryData.MercClass.ARCHER, "crossbow_ranger", "")
	friend.global_position = center + Vector3(-3, 0, 10)
	for i in 6:
		var e: EnemyActor3D = load("res://scenes/enemy_3d.tscn").instantiate()
		e.setup("cap_foe_%d" % i, "적", "east")
		e.records_death = false
		e.max_hp = 100000
		e.sprite_look = ["goblin_warrior", "skeleton_warrior", "corrupted_slime"][i / 2]
		world.add_child(e)
		e.current_hp = 100000
		e.global_position = center + Vector3(3.8 if i % 2 else -0.6, 0, 1.6 - 4.6 * (i / 2))
		foes.append(e)
	foes[0].global_position.x = center.x
	for n in foes + [hero, friend]:
		n.set_physics_process(false)
	EnemyGrid3D.invalidate()
	hero._target = foes[0]
	for e in foes:   # 신기루는 자기를 노리는 적을 속인다
		e._target = hero
		e.state = EnemyActor3D.EnemyState.ATTACK
	if rune == "spring":   # 온천은 다친 아군이 있어야 나온다
		hero.current_hp = 2500
		friend.current_hp = 2500
	for i in 20:
		await process_frame
	for n in get_nodes_in_group("skill_vfx_3d"):   # 앞 룬의 용암·불꽃을 치운다
		if String(n.name).begins_with("Rune") or n.name.begins_with("Burn"):
			n.queue_free()


## 스킬 자체의 그림 없이 반응만 보이게, 앞의 적 셋을 맞힌 스킬 한 번을 흉내 낸다.
func _cast(element: String) -> void:
	var a := Runes3D.Combat.action(hero, true, {"element": element, "kind": "area", "power": 2.0, "radius": 3.0})
	hero.current_hp = 2500
	friend.current_hp = 2500
	var hits := foes.slice(0, 3)
	Runes3D.Combat.Reactions.aim(a, hits, foes[0].global_position)
	for e in hits:
		Runes3D.Combat.direct(a, e, 60)
	Runes3D.Combat.Reactions.settle(a)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 720)
	DisplayServer.window_set_size(root.size)
	var time := root.get_node("GameTime")
	time.set_auto_advance(false)
	var main: Node = load("res://scenes/main_3d.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	for i in 40:
		await process_frame
	time.advance(time.get_phase_duration() + 0.1)
	for i in 10:
		await process_frame
	world = get_first_node_in_group("world3d")
	center = Runes3D.find_smith(self).global_position + Vector3(16, 0, 6)
	main.get_node("CameraController3D").focus_area(center, Vector2(18, 10))
	await create_timer(1.5).timeout
	for id in (PLAN.keys() if args.size() < 2 else Runes3D.Config.REACTIONS.keys() if args[1] == "react" else Array(args[1].split(","))):
		await _stage(id)
		main.get_node("CameraController3D").focus_area(center, Vector2(18, 10))
		var plan: Array = PLAN.get(id, [0] + REACT_PLAN.get(id, [0.2, 0.4]))
		if "+" in id:
			_cast(id.split("+")[0])
		for n in plan[0]:
			hero._attack_cd = 0.0
			hero._attack_step()
			await create_timer(0.3 if n < plan[0] - 1 else 0.01).timeout
		var t := 0.0
		while t < plan[1]:   # 룬의 시간은 물리 틱이 돌리지만 여기서는 세워 두었으므로 직접 돌린다
			await process_frame
			t += root.get_process_delta_time()
			for u in foes + [hero, friend]:
				Runes3D.Combat.tick(u, root.get_process_delta_time())
		await _shot(id + "_1")
		t = 0.0
		while t < plan[2]:
			await process_frame
			t += root.get_process_delta_time()
			for u in foes + [hero, friend]:
				Runes3D.Combat.tick(u, root.get_process_delta_time())
		await _shot(id + "_2")
	print("CAPTURE_DONE")
	quit(0)
