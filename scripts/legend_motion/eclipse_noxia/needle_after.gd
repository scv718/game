extends SkeletonModifier3D

## Keep the right ribbon outside the mantle and curl the hanging tips around the moving hem.
## Run after the spring so a change of direction cannot pull the trim through the staff.
var carry
var locks: Array[int] = []

func configure(sk: Skeleton3D, adapter) -> void:
	carry = adapter
	for label in ["Braid_L_01","Braid_R_01","Braid_R_02","Braid_R_03","Braid_R_04"]:
		locks.append(sk.find_bone(label))
	name = "NeedleTrim"
	sk.add_child(self)

func _roll(sk: Skeleton3D, which: int, turn: Basis) -> void:
	var idx := locks[which]
	if idx < 0:
		return
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(idx)).basis.orthonormalized()
	var local := (parent.transposed()*turn*parent).orthonormalized().get_rotation_quaternion()
	sk.set_bone_pose_rotation(idx,(local*sk.get_bone_pose_rotation(idx)).normalized())

func _process_modification() -> void:
	if not carry or locks.size()!=5:
		return
	var sk := get_skeleton()
	var ph: float = carry.posed_phase
	var w: float = carry.needle_blend(ph, carry.posed_peek, carry.posed_return)
	if w < 0.000001:
		return
	var close := 1.-smoothstep(.135,.45,ph)
	var u := w*close
	var lower := close*smoothstep(-.458,-.24,ph)
	var recoil := smoothstep(-.458,-.342,ph)*(1.-smoothstep(-.261,-.12,ph))
	var bow := smoothstep(.17,.295,ph)*(1.-smoothstep(.335,.465,ph))
	var rx := Vector3.RIGHT
	var rz := Vector3.BACK
	var clock: float = carry.posed_return
	var release := smoothstep(0.,.04,clock)*(1.-smoothstep(.083,.194,clock))
	_roll(sk,0,Basis(rx,deg_to_rad(w*(14.+4.*release))))
	var rush: float = carry.compact_weight()
	_roll(sk,1,Basis(rx,deg_to_rad(-14.*(w-u)+2.*rush*u))*Basis(rz,deg_to_rad(-5.*u)))
	_roll(sk,2,Basis(rz,deg_to_rad(24.*u)))
	_roll(sk,3,Basis(rz,deg_to_rad(-42.*u))*Basis(rx,deg_to_rad(8.*u)))
	_roll(sk,4,Basis(rz,deg_to_rad(-14.*lower-18.*recoil)))
	if bow > 0.0:
		_roll(sk,2,Basis(rz,deg_to_rad(-8.*bow)))
	var skirt: float = w*carry.rear_sweep(ph)
	if skirt > .000001:
		_roll(sk,2,Basis(rz,deg_to_rad(-4.*skirt))*Basis(rx,deg_to_rad(-3.*skirt)))
