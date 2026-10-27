extends Node
class_name DungeonCameraLink3D

## 통합 단계: 원정 중에는 카메라가 마을 밖 던전 arena를 보여주고, 원정이 끝나면 원래
## 마을 위치로 돌아오게 한다. DungeonRuntime(전투)과 CameraController3D(공용 카메라)를
## 서로 직접 참조하지 않게 main scene에서 신호로만 연결한다.

## arena 바닥 64u의 절반 + 경계 여유.
const ARENA_HALF_EXTENT := Vector2(34.0, 34.0)

@export var runtime_path: NodePath = ^"../DungeonRuntime"
@export var camera_path: NodePath = ^"../CameraController3D"

var _runtime: Node = null
var _camera: Node = null


func _ready() -> void:
	_runtime = get_node_or_null(runtime_path)
	_camera = get_node_or_null(camera_path)
	if _runtime == null or _camera == null:
		push_warning("DungeonCameraLink3D needs DungeonRuntime and CameraController3D")
		return
	_runtime.encounter_started.connect(_on_encounter_started)
	_runtime.encounter_ended.connect(_on_encounter_ended)


func _on_encounter_started(_dungeon_id: String) -> void:
	_camera.focus_area(_runtime.get_arena_center(), ARENA_HALF_EXTENT)


func _on_encounter_ended(_dungeon_id: String) -> void:
	_camera.clear_focus_area()
