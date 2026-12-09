extends Interactable3D
class_name FarmInteractable3D

## TASK-019-1 Farm 선택 volume. lumberyard_interactable_3d.gd와 동일한 parent 위임
## 구조의 3D판이다.
##
## 선택 신호로 농장 관리창을 열고, interact()는 기존 {} 반환 계약을 유지한다.

@onready var _farm: Farm3D = get_parent() as Farm3D


func _ready() -> void:
	if _farm == null:
		push_warning("FarmInteractable3D requires a Farm3D parent")
		return
	prompt = "농장 관리"


func get_farm() -> Farm3D:
	return _farm


func can_interact() -> bool:
	return true


func interact(_interactor: Node) -> Variant:
	return {}
