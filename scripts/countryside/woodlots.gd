extends Node3D

## WorldAmbience uses one census per 112 m tile. The renderer selects the
## smaller, pre-bounded 16 m stands and draws one buffer per species and tier.
const Materials := preload("res://scripts/countryside/landscape_materials.gd")
const STANDS := "res://assets/production/countryside/stands.res"
const PAD := 10.0
const LOWEST_RECEIVER := -8.0

var _palette: Materials
var _fixed_count := -1
var _species: Dictionary
var _stones: Dictionary
var _light_meshes: Dictionary
var _horizon: Array[MultiMeshInstance3D] = []
var _tiers := Vector3i.ZERO
var _view := Transform3D.IDENTITY
var _size := -1.0
var _aspect := -1.0
var _light: DirectionalLight3D
var _sun_ray := Vector3.ZERO
var _regular := {}
var _fine := {}
var _middle := {}
var _shadows := {}

# The camera changes only a strip at the perimeter. Keep the selected
# packets of 16 m stands by species, and upload only the changed species.
class Stands:
	var keys := PackedInt32Array()
	var packets: Array[PackedFloat32Array] = []
	var dirty := false

	func select(id: int, data: PackedFloat32Array, include: bool) -> void:
		# The identifier is the draw order. Insert the changed strip in
		# order so the centre's packets never need to be sorted again.
		var at := keys.bsearch(id)
		var present := at < keys.size() and keys[at] == id
		if include == present:
			return
		if include:
			keys.insert(at, id)
			packets.insert(at, data)
		else:
			keys.remove_at(at)
			packets.remove_at(at)
		dirty = true

	func buffer() -> PackedFloat32Array:
		var packed := PackedFloat32Array()
		for source in packets:
			packed.append_array(source)
		dirty = false
		return packed


class Tile:
	var center: Vector3
	var radius: Vector3
	var stands: Array
	var active := PackedByteArray()
	var index: int
	var resident := false


var _tiles: Array[Tile] = []
var _surfaces: Dictionary[StringName, Stands] = {}
var _shade: Dictionary[StringName, Stands] = {}
var _half: Vector2
var _ax: Vector3
var _ay: Vector3
var _sx: Vector3
var _sy: Vector3
var _dx: float
var _dy: float


func build(nature: Node3D, materials: Materials) -> int:
	var blocks := load(STANDS)
	var cells: Dictionary = blocks.get_meta("cells")
	var pitch: int = blocks.get_meta("pitch")
	var boxes := {}
	var peaks: Dictionary = blocks.get_meta("peaks")
	for name_in_atlas: String in blocks.get_meta("species"):
		_species[StringName(name_in_atlas)] = true
	_palette = materials
	_stones = _palette.stones()
	_light_meshes = _palette.stands.duplicate()
	_light_meshes.merge(_palette.smaller, true)
	for key: Vector2i in cells:
		var buffer := PackedFloat32Array()
		var first: Array = cells[key][0]
		var bounds := AABB(first[0] - first[1], first[1] * 2.0)
		for stand: Array in cells[key]:
			bounds = bounds.merge(AABB(stand[0] - stand[1], stand[1] * 2.0))
			for batch: Array in stand[2]:
				if _species.has(batch[0]):
					buffer.append_array(batch[1])
		boxes[key] = bounds
		if buffer.is_empty():
			continue
		var crown := _batch(nature, _palette.cards, null, true, false)
		_fill(crown, buffer, true)
		crown.custom_aabb = AABB(Vector3(key.x * pitch, -2, key.y * pitch),
			Vector3(pitch, peaks[key] + 29.0, pitch)).grow(13.0)
		crown.visible = false
		_horizon.append(crown)
	var order := cells.keys()
	order.sort_custom(func(left: Vector2i, right: Vector2i) -> bool: return left.x > right.x)
	var count := 0
	for key: Vector2i in order:
		var box: AABB = boxes[key]
		var tile := Tile.new()
		tile.center = box.get_center()
		tile.radius = box.size * .5
		tile.stands = cells[key]
		tile.active.resize(tile.stands.size())
		tile.index = count
		count += tile.stands.size()
		_tiles.append(tile)
	for source: Dictionary in [_stones, _light_meshes]:
		for label: StringName in source:
			_surfaces[label] = Stands.new()
	for label: StringName in _palette.shade:
		_shade[label] = Stands.new()
	process_mode = PROCESS_MODE_ALWAYS
	_refresh()
	return blocks.get_meta("trees")


func _batch(parent: Node, mesh: Mesh, material: Material, tree: bool, shadow: bool) -> MultiMeshInstance3D:
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.use_custom_data = tree
	data.mesh = mesh
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = data
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)
	return batch


## Preserve capacity while the camera pans. Only the used prefix is submitted.
func _fill(batch: MultiMeshInstance3D, data: PackedFloat32Array, exact := false) -> void:
	var mesh := batch.multimesh
	var stride := 16 if mesh.use_custom_data else 12
	var count := int(data.size() / stride)
	if count > mesh.instance_count:
		mesh.instance_count = count if exact else nearest_po2(count)
	if count < mesh.instance_count:
		data = data.duplicate()
		data.resize(mesh.instance_count * stride)
	mesh.buffer = data
	mesh.visible_instance_count = count
	batch.visible = count > 0


