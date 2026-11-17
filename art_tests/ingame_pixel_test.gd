extends SceneTree

## 실제 main_3d에서 새 건물 + 픽셀 렌더링을 검수한다(검수용, 커밋하지 않음).
## - 핵심 건물 5종의 Visual을 새 GLB로 교체
## - 3D는 저해상도 SubViewport(같은 World3D)로 그리고 nearest 정수 확대, HUD는 원래 해상도
## - 픽셀 스냅: 렌더 카메라를 텍셀 격자에 맞추고 남은 소수 오프셋은 화면 이미지 이동으로 보정
## - 카메라를 패닝하며 저해상도 프레임을 저장해 스냅 끔/켬의 떨림을 비교한다.

const OUT := "C:/Users/skfnx/AppData/Local/Temp/claude/F--/75c67411-2a94-4371-81ce-923b8ac80d6e/scratchpad/ingame/"
const WIN := Vector2i(1600, 900)
const SCALE := 2
const OUTLINE := "D:/game-art/pipeline/godot/pixel_outline_tinted.gdshader"
const MODELS := {
	"keep": "res://art_tests/keep_v1.glb",
	"tavern": "res://art_tests/tavern_v3.glb",
	"inn": "res://art_tests/inn_v3.glb",
	"grocery": "res://art_tests/grocery_v1.glb",
	"equipment": "res://art_tests/blacksmith_v5b.glb",
}
const PAN_FRAMES := 24
const PAN_STEP := Vector3(0.23, 0.0, 0.11)

var _main: Node
var _ctrl: Node3D
var _main_cam: Camera3D
var _sub: SubViewport
var _cam: Camera3D
var _rect: TextureRect
var _snap := true
var _frame := 0
var _step := 0
var _wait := 0
var _pan_i := 0
var _pan_tag := ""


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	DisplayServer.window_set_size(WIN)
	root.size = WIN


func _process(_d: float) -> bool:
	_frame += 1
	_sync_camera()
	if _pan_tag != "":
		_pan_tick()
		return false
	if _frame < _wait:
		return false
	match _step:
		0:
			root.get_node("GameTime").set_auto_advance(false)
			root.get_node("ThreatSystem").set_auto_grow(false)
			_main = (load("res://scenes/main_3d.tscn") as PackedScene).instantiate()
			root.add_child(_main)
			current_scene = _main
			_next(60)
		1:
			_ctrl = _main.get_node("CameraController3D")
			_main_cam = _ctrl.get_camera()
			_ctrl.pitch_degrees = -55.0
			_ctrl._apply_fixed_orientation()
			_swap_buildings()
			_setup_pixel_view()
			_set_zoom(2.0)
			_ctrl.position = Vector3(2.0, 0.0, 0.0)
			_next(90)
		2:
			_shot("day_zoom2")
			_set_zoom(1.5)
			_next(90)
		3:
			_shot("day_zoom1_5")
			_set_zoom(2.0)
			_snap = false
			_start_pan("nosnap")
			_next(1)
		4:
			_snap = true
			_ctrl.position = Vector3(2.0, 0.0, 0.0)
			_start_pan("snap")
			_next(1)
		5:
			var gt := root.get_node("GameTime")
			gt.advance(gt.get_phase_duration() - gt.get_phase_elapsed() + 0.5)
			_ctrl.position = Vector3(2.0, 0.0, 0.0)
			_next(120)
		6:
			print("NIGHT phase=", root.get_node("GameTime").get_phase_name(), " zoom_target=", _ctrl.get_zoom_target())
			_shot("night_default_zoom")
			_set_zoom(2.0)
			_next(90)
		7:
			_shot("night_zoom2")
			_next(1)
		_:
			quit(0)
			return true
	return false


func _next(n: int) -> void:
	_step += 1
	_wait = _frame + n


func _set_zoom(z: float) -> void:
	_ctrl.set("_zoom_target", z)


func _swap_buildings() -> void:
	for b in get_nodes_in_group("core_buildings_3d"):
		var t: String = b.get_core_type()
		if not MODELS.has(t):
			continue
		var visual := b.get_node("Visual") as Node3D
		for c in visual.get_children():
			if c is Node3D and not (c is Label3D):
				(c as Node3D).visible = false
		var inst := (load(MODELS[t]) as PackedScene).instantiate() as Node3D
		inst.name = "NewArt"
		b.add_child(inst)
		_toon(inst)
		print("SWAP ", t, " at ", b.global_position, " rot ", b.rotation_degrees.y)


func _toon(n: Node) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var base := mi.mesh.surface_get_material(s)
			var m := (base.duplicate() if base is StandardMaterial3D else StandardMaterial3D.new()) as StandardMaterial3D
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
			m.roughness = 1.0
			mi.set_surface_override_material(s, m)
	for c in n.get_children():
		_toon(c)


func _setup_pixel_view() -> void:
	var low := WIN / SCALE
	_sub = SubViewport.new()
	_sub.size = low + Vector2i(2, 2)          # 스냅 보정 여유 1px씩
	_sub.world_3d = root.get_world_3d()
	_sub.msaa_3d = Viewport.MSAA_DISABLED
	_sub.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_sub)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_sub.add_child(_cam)
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	quad.mesh = qm
	quad.extra_cull_margin = 16384.0
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	quad.position = Vector3(0, 0, -1)
	var om := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FileAccess.get_file_as_string(OUTLINE)
	om.shader = sh
	quad.material_override = om
	_cam.add_child(quad)
	_cam.make_current()
	root.disable_3d = true                      # 원래 3D 렌더는 끄고 저해상도 결과만 보인다
	var layer := CanvasLayer.new()
	layer.layer = -10                           # HUD 아래
	root.add_child(layer)
	_rect = TextureRect.new()
	_rect.texture = _sub.get_texture()
	_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.size = Vector2(_sub.size * SCALE)
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	sm.shader.code = """
shader_type canvas_item;
uniform float levels = 14.0;
void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	float q = floor(l * levels + 0.5) / levels;
	COLOR = vec4(l > 0.0005 ? clamp(c * (q / l), 0.0, 1.0) : c, 1.0);
}
"""
	_rect.material = sm
	layer.add_child(_rect)


func _sync_camera() -> void:
	if _cam == null or _main_cam == null:
		return
	var low_h := float(WIN.y / SCALE)
	_cam.size = _main_cam.size * float(_sub.size.y) / low_h
	_cam.near = _main_cam.near
	_cam.far = _main_cam.far
	var xf := _main_cam.global_transform
	var texel := _main_cam.size / low_h        # world unit per 저해상도 px
	var right := xf.basis.x
	var up := xf.basis.y
	var off := Vector2.ZERO
	if _snap:
		var px := xf.origin.dot(right)
		var py := xf.origin.dot(up)
		var ex: float = roundf(px / texel) * texel - px
		var ey: float = roundf(py / texel) * texel - py
		xf.origin += right * ex + up * ey
		off = Vector2(ex, -ey) / texel * SCALE
	_cam.global_transform = xf
	_rect.position = Vector2(-SCALE, -SCALE) + off


func _start_pan(tag: String) -> void:
	_pan_tag = tag
	_pan_i = 0


func _pan_tick() -> void:
	if _pan_i > 0:
		_sub.get_texture().get_image().save_png(OUT + "pan_%s_%02d.png" % [_pan_tag, _pan_i])
	if _pan_i >= PAN_FRAMES:
		_pan_tag = ""
		return
	_ctrl.position += PAN_STEP
	_pan_i += 1


func _shot(name: String) -> void:
	root.get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("SHOT ", name)
