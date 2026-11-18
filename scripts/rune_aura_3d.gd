extends Node3D
class_name RuneAura3D

## 룬 오오라(2026-11-18).
## - 발밑: 룬 색 고리가 천천히 맥동한다(작동하는 룬마다 하나, 바깥으로 겹친다).
## - 몸 둘레: 룬 색 별가루와 작은 룬 문자가 반짝이며 천천히 떠오른다(마력 입자, 사용자 시안 A 채택 — 연기는 "마력 느낌 없음",
##   불꽃은 "너무 과함"). 시트는 tools/art/make_rune_aura_sheets.py(assets/vfx/rune_aura/rune_aura_<id>.png, 가로 16프레임 48 x 72).
##   가운데(몸)는 비워 캐릭터를 가리지 않는다. 룬이 둘이면 둘째는 좌우 반전·엇박자로 두 색 입자가 섞인다.
## - faint: 부대장의 룬을 나눠 받은 부대원은 가늘고 어두운 고리 하나만(불꽃 없음).
## 조명을 받지 않아 밤에도 보인다. 충돌·선택과 무관. (반투명 메시·CPU 파티클은 이 렌더의 지형 패스에 묻혀 쓰지 않는다.)

const NODE_NAME := "RuneAura"
const SHEET := "res://assets/vfx/rune_aura/rune_aura_%s.png"
const FRAMES := 16
const FPS := 8.0
const FRAME_W := 48
const PIXEL_SIZE := 0.125

var ids: Array = []
var faint := false
var _t := 0.0
var _rings: Array = []
var _flames: Array = []


## owner에 오오라를 붙이거나 갱신한다. ids가 비면 떼어 낸다.
static func apply(owner_node: Node3D, p_ids: Array, p_faint := false) -> RuneAura3D:
	var aura: RuneAura3D = owner_node.get_node_or_null(NODE_NAME)
	if p_ids.is_empty():
		if aura != null:
			aura.queue_free()
		return null
	if aura == null:
		aura = RuneAura3D.new()
		aura.name = NODE_NAME
		owner_node.add_child(aura)
	aura.ids = p_ids.duplicate()
	aura.faint = p_faint
	aura._rebuild()
	return aura


func _rebuild() -> void:
	for n in _rings + _flames:
		if is_instance_valid(n):
			n.queue_free()
	_rings.clear()
	_flames.clear()
	var shown := ids.slice(0, 1) if faint else ids
	for i in shown.size():
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = (1.15 if faint else 1.1) + i * 0.36
		torus.outer_radius = (1.3 if faint else 1.4) + i * 0.36
		torus.rings = 20
		torus.ring_segments = 6
		ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var c := Runes3D.color_of(shown[i])
		if faint:
			c = c.darkened(0.35)
		mat.albedo_color = c
		ring.material_override = mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = Vector3(0, 0.1 + i * 0.02, 0)
		ring.scale = Vector3(1, 0.3, 1)
		add_child(ring)
		_rings.append(ring)
	if faint:
		return
	for i in mini(shown.size(), 2):
		var path := SHEET % shown[i]
		if not ResourceLoader.exists(path):
			continue
		var s := Sprite3D.new()
		s.name = "RuneFlame%d" % i
		s.texture = load(path)
		s.hframes = FRAMES
		s.frame = (i * 7) % FRAMES
		s.centered = false
		s.offset = Vector2(-FRAME_W / 2.0, 0.0)
		s.pixel_size = PIXEL_SIZE * (1.0 if i == 0 else 1.1)
		s.flip_h = i == 1
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		s.shaded = false
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# 입자는 몸 앞에 떠도 된다(가운데는 비어 있다).
		s.position = Vector3(0, 0.05, 0.25 + i * 0.05)
		add_child(s)
		_flames.append(s)


func _process(delta: float) -> void:
	_t += delta
	for i in _rings.size():
		var k := 1.0 + 0.08 * sin(_t * 2.4 + i * 1.3)
		(_rings[i] as Node3D).scale = Vector3(k, 0.3, k)
	for i in _flames.size():
		var s: Sprite3D = _flames[i]
		if is_instance_valid(s):
			s.frame = (int(_t * FPS) + i * 7) % FRAMES
