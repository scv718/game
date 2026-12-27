extends RefCounted

## Independent absolute samples of the upper/lower limbs and the bowstring in one mesh.
var mesh: MeshInstance3D
var limbs: PackedInt32Array
var string_keys: PackedInt32Array
var tension := 0.0
var body_tension := 0.0

func configure(root: Node3D) -> bool:
	for node in root.find_children("*","MeshInstance3D",true,false):
		var m := node as MeshInstance3D
		if m.get_blend_shape_count()<12: continue
		for i in range(1,7):
			var wood := m.find_blend_shape_by_name("limbs_%02d"%i)
			var cord := m.find_blend_shape_by_name("string_%02d"%i)
			if mini(wood,cord)<0:
				return false
			limbs.append(wood)
			string_keys.append(cord)
		mesh=m
		break
	if not is_instance_valid(mesh):
		return false
	for p in root.find_children("*","AnimationPlayer",true,false):
		p.stop(true)
		p.active=false
	pose(0.0)
	return true

func pose(pull: float, flex := -1.0) -> void:
	tension=clampf(pull,0.0,1.0)
	body_tension=tension if flex<0.0 else clampf(flex,0.0,1.0)
	for i in 6:
		mesh.set_blend_shape_value(limbs[i], maxf(0.0,1.0-absf(body_tension*6.0-float(i+1))))
		mesh.set_blend_shape_value(string_keys[i], maxf(0.0,1.0-absf(tension*6.0-float(i+1))))

func weights() -> Array:
	var result := []
	for key in limbs:
		result.append(mesh.get_blend_shape_value(key))
	for key in string_keys:
		result.append(mesh.get_blend_shape_value(key))
	return result
