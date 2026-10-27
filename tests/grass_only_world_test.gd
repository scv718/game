extends SceneTree

var _failures := 0
var _started := false


## autoload 등록 이후 첫 프레임에 main scene을 로드한다(_init 로드는 autoload 식별자 컴파일 오류를 낸다).
func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run()
	return false


func _run() -> void:
	var packed := load("res://scenes/main_3d.tscn") as PackedScene
	_check(packed != null, "main 3D scene loads")
	if packed == null:
		_finish()
		return
	var main := packed.instantiate()
	var world := main.get_node_or_null("World3D")
	_check(world != null, "main world remains present")
	# 통합(2026-10-27): DESIGN_BRIEF 10절에 따라 기본 건물 5종은 시작부터 존재하고 시작 자원도
	# 생성한다. 장식용 마을 구성은 비주얼 작업 전까지 계속 제거 상태로 둔다.
	for core_name in ["Keep", "Tavern", "Inn", "Grocery", "EquipmentShop"]:
		_check(main.get_node_or_null("World3D/" + core_name) != null,
			"starting core building %s is present" % core_name)
	_check(main.get_node_or_null("World3D/VillageComposition3D") == null,
		"automatic village composition is removed from the map")
	_check(not main.get_node_or_null("World3D/WorldContent3D").grass_only,
		"world content spawns starter resources (grass_only off)")
	_check(world.get_node_or_null("GroundVisual") != null,
		"grass ground visual remains")
	main.free()
	_finish()


func _check(condition: bool, label: String) -> void:
	if condition:
		print("PASS: %s" % label)
	else:
		_failures += 1
		print("FAIL: %s" % label)


func _finish() -> void:
	print("GRASS_ONLY_WORLD_RESULT=%s" % ("PASS" if _failures == 0 else "FAIL"))
	quit(0 if _failures == 0 else 1)
