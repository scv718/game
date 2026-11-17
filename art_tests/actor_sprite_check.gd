extends SceneTree

## ActorSprite3D 검수용: 코드로 만든 도트 캐릭터를 좌우로 움직이며 Visual yaw를 계속 돌린다.
## fixed-Y billboard에서 발바닥 기준·수직 자세·칸메라 방향이 유지되는지 눈으로 확인한다.

const ActorSprite = preload("res://scripts/actor_sprite_3d.gd")
const FRAME_SIZE := Vector2i(16, 24)
const FRAMES := 240

var _visual: Node3D = null
var _sprite: AnimatedSprite3D = null
var _camera: Camera3D = null
var _frame := 0


func _initialize() -> void:
	DisplayServer.window_set_size(Vector2i(960, 640))
	root.size = Vector2i(960, 640)


func _process(_d: float) -> bool:
	_frame += 1
	if _frame == 1:
		_build()
	if _sprite != null:
		var t := float(_frame) / 60.0
		_visual.position.x = sin(t) * 1.5
		_visual.rotation.y = t * 1.5
		ActorSprite.update_sprite(_sprite, Vector3(cos(t) * 1.5, 0, 0), _camera)
	if _frame >= FRAMES:
		quit(0)
		return true
	return false


func _build() -> void:
	var world := Node3D.new()
	root.add_child(world)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 5.0
	world.add_child(_camera)
	_camera.position = Vector3(0, 3, 7)
	_camera.look_at(Vector3(0, 1.5, 0))
	_camera.current = true
	_visual = Node3D.new()
	world.add_child(_visual)
	var body_mesh := MeshInstance3D.new()
	body_mesh.mesh = CapsuleMesh.new()
	_visual.add_child(body_mesh)
	_sprite = ActorSprite.attach_sprite(_visual, body_mesh, _make_sheet(), FRAME_SIZE,
		{"idle": [0, 1], "walk": [2, 3]})


func _make_sheet() -> ImageTexture:
	var image := Image.create(FRAME_SIZE.x * 4, FRAME_SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for i in 4:
		var x := i * FRAME_SIZE.x
		var step := i % 2
		image.fill_rect(Rect2i(x + 5, 2, 6, 6), Color(0.75, 0.58, 0.42))
		image.fill_rect(Rect2i(x + 4, 8, 8, 9), Color(0.2, 0.45 + i * 0.08, 0.8))
		image.fill_rect(Rect2i(x + 3 + step * 9, 9, 2, 7), Color(0.75, 0.58, 0.42))
		image.fill_rect(Rect2i(x + 4, 17, 3, 6 - step), Color(0.15, 0.16, 0.2))
		image.fill_rect(Rect2i(x + 9, 17, 3, 5 + step), Color(0.15, 0.16, 0.2))
	return ImageTexture.create_from_image(image)
