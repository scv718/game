extends SceneTree

const TEST_MERCENARY_ACTOR_3D := "res://scripts/mercenary_actor_3d.gd"
const TEST_MERCENARY_DATA := "res://scripts/mercenary_data.gd"

const REQUIRED_AUTOLOADS := [
	"VillageResources", "GameTime", "WorkerRoster", "MercenaryRoster",
	"FirstEncounterSpawner", "DeathLedger", "ExplorationManager",
]

var _frames := 0
var _failed := false
var _runtime_checks_completed := false

func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		print("FAIL: " + message)
		_failed = true


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 4:
		_run_load_checks()
	elif _frames == 12:
		_run_runtime_checks()
		_finish()
		return true
	elif _frames > 600:
		print("V3007_RESULT=TIMEOUT")
		quit(1)
		return true
	return false


func _run_load_checks() -> void:
	# Check if MercenaryActor3D exists and can be loaded
	var script: Script = load(TEST_MERCENARY_ACTOR_3D)
	_check(script != null, "MercenaryActor3D script loads")
	
	# Check if MercenaryData exists and can be loaded
	script = load(TEST_MERCENARY_DATA)
	_check(script != null, "MercenaryData script loads")
	
	# Check autoloads
	for autoload_name in REQUIRED_AUTOLOADS:
		_check(root.get_node_or_null(autoload_name) != null,
			"critical autoload available: %s" % autoload_name)


func _run_runtime_checks() -> void:
	# Godot 4 Script에는 has_constant/has_variable이 없어 기존 검사가 스크립트 오류로
	# 중단된 뒤 PASS를 출력했다. 상수는 get_script_constant_map(), 변수·메서드는 실제
	# instance로 확인하고, 모든 스킬 검사를 조건 없이 실행한다.
	var mercenary_script: GDScript = load(TEST_MERCENARY_ACTOR_3D)
	_check(mercenary_script != null, "MercenaryActor3D script loads")
	if mercenary_script == null:
		return
	var instance: Node = mercenary_script.new()
	_check(instance != null, "MercenaryActor3D can be instantiated")
	if instance == null:
		return

	var constants: Dictionary = mercenary_script.get_script_constant_map()
	_check(constants.has("SKILLS"), "MercenaryActor3D has SKILLS constant")
	_check("_skill_loadout" in instance, "MercenaryActor3D has skill loadout")
	for method in ["initialize_skill", "execute_skill", "_in_range"]:
		_check(instance.has_method(method), "MercenaryActor3D has %s method" % method)

	var skills: Dictionary = constants.get("SKILLS", {})
	for skill_id in ["basic_attack", "shield_bash"]:
		var skill: Dictionary = skills.get(skill_id, {})
		_check(not skill.is_empty(), "%s skill exists" % skill_id)
		for key in ["name", "cooldown", "range", "target_type", "effect"]:
			_check(skill.has(key), "%s has %s" % [skill_id, key])
	_check((skills.get("basic_attack", {}) as Dictionary).has("damage"), "basic_attack has damage")
	_check((skills.get("shield_bash", {}) as Dictionary).has("duration"), "shield_bash has duration")

	var loadout: Variant = instance.get("_skill_loadout")
	_check(loadout != null and loadout.has("basic_attack") and loadout.has("shield_bash"), 		"Skill loadout contains basic_attack and shield_bash")
	instance.free()
	_runtime_checks_completed = true


func _finish() -> void:
	_check(_runtime_checks_completed, "runtime skill checks ran to completion")
	print("V3007_SKILLS=" + ("PRESENT" if not _failed else "NOT_IMPLEMENTED_OR_INCOMPLETE"))
	print("V3007_RESULT=" + ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)