func _publish(pool: Dictionary, label: StringName, packets: PackedFloat32Array, mesh: Mesh, mat: Material, shadow := false) -> void:
	if packets.is_empty():
		if pool.has(label):
			pool[label].visible = false
		return
	if not pool.has(label):
		pool[label] = _batch(self, mesh, mat, _species.has(label), shadow)
	_fill(pool[label], packets)


func _process(_delta: float) -> void:
	_refresh()


func _ray() -> Vector3:
	if not is_instance_valid(_light):
		var rig := get_tree().get_first_node_in_group("environment_3d")
		if rig:
			_light = rig.get_sun_light()
	if not is_instance_valid(_light):
		return Vector3.DOWN
	var dir := _light.global_basis.z
	return -dir / maxf(.01, dir.y)


func _refresh() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var rect := get_viewport().get_visible_rect().size
	if rect.y <= 0.0:
		return
	var ratio := rect.x / rect.y
	var eye := camera.global_transform
	var zoom := camera.size
	var ray := _ray()
	var layers := _palette.set_lens(zoom)
	if (layers == _tiers and absf(_size - zoom) < 2.0 and absf(_aspect - ratio) < .002
			and _view.basis.is_equal_approx(eye.basis) and _view.origin.distance_squared_to(eye.origin) < 36.0
			and _sun_ray.distance_squared_to(ray) < .0016 and _fixed_count == _palette.shadow_regions.size()):
		return
	if layers.z != _tiers.z:
		for far in _horizon:
			far.visible = layers.z > 0
	var swapped := _tiers != layers
	_tiers = layers
	_size = zoom
	_view = eye
	_aspect = ratio
	_sun_ray = ray
	var half := Vector2(ratio, 1.0) * (zoom * .5)
	if camera.keep_aspect == Camera3D.KEEP_WIDTH:
		half /= ratio
	half += Vector2.ONE * PAD
	_half = half
	_ax = eye.basis.x.abs()
	_ay = eye.basis.y.abs()
	_dx = eye.basis.x.dot(ray)
	_dy = eye.basis.y.dot(ray)
	_sx = (eye.basis.x + Vector3.UP * _dx).abs()
	_sy = (eye.basis.y + Vector3.UP * _dy).abs()
	_fixed_count = _palette.shadow_regions.size()
	for entry: Array in _palette.shadow_regions:
		var item: MeshInstance3D = entry[0]
		var lit := _state(entry[1], entry[2]) != 0
		var flag := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lit else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if item.cast_shadow != flag:
			item.cast_shadow = flag
	for tile in _tiles:
		var active := _state(tile.center, tile.radius) != 0
		if not active and not tile.resident:
			continue
		tile.resident = active
		for i in tile.stands.size():
			var stand: Array = tile.stands[i]
			var next := _state(stand[0], stand[1]) if active else 0
			var previous := tile.active[i]
			if next == previous:
				continue
			tile.active[i] = next
			var id := tile.index + i
			for batch: Array in stand[2]:
				var label: StringName = batch[0]
				if next == 2 or previous == 2:
					_surfaces[label].select(id, batch[1], next == 2)
				if (next == 0 or previous == 0) and _shade.has(label):
					_shade[label].select(id, batch[1], next > 0)
	_commit(swapped)


func _commit(swapped: bool) -> void:
	for label in _surfaces:
		var layer := _surfaces[label]
		var tree := _species.has(label)
		if not layer.dirty and not (swapped and tree):
			continue
		var buffer := layer.buffer()
		if tree:
			_publish(_fine, label, buffer if _tiers.x else PackedFloat32Array(), _palette.stands[label], _palette.detailed)
			_publish(_middle, label, buffer if _tiers.y else PackedFloat32Array(), _palette.smaller[label], _palette.middle)
		elif _stones.has(label):
			_publish(_regular, label, buffer, _stones[label], _palette.woodwork)
		else:
			_publish(_regular, label, buffer, _light_meshes[label], _palette.foliage)
	for label in _shade:
		if _shade[label].dirty:
			_publish(_shadows, label, _shade[label].buffer(), _palette.shade[label], null, true)


## 0 outside, 1 only the cast shadow, 2 directly in view. Project a swept
## rectangle down to the lowest possible receiving surface, also at dusk.
func _state(center: Vector3, ext: Vector3) -> int:
	var delta := center - _view.origin
	var x := delta.dot(_view.basis.x)
	var y := delta.dot(_view.basis.y)
	var w := _half.x + ext.dot(_ax)
	var h := _half.y + ext.dot(_ay)
	if absf(x) <= w and absf(y) <= h:
		return 2
	var drop := center.y - LOWEST_RECEIVER
	var guard := .04 * maxf(0.0, drop + ext.y)
	if absf(x) > w + guard and (x + _dx * drop) * signf(x) > _half.x + ext.dot(_sx) + guard:
		return 0
	if absf(y) > h + guard and (y + _dy * drop) * signf(y) > _half.y + ext.dot(_sy) + guard:
		return 0
	return 1
