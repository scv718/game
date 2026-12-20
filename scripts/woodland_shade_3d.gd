extends RefCounted

## Build one contact mask from the final static instances, after the mountain
## pass has culled and lifted trees. No live/harvestable trees are baked here.
const TREE := preload("res://scripts/pixel_tree_visual_3d.gd")
const SIZE := 2560
const OFFSET := Vector2(1280.0, 1360.0)
var _stamps := {}


func paint(root: Node, output: ImageTexture) -> void:
	var shade := Image.create(SIZE, SIZE, false, Image.FORMAT_LA8)
	shade.fill(Color.BLACK)
	for node: MultiMeshInstance3D in root.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := node.multimesh
		if mm == null or mm.mesh == null:
			continue
		var bank: bool = node.get_parent().get_script() == preload("res://scripts/riverbank_3d.gd")
		if not bank:
			var quad := mm.mesh as QuadMesh
			if quad == null or not quad.material is ShaderMaterial:
				continue
			var shader := (quad.material as ShaderMaterial).shader
			if shader != TREE.WIND and shader != TREE.WINTER:
				continue
		var to_world := node.global_transform
		for i in mm.instance_count:
			var xf := to_world * mm.get_instance_transform(i)
			var p := Vector2(xf.origin.x, xf.origin.z) + OFFSET
			var extent := xf.basis.y.length()
			var radius := clampi(roundi(extent * (1.65 if bank else 0.43)), 1, 11)
			_stamp(shade, p, radius)
	shade.convert(Image.FORMAT_L8)
	shade.generate_mipmaps()
	output.set_image(shade)


func _stamp(image: Image, p: Vector2, radius: int) -> void:
	var stamp := _brush(radius)
	var center := Vector2i((p + Vector2(0.18, -0.32) * radius).round())
	image.blend_rect(stamp, Rect2i(Vector2i.ZERO, stamp.get_size()), center - stamp.get_size() / 2)


func _brush(r: int) -> Image:
	if _stamps.has(r):
		return _stamps[r]
	var stamp := Image.create(r * 2 + 1, r * 2 + 1, false, Image.FORMAT_LA8)
	for y in stamp.get_height():
		for x in stamp.get_width():
			var p := Vector2(x - r, y - r) / (float(r) + .31)
			var foot := p - Vector2(-.18, .32)
			var d := (p * Vector2(1.18, 1.0)).length()
			var umbra := (1.0 - smoothstep(.38, 1.0, d)) * .59
			var contact := (1.0 - smoothstep(.05, .59, foot.length())) * .46
			stamp.set_pixel(x, y, Color(1, 1, 1, minf(.97, contact + umbra)))
	_stamps[r] = stamp
	return stamp


# The gatherable woodland ring occupies the central 512 m. Repaint only
# this small image on a canopy toggle, never the entire landscape.
const LOCAL_SIZE := 512
var _live := ImageTexture.new()
var _crowns: Array[MeshInstance3D] = []
var _dirty := false


func watch_harvestables(root: Node, material: ShaderMaterial) -> void:
	if not is_instance_valid(root) or not root.is_inside_tree():
		return
	for plant: Node in root.get_children():
		if plant is WorldTree3D:
			var crown := plant.get_node("Visual/CanopyVisual") as MeshInstance3D
			_crowns.append(crown)
			crown.visibility_changed.connect(_queue_refresh)
			crown.tree_exited.connect(_queue_refresh)
	_refresh()
	material.set_shader_parameter("living_cover", _live)


func _queue_refresh() -> void:
	if not _dirty:
		_dirty = true
		_refresh.call_deferred()


func _refresh() -> void:
	_dirty = false
	var shade := Image.create(LOCAL_SIZE, LOCAL_SIZE, false, Image.FORMAT_LA8)
	shade.fill(Color.BLACK)
	for crown in _crowns:
		if not is_instance_valid(crown) or not crown.is_visible_in_tree():
			continue
		var xf := crown.global_transform
		var at := Vector2(xf.origin.x, xf.origin.z) + Vector2.ONE * (LOCAL_SIZE * 0.5)
		_stamp(shade, at, roundi(xf.basis.y.length() * .43))
	shade.convert(Image.FORMAT_L8)
	if _live.get_width() == LOCAL_SIZE:
		_live.update(shade)
	else:
		_live.set_image(shade)
