extends SceneTree

## 2026-12-27: 본편 장면을 타이틀 없이 바로 켜도(엔진이 첫 장면을 붙이는 중) 스킬 그림 미리 준비가 된다.
## 예전에는 뿌리가 바빠 준비용 화면을 못 붙였고 스크립트 오류가 수백 개 났다.

var _frame := 0


func _initialize() -> void:
	root.add_child(load("res://scenes/main_3d.tscn").instantiate())   # call_deferred로 미루지 않는 것이 이 검사의 핵심


func _process(_delta: float) -> bool:
	_frame += 1
	var ready := root.get_children().any(func(n): return n is SubViewport)
	if not ready and _frame < 30:
		return false
	print(("PASS: " if ready else "FAIL: ") + "skill warm-up viewport joins the tree on a direct boot")
	print("DIRECT_BOOT_RESULT=" + ("PASS" if ready else "FAIL"))
	quit(0 if ready else 1)
	return true